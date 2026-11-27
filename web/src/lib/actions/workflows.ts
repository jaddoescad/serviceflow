"use server";

import { revalidatePath } from "next/cache";
import { requireStaff } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import { flowStep } from "@/lib/workflow-flows";
import { advanceFlow, detectVoicemailCall, getAiStepConstraints, type FlowEvent, type FlowNextAction } from "@/lib/workflow-flow-engine";
import { callGeminiJson, geminiModel, hasGeminiKey } from "@/lib/gemini";
import {
  evaluateCardDecision,
  evaluateSortDecision,
  type CardDecisionResult,
} from "@/lib/workflow-decisions";
import {
  reduceWorkflowEvent,
  type ReducerCardState,
  type WorkflowEventInput,
} from "@/lib/workflow-reducer";
import {
  DEFAULT_WORKFLOW_FLOW,
  WorkflowFlowGraphSchema,
  deriveFlowExecutionSettings,
  type FlowStageId,
  type WorkflowFlowGraph,
  type WorkflowFlowRecord,
} from "@/lib/workflow-flow-schema";
import {
  TIGHT_DRIVE_MINUTES,
  WORKFLOW_PROMPT_NAMES,
  hasOutline,
  insideOutline,
  stageOf,
  TIME_SLOT,
  workflowMissing,
  workflowReplyChannel,
  workflowTextTime,
  workflowTimeLabel,
  type SuggestionAction,
  type WorkflowAiOffCategory,
  type WorkflowCardDetail,
  type WorkflowCloseReason,
  type WorkflowDayMetrics,
  type WorkflowFlowMetrics,
  type WorkflowLabelDef,
  type WorkflowLeadFields,
  type WorkflowReplyChannel,
  type WorkflowPanelItem,
  type WorkflowPrompt,
  type WorkflowPromptKey,
  type WorkflowScoreboard,
  type WorkflowStage,
  type WorkflowStep,
  type WorkflowStepRecent,
  type WorkflowSuggestion,
  type WorkflowTrailDetail,
  type WorkflowAddressCheck,
  type WorkflowArea,
  type WorkflowTime,
} from "@/lib/workflow-types";
import type { DrawnDay } from "@/lib/booking-types";
import { systemCallNotes, systemClient, systemEdge, systemOrg } from "@/lib/workflow-system";
import { callEdge } from "./edge";
import { staffRead, staffWrite, type ActionResult } from "./rpc";

// Drafting runs for a signed-in manager, or in the background as the service
// role acting for one company (lib/workflow-system). These pick the right one.
async function db() {
  return systemOrg() ? systemClient()! : await createClient();
}
async function read<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  if (!systemOrg()) return staffRead<T>(fn, args);
  const { data, error } = await systemClient()!.rpc(fn, args);
  if (error) throw new Error(`${fn}: ${error.message}`);
  return data as T;
}
function edge<T>(fn: "quo" | "booking", body: Record<string, unknown>): Promise<T> {
  return systemOrg() ? systemEdge<T>(fn, body) : callEdge<T>(fn, body);
}
function revalidateBoard() {
  if (!systemOrg()) revalidatePath("/workflows");
}

// Appointment workflows. Nothing here sends or books on its own: Asmaa reads a
// card at a step (its prompt is on the Flows tab) and saves her labels and at
// most one recommendation; a manager approves it with approveText /
// approveBooking, which go through the lead agent's rules in the database
// (texting hours, STOP, two unanswered texts, a time still free).

const PATHS = ["/workflows"];
// Open times kept for the card to pick from; the AI is shown the closest few.
const MAX_OPTIONS = 30;
const AI_OPTIONS = 8;
const MAX_DAYS = 14;

/** A proposal sent or accepted this recently means they're past the estimate. */
const LIVE_PROPOSAL_DAYS = 120;

const money = (cents: number) => `$${Math.round(cents / 100).toLocaleString("en-CA")}`;

/** Calls shorter than this have nothing worth transcribing. */
const MIN_CALL_SECONDS = 15;

/**
 * A card with everything about its contact. Answered calls whose summary and
 * transcript haven't been fetched from Quo yet are fetched first (Quo writes
 * them a minute or two after the call), so the card and the AI can read them.
 */
/**
 * A card as the dialog shows it. With `live` (a person opening it), the
 * times in Asmaa's recommendation are worked out again from the calendars
 * as they are now: times are never kept from when she wrote it.
 */
export async function getWorkflowCard(id: string, live = true): Promise<WorkflowCardDetail> {
  // A conversation that started by email has the email as its "phone": put it where it belongs.
  const load = () =>
    read<WorkflowCardDetail>("workflow_card", { requested_card: id }).then((found) =>
      found.phone?.includes("@") ? { ...found, email: found.email ?? found.phone, phone: null } : found,
    );
  let card = await load();
  const callIds = card.messages
    .filter((message) => message.callId && message.call?.answered && !message.call.notes && (message.call.seconds ?? 0) >= MIN_CALL_SECONDS)
    .map((message) => message.callId!)
    .slice(-5);
  if (callIds.length) {
    const saved = systemOrg()
      ? await systemCallNotes(callIds).catch(() => 0)
      : ((await edge<{ saved?: number }>("quo", { action: "call-notes", callIds }).catch(() => null))?.saved ?? 0);
    if (saved) card = await load();
  }
  return live ? liveTimes(card) : card;
}

/**
 * Asmaa's text with today's times. Each time she offered stays if it's still
 * open and ahead of us; otherwise the best open time now takes its place
 * (same person and day first, then the best fit). Her words are kept; only
 * the {{t1}} slots point at the new times.
 */
async function liveTimes(card: WorkflowCardDetail): Promise<WorkflowCardDetail> {
  const suggestion = card.suggestion;
  if (!suggestion || suggestion.action !== "text" || !/\{\{\s*t\d+/.test(suggestion.message)) return card;
  let fresh: Awaited<ReturnType<typeof loadTimes>>;
  try {
    fresh = await loadTimes(card, suggestion.lead?.address || card.address, suggestion.want ?? null);
  } catch {
    return card;
  }
  const same = (a: WorkflowTime, b: WorkflowTime) => a.personId === b.personId && new Date(a.startsAt).getTime() === new Date(b.startsAt).getTime();
  const used = new Set<string>();
  const chosen = new Map<string, WorkflowTime | null>();
  for (const time of suggestion.times) {
    const kept = fresh.options.find((option) => same(option, time) && !used.has(option.id));
    const day = dayOf(time.startsAt, card.timezone);
    const swap =
      kept ??
      fresh.options.find((option) => !used.has(option.id) && option.personId === time.personId && dayOf(option.startsAt, card.timezone) === day) ??
      fresh.options.find((option) => !used.has(option.id)) ??
      null;
    if (swap) used.add(swap.id);
    chosen.set(time.id, swap);
  }
  const message = suggestion.message.replace(/\{\{\s*(t\d+)\s*(?::\s*(day|time)\s*)?\}\}/g, (whole, timeId: string, part?: string) => {
    if (!chosen.has(timeId)) return whole;
    const time = chosen.get(timeId);
    if (!time) return part === "day" ? "a day that works for you" : "a time that works for you";
    return part ? `{{${time.id}:${part}}}` : `{{${time.id}}}`;
  });
  return {
    ...card,
    suggestion: {
      ...suggestion,
      message,
      times: [...chosen.values()].filter((time): time is WorkflowTime => Boolean(time)),
      options: fresh.options,
      noTimes: fresh.noTimes,
      days: fresh.days,
    },
  };
}

type Window = {
  userId: string;
  name: string | null;
  /** Every start in this free stretch of their day, half an hour apart. */
  starts?: string[];
  suggested: string;
  before: { address: string; minutes: number } | null;
  after: { address: string; minutes: number } | null;
};

type Preference = { days: string[]; partOfDay: "any" | "morning" | "afternoon" };


/** YYYY-MM-DD in the company's time zone. */
const dayOf = (iso: string, zone: string) => new Date(iso).toLocaleDateString("en-CA", { timeZone: zone });

const street = (address: string) => address.split(",")[0].trim();

/** Nothing in the area is this far from anything else: a longer drive means a wrong address, so it isn't shown. */
const MAX_DRIVE_MINUTES = 90;
/** The visit before or after a stretch with the shorter drive: the one that makes it a good fit. */
const closer = <T extends { minutes: number }>(before: T | null | undefined, after: T | null | undefined): T | null =>
  before && after ? (after.minutes < before.minutes ? after : before) : (before ?? after ?? null);

const nearLabel = (near: { minutes: number; address: string } | null) =>
  near && near.minutes <= MAX_DRIVE_MINUTES ? `${near.minutes} min from ${street(near.address)}` : null;

/** The address names a city, province or postal code (not just a street). */
const namesPlace = (address: string) =>
  address.includes(",") || /[A-Z]\d[A-Z]\s?\d[A-Z]\d/i.test(address) || /\b(ON|Ontario|QC|Quebec|Canada)\b/i.test(address);

const kmBetween = (a: { lat: number; lng: number }, b: { lat: number; lng: number }) => {
  const rad = Math.PI / 180;
  const h =
    Math.sin(((b.lat - a.lat) * rad) / 2) ** 2 +
    Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin(((b.lng - a.lng) * rad) / 2) ** 2;
  return 12_742 * Math.asin(Math.sqrt(h));
};

type Found = { formatted: string; lat: number; lng: number };

/** Up to three places matching `text`, pulled toward the service area (Google Places text search). */
async function findPlaces(text: string, area: WorkflowArea | null): Promise<Found[] | null> {
  const key = process.env.GOOGLE_PLACES_API_KEY;
  if (!key) return null;
  const response = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Goog-Api-Key": key,
      "X-Goog-FieldMask": "places.formattedAddress,places.location",
    },
    body: JSON.stringify({
      textQuery: text.slice(0, 200),
      regionCode: "CA",
      languageCode: "en",
      pageSize: 3,
      ...(area ? { locationBias: { circle: { center: { latitude: area.lat, longitude: area.lng }, radius: 50_000 } } } : {}),
    }),
    cache: "no-store",
  }).catch(() => null);
  if (!response?.ok) return null;
  const body = (await response.json().catch(() => null)) as
    | { places?: { formattedAddress?: string; location?: { latitude: number; longitude: number } }[] }
    | null;
  return (body?.places ?? []).flatMap((place) =>
    place.formattedAddress && place.location
      ? [{ formatted: place.formattedAddress.replace(/, Canada$/, ""), lat: place.location.latitude, lng: place.location.longitude }]
      : [],
  );
}

/**
 * The card's address checked against the service area, once per address:
 * "ok" when Google finds it inside the area (times then use the full address
 * it returns), "outside" when it's clearly somewhere else, "unclear" when a
 * bare street only matches far away. Null when it can't be checked (no
 * Google key, or Google didn't answer): times then use the address with the
 * area's name added if it names no city.
 */
async function checkAddress(card: WorkflowCardDetail, address: string | null): Promise<WorkflowAddressCheck | null> {
  const input = address?.trim();
  if (!input) return null;
  if (card.addressCheck?.input === input) return card.addressCheck;
  const area = card.settings.area;
  const found = await findPlaces(input, area);
  if (!found || !area) return null;
  const scored = found.map((place) => ({ ...place, km: kmBetween(place, area) }));
  const inArea = (place: (typeof scored)[number]) => (hasOutline(area) ? insideOutline(place, area.polygon) : place.km <= area.radiusKm);
  const inside = scored.find(inArea);
  const best = inside ?? scored[0] ?? null;
  const check: WorkflowAddressCheck = {
    input,
    formatted: best?.formatted ?? null,
    lat: best?.lat ?? null,
    lng: best?.lng ?? null,
    km: best ? Math.round(best.km) : null,
    status: inside ? "ok" : best && namesPlace(input) ? "outside" : "unclear",
  };
  const supabase = await db();
  await supabase.rpc("save_workflow_address_check", { requested_card: card.id, requested_check: check });
  card.addressCheck = check;
  return check;
}

/** Where to look up drives from, or why there are no times. */
async function routeFrom(card: WorkflowCardDetail, address: string | null): Promise<{ where: string | null; noTimes: string | null }> {
  const input = address?.trim();
  if (!input) return { where: null, noTimes: "No address yet." };
  const area = card.settings.area;
  const check = await checkAddress(card, input);
  if (check?.status === "outside") {
    return {
      where: null,
      noTimes: hasOutline(area)
        ? `Outside our area: ${check.formatted ?? input} is outside the area drawn in Settings.`
        : `Outside our area: ${check.formatted ?? input} is about ${check.km} km from ${area?.name ?? "us"}.`,
    };
  }
  if (check?.status === "unclear") {
    return { where: null, noTimes: `Couldn't find "${input}" near ${area?.name ?? "us"}. Ask for the full address with the postal code.` };
  }
  if (check?.formatted) return { where: check.formatted, noTimes: null };
  return { where: area && !namesPlace(input) ? `${input}, ${area.name}` : input, noTimes: null };
}

/** Open times, only for people whose calendar is connected (their busy times are known). */
async function openTimes(
  card: WorkflowCardDetail,
  address: string | null,
  preference: Preference | null,
  allowNoAddress = false,
): Promise<{ options: WorkflowTime[]; noTimes: string | null; days: DrawnDay[] }> {
  const connected = card.people.filter((person) => person.connected);
  if (!card.people.length) return { options: [], days: [], noTimes: "Nobody takes appointments yet." };
  if (!connected.length) return { options: [], days: [], noTimes: "No salesperson has connected their calendar." };
  if (!address && !allowNoAddress) return { options: [], days: [], noTimes: "No address yet." };
  let windows: Window[];
  let days: DrawnDay[];
  try {
    const reply = await edge<{ windows?: Window[]; days?: DrawnDay[] }>("booking", {
      address: address ?? null,
      minutes: card.settings.minutes,
      days: preference?.days ?? [],
      window: preference?.partOfDay ?? "any",
      holds: holdsFor(card),
    });
    windows = reply.windows ?? [];
    days = mergeHeld(reply.days ?? []);
  } catch {
    return { options: [], days: [], noTimes: "Open times couldn't load." };
  }
  const allowed = new Set(connected.map((person) => person.id));
  const options = optionsFrom(card, windows, allowed, "t", Boolean(address));
  // The offered times' days first, so each can be drawn.
  const offered = new Set(options.map((option) => `${option.personId}:${dayOf(option.startsAt, card.timezone)}`));
  const drawn = days
    .filter((day) => allowed.has(day.userId))
    .sort((a, b) => Number(offered.has(`${b.userId}:${b.date}`)) - Number(offered.has(`${a.userId}:${a.date}`)))
    .slice(0, MAX_DAYS);
  return {
    options,
    days: address ? drawn : stripBlockDrives(drawn),
    noTimes: options.length ? null : "No open times in the next three weeks.",
  };
}

/**
 * One time per person per day, the day's best-ranked stretch first, as the
 * open-times list shows them. A free stretch whose best start is held for
 * someone else offers its next-best start instead, so one held time never
 * takes the whole day away.
 */
function optionsFrom(
  card: WorkflowCardDetail,
  windows: Window[],
  allowed: Set<string>,
  prefix: string,
  includeDrives = true,
): WorkflowTime[] {
  const length = card.settings.minutes * 60_000;
  const held = (personId: string, startsAt: string) =>
    (card.held ?? []).some(
      (hold) => hold.personId === personId && Math.abs(new Date(hold.startsAt).getTime() - new Date(startsAt).getTime()) < length,
    );
  const seen = new Set<string>();
  const options: WorkflowTime[] = [];
  for (const window of windows) {
    if (!allowed.has(window.userId)) continue;
    const best = new Date(window.suggested).getTime();
    const start = [window.suggested, ...[...(window.starts ?? [])].sort((a, b) => Math.abs(new Date(a).getTime() - best) - Math.abs(new Date(b).getTime() - best))]
      .find((candidate) => !held(window.userId, candidate));
    if (!start) continue;
    const key = `${window.userId}:${dayOf(start, card.timezone)}`;
    if (seen.has(key)) continue;
    seen.add(key);
    // Another start in the stretch is next to the same visit.
    const near = includeDrives ? closer(window.before, window.after) : null;
    options.push({
      id: `${prefix}${options.length + 1}`,
      personId: window.userId,
      person: window.name ?? "",
      startsAt: start,
      label: workflowTimeLabel(start, card.timezone),
      near: nearLabel(near),
      drive: near?.minutes ?? null,
    });
    if (options.length >= MAX_OPTIONS) break;
  }
  return options;
}

/**
 * The times an approved text offered that are still free, so "Tuesday works"
 * books exactly what we offered. Checked against the calendars again, since a
 * day can fill up after the text went out.
 */
async function offeredStillOpen(card: WorkflowCardDetail, address: string | null): Promise<WorkflowTime[]> {
  const now = Date.now();
  const connected = new Set(card.people.filter((person) => person.connected).map((person) => person.id));
  const offered = (card.offered ?? []).filter((time) => connected.has(time.personId) && new Date(time.startsAt).getTime() > now);
  if (!offered.length || !address) return [];
  let windows: { userId: string; starts?: string[]; before: Window["before"]; after: Window["after"] }[];
  try {
    const reply = await edge<{ windows?: typeof windows }>("booking", {
      address,
      minutes: card.settings.minutes,
      days: [...new Set(offered.map((time) => dayOf(time.startsAt, card.timezone)))],
      window: "any",
    });
    windows = reply.windows ?? [];
  } catch {
    return [];
  }
  return offered.flatMap((time) => {
    const at = new Date(time.startsAt).getTime();
    const window = windows.find((open) => open.userId === time.personId && (open.starts ?? []).some((start) => new Date(start).getTime() === at));
    if (!window) return [];
    const near = closer(window.before, window.after);
    return [
      {
        id: "",
        personId: time.personId,
        person: time.person ?? card.people.find((person) => person.id === time.personId)?.name ?? "",
        startsAt: time.startsAt,
        label: workflowTimeLabel(time.startsAt, card.timezone),
        near: nearLabel(near),
        drive: near?.minutes ?? null,
        offeredAt: time.sentAt,
      },
    ];
  });
}

/** Open times with the ones we already offered first, numbered t1, t2… */
async function loadTimes(
  card: WorkflowCardDetail,
  address: string | null,
  preference: Preference | null,
  allowNoAddress = false,
) {
  const route = await routeFrom(card, address);
  if (!route.where && !allowNoAddress) return { options: [] as WorkflowTime[], days: [] as DrawnDay[], noTimes: route.noTimes };
  const [times, offered] = await Promise.all([
    openTimes(card, route.where, preference, allowNoAddress),
    route.where ? offeredStillOpen(card, route.where) : Promise.resolve([]),
  ]);
  const same = (a: WorkflowTime, b: WorkflowTime) => a.personId === b.personId && new Date(a.startsAt).getTime() === new Date(b.startsAt).getTime();
  // Times we texted someone else who hasn't answered yet aren't offered twice.
  const length = card.settings.minutes * 60_000;
  const heldElsewhere = (time: WorkflowTime) =>
    (card.held ?? []).some(
      (hold) => hold.personId === time.personId && Math.abs(new Date(hold.startsAt).getTime() - new Date(time.startsAt).getTime()) < length,
    );
  const merged = [...offered, ...times.options.filter((option) => !offered.some((time) => same(time, option)) && !heldElsewhere(option))]
    .slice(0, MAX_OPTIONS)
    .map((time, index) => ({ ...time, id: `t${index + 1}` }));
  return { ...times, options: merged, noTimes: merged.length ? null : times.noTimes };
}

/**
 * Hard rules the AI's suggestion can't break: no estimate times for someone
 * who already has an estimate coming, a job on the go, or a live proposal.
 * Returns why, for Needs you; null when booking an estimate is fine.
 */
function bookingBlock(card: WorkflowCardDetail): string | null {
  const now = Date.now();
  const upcoming = card.appointments.find((visit) => new Date(visit.startsAt).getTime() > now);
  if (upcoming) {
    return `They already have an estimate ${workflowTimeLabel(upcoming.startsAt, card.timezone)}${upcoming.with ? ` with ${upcoming.with}` : ""}.`;
  }
  const job = card.history?.jobs.find((item) => item.status === "active" || item.status === "scheduled");
  if (job) return `They have a job ${job.status === "scheduled" ? "scheduled" : "on the go"}${job.name ? ` (${job.name})` : ""}. Check before booking another estimate.`;
  const recent = now - LIVE_PROPOSAL_DAYS * 86_400_000;
  const proposal = card.history?.proposals.find((item) => {
    const at = item.status === "accepted" ? item.acceptedAt : item.status === "sent" ? item.sentAt : null;
    return at && new Date(at).getTime() > recent;
  });
  if (proposal) return `They have a proposal ${proposal.status}${proposal.amountCents ? ` (${money(proposal.amountCents)})` : ""}. Check before booking another estimate.`;
  return null;
}

/**
 * Times offered to other customers who might still take them, for the
 * booking function: it keeps them clear like visits, with the drive to and
 * from their address, so whichever customer says yes can be booked. (Our own
 * offered times aren't sent: they're checked against real bookings only.)
 */
function holdsFor(card: WorkflowCardDetail) {
  const length = card.settings.minutes * 60_000;
  return (card.held ?? []).map((hold) => ({
    userId: hold.personId,
    startsAt: hold.startsAt,
    endsAt: new Date(new Date(hold.startsAt).getTime() + length).toISOString(),
    location: hold.address,
    title: `Offered to ${hold.for.split(" ")[0]} · held`,
  }));
}

/** Held times offered to several customers at once are drawn as one: "Offered to Kimberley, Maithri, Paula · held". */
function mergeHeld(days: DrawnDay[]): DrawnDay[] {
  return days.map((day) => {
    const visits: DrawnDay["visits"] = [];
    for (const visit of day.visits) {
      const same = visits.find(
        (other) => other.start === visit.start && other.end === visit.end && other.title?.startsWith("Offered to ") && visit.title?.startsWith("Offered to "),
      );
      if (same) {
        const names = [same.title!, visit.title!].map((title) => title.replace(/^Offered to /, "").replace(/ · held$/, "")).join(", ");
        same.title = `Offered to ${names} · held`;
      } else visits.push({ ...visit });
    }
    if (visits.length === day.visits.length) return day;
    // Block and drive indexes point into the visits: keep them pointing at the same visit.
    const at = (index: number | undefined) => (index === undefined ? -1 : visits.findIndex((visit) => visit.start === day.visits[index].start && visit.end === day.visits[index].end));
    return {
      ...day,
      visits,
      blocks: day.blocks.map((block) => ({
        ...block,
        before: block.before ? { ...block.before, visit: at(block.before.visit) } : null,
        after: block.after ? { ...block.after, visit: at(block.after.visit) } : null,
      })),
    };
  });
}

/** A line of the manager's chat with Asmaa about a card. */
export type WorkflowChatLine = { from: "you" | "ai"; text: string };

type LabelOut = { key: string; reason: string | null };

/** Her answer at a writing step. */
type WriteRaw = {
  answer: string;
  update_recommendation: boolean;
  recommendation: SuggestionAction;
  close_reason: WorkflowCloseReason | null;
  summary: string;
  reason: string;
  message: string;
  alternatives: { label: string; message: string }[];
  time_ids: string[];
  book_time_id: string | null;
  book_custom_at?: string | null;
  book_person_name?: string | null;
  lead: WorkflowLeadFields;
  want_times: { days: string[]; part_of_day: Preference["partOfDay"] } | null;
  thinks_estimate_booked: boolean;
  call_reached_human: boolean | null;
  flow_path_id: string | null;
  follow_up_at: string | null;
  labels_add: LabelOut[];
  labels_remove: string[];
};

type Verdict = "lead" | "new_project" | "unclear" | "existing_work" | "not_a_lead" | "spam";

/** Her answer when sorting a message. */
type SortRaw = {
  verdict: Verdict;
  summary: string;
  reason: string;
  lead: WorkflowLeadFields;
  labels_add: LabelOut[];
  labels_remove: string[];
};

const nullableString = { type: ["string", "null"] };
const LEAD_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["name", "address", "email", "phone", "request"],
  properties: { name: nullableString, address: nullableString, email: nullableString, phone: nullableString, request: nullableString },
};
const LABELS_ADD = {
  type: "array",
  items: { type: "object", additionalProperties: false, required: ["key", "reason"], properties: { key: { type: "string" }, reason: nullableString } },
};
const LABELS_REMOVE = { type: "array", items: { type: "string" } };

const WRITE_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: [
    "answer", "update_recommendation", "recommendation", "close_reason", "summary", "reason", "message", "alternatives", "time_ids", "book_time_id",
    "book_custom_at", "book_person_name",
    "lead", "want_times", "thinks_estimate_booked", "call_reached_human", "flow_path_id", "follow_up_at", "labels_add", "labels_remove",
  ],
  properties: {
    answer: { type: "string" },
    update_recommendation: { type: "boolean" },
    recommendation: { type: "string", enum: ["text", "book", "close", "none"] },
    close_reason: { anyOf: [{ type: "null" }, { type: "string", enum: ["not_interested", "outside_area", "not_a_lead"] }] },
    summary: { type: "string" },
    reason: { type: "string" },
    message: { type: "string" },
    alternatives: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["label", "message"],
        properties: {
          label: { type: "string" },
          message: { type: "string" },
        },
      },
    },
    time_ids: { type: "array", items: { type: "string" } },
    book_time_id: nullableString,
    book_custom_at: nullableString,
    book_person_name: nullableString,
    lead: LEAD_SCHEMA,
    want_times: {
      anyOf: [
        { type: "null" },
        {
          type: "object",
          additionalProperties: false,
          required: ["days", "part_of_day"],
          properties: {
            days: { type: "array", items: { type: "string" } },
            part_of_day: { type: "string", enum: ["any", "morning", "afternoon"] },
          },
        },
      ],
    },
    thinks_estimate_booked: { type: "boolean" },
    call_reached_human: { type: ["boolean", "null"] },
    flow_path_id: nullableString,
    follow_up_at: nullableString,
    labels_add: LABELS_ADD,
    labels_remove: LABELS_REMOVE,
  },
};

const SORT_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["verdict", "summary", "reason", "lead", "labels_add", "labels_remove"],
  properties: {
    verdict: { type: "string", enum: ["lead", "new_project", "unclear", "existing_work", "not_a_lead", "spam"] },
    summary: { type: "string" },
    reason: { type: "string" },
    lead: LEAD_SCHEMA,
    labels_add: LABELS_ADD,
    labels_remove: LABELS_REMOVE,
  },
};

/** Slim Gemini writer schema: drafts text, extracts lead fields & times — zero routing/label/voicemail bloat. */
type DraftRaw = {
  answer: string;
  update_recommendation: boolean;
  recommendation: SuggestionAction;
  close_reason: WorkflowCloseReason | null;
  summary: string;
  reason: string;
  message: string;
  alternatives: { label: string; message: string }[];
  time_ids: string[];
  book_time_id: string | null;
  book_custom_at?: string | null;
  book_person_name?: string | null;
  lead: WorkflowLeadFields;
  want_times: { days: string[]; part_of_day: Preference["partOfDay"] } | null;
  follow_up_at: string | null;
};

const DRAFT_SCHEMA = {
  type: "object",
  required: [
    "answer", "update_recommendation", "recommendation", "close_reason",
    "summary", "reason", "message", "alternatives", "time_ids", "book_time_id",
    "book_custom_at", "book_person_name",
    "lead", "want_times", "follow_up_at",
  ],
  properties: {
    answer: { type: "string" },
    update_recommendation: { type: "boolean" },
    recommendation: { type: "string", enum: ["text", "book", "close", "none"] },
    close_reason: { anyOf: [{ type: "null" }, { type: "string", enum: ["not_interested", "outside_area", "not_a_lead"] }] },
    summary: { type: "string" },
    reason: { type: "string" },
    message: { type: "string" },
    alternatives: {
      type: "array",
      items: {
        type: "object",
        required: ["label", "message"],
        properties: {
          label: { type: "string" },
          message: { type: "string" },
        },
      },
    },
    time_ids: { type: "array", items: { type: "string" } },
    book_time_id: nullableString,
    book_custom_at: nullableString,
    book_person_name: nullableString,
    lead: {
      type: "object",
      required: ["name", "address", "email", "phone", "request"],
      properties: { name: nullableString, address: nullableString, email: nullableString, phone: nullableString, request: nullableString },
    },
    want_times: {
      anyOf: [
        { type: "null" },
        {
          type: "object",
          required: ["days", "part_of_day"],
          properties: {
            days: { type: "array", items: { type: "string" } },
            part_of_day: { type: "string", enum: ["any", "morning", "afternoon"] },
          },
        },
      ],
    },
    follow_up_at: nullableString,
  },
};

type SortExtractRaw = {
  summary: string;
  reason: string;
  lead: WorkflowLeadFields;
};

const SORT_EXTRACT_SCHEMA = {
  type: "object",
  required: ["summary", "reason", "lead"],
  properties: {
    summary: { type: "string" },
    reason: { type: "string" },
    lead: {
      type: "object",
      required: ["name", "address", "email", "phone", "request"],
      properties: { name: nullableString, address: nullableString, email: nullableString, phone: nullableString, request: nullableString },
    },
  },
};

const hasOpenAiKey = () => Boolean(process.env.OPENAI_API_KEY?.trim());
const openAiModel = () => process.env.OPENAI_MODEL?.trim() || "gpt-6.1-terra";
const model = () => (hasOpenAiKey() ? openAiModel() : hasGeminiKey() ? geminiModel() : openAiModel());

const fallbackModel = (primary: string): string | null => {
  const configured = process.env.OPENAI_FALLBACK_MODEL?.trim();
  if (configured && configured !== primary) return configured;
  return primary === "gpt-6.1-terra" ? "gpt-6.1-sol" : null;
};

const isRetryableModelError = (status: number, message: string) =>
  status === 429 ||
  status === 500 ||
  status === 502 ||
  status === 503 ||
  status === 504 ||
  status === 529 ||
  /overloaded|not ready|try again|rate limit/i.test(message);

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

type Kit = { prompts: Partial<Record<WorkflowPromptKey, WorkflowPrompt>>; labels: WorkflowLabelDef[] };

/** Her prompts (current versions) and the company's labels. */
async function loadKit(): Promise<Kit> {
  const [prompts, labels] = await Promise.all([
    read<Kit["prompts"]>("workflow_prompts", {}),
    read<WorkflowLabelDef[]>("workflow_labels", {}),
  ]);
  return { prompts: prompts ?? {}, labels: labels ?? [] };
}

/**
 * A step's whole prompt, from the Flows tab: who Asmaa is, the step's own
 * prompt, then the shared ones it pulls in. Nothing of it lives in code.
 */
function instructions(step: WorkflowStep, kit: Kit) {
  const info = flowStep(step)!;
  if (!kit.prompts[step]?.body.trim()) {
    throw new Error(`Asmaa has no prompt for "${WORKFLOW_PROMPT_NAMES[step]}" yet. Write it on the Flows tab.`);
  }
  const keys: WorkflowPromptKey[] = ["asmaa", step, ...info.shared.filter((key) => key !== "asmaa")];
  const used = keys.flatMap((key) => {
    const prompt = kit.prompts[key];
    return prompt?.body.trim() ? [{ key, version: prompt.version, body: prompt.body.trim() }] : [];
  });
  return {
    text: used.map((prompt) => `## ${WORKFLOW_PROMPT_NAMES[prompt.key]}\n${prompt.body}`).join("\n\n"),
    used: used.map(({ key, version }) => ({ key, version })),
  };
}

/** The card's labels and the ones she may set, with their "when" lines. */
function labelContext(card: WorkflowCardDetail, kit: Kit) {
  const byKey = new Map(kit.labels.map((label) => [label.key, label]));
  return {
    labels_now: card.labels.map((label) => ({
      key: label.key,
      name: byKey.get(label.key)?.name ?? label.key,
      ...(label.reason ? { reason: label.reason } : {}),
    })),
    labels_you_can_set: kit.labels.filter((label) => label.setBy === "asmaa").map(({ key, name, when }) => ({ key, name, when })),
  };
}

async function callModel<T>(system: string, input: unknown, name: string, schema: object): Promise<T> {
  const key = process.env.OPENAI_API_KEY;
  if (!key) throw new Error("The AI isn't set up yet (OPENAI_API_KEY).");
  const primary = openAiModel();
  const fallback = fallbackModel(primary);
  const attempts: { useModel: string; delayMs: number }[] = [
    { useModel: primary, delayMs: 0 },
    { useModel: primary, delayMs: 700 },
    { useModel: primary, delayMs: 1600 },
    ...(fallback ? [{ useModel: fallback, delayMs: 0 }] : []),
  ];
  let lastError = "The AI failed.";
  for (const attempt of attempts) {
    if (attempt.delayMs) await sleep(attempt.delayMs);
    let response: Response;
    try {
      response = await fetch("https://api.openai.com/v1/chat/completions", {
        method: "POST",
        headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          model: attempt.useModel,
          reasoning_effort: process.env.OPENAI_REASONING_EFFORT ?? "low",
          messages: [
            { role: "system", content: system },
            { role: "user", content: JSON.stringify(input) },
          ],
          response_format: { type: "json_schema", json_schema: { name, strict: true, schema } },
        }),
        cache: "no-store",
      });
    } catch (reason) {
      lastError = reason instanceof Error ? reason.message : "The AI request failed.";
      continue;
    }
    const json = (await response.json().catch(() => null)) as
      | { choices?: { message?: { content?: string } }[]; error?: { message?: string } }
      | null;
    if (!response.ok) {
      lastError = json?.error?.message ?? `The AI failed (${response.status}).`;
      if (isRetryableModelError(response.status, lastError)) continue;
      throw new Error(lastError);
    }
    const content = json?.choices?.[0]?.message?.content;
    if (!content) {
      lastError = "The AI gave no answer.";
      continue;
    }
    return JSON.parse(content) as T;
  }
  throw new Error(lastError);
}

/** The conversation as she reads it: scheduled reminders aren't part of it yet. */
function conversationFor(card: WorkflowCardDetail) {
  return card.messages
    .filter((message) => !message.scheduled)
    .map((message) => ({
      from: message.direction === "inbound" ? "them" : "us",
      type: message.channel,
      at: message.at,
      text: message.text,
      // She can't see them, but the manager can on the card.
      ...(message.attachments?.length ? { sent_photos_or_files: message.attachments.length } : {}),
      call_summary: message.call?.summary,
      call_next_steps: message.call?.nextSteps,
      call_transcript: message.call?.transcript?.slice(0, 6000),
      // Ours that never reached them.
      ...(message.failed ? { not_delivered: message.error ?? "failed" } : {}),
    }));
}

/** What she reads at a writing step. */
function writeContext(
  card: WorkflowCardDetail,
  step: WorkflowStep,
  kit: Kit,
  options: WorkflowTime[],
  noTimes: string | null,
  chat: WorkflowChatLine[] | null,
) {
  return {
    step: WORKFLOW_PROMPT_NAMES[step],
    column: stageOf(card.stage).name,
    now: card.now,
    timezone: card.timezone,
    came_in_as: card.kind === "lead" ? `Lead (${card.source ?? "form"})` : card.kind.replace("_", " "),
    trigger: describeTrigger(card, step),
    follow_ups: {
      texts_without_reply: card.unanswered ?? 0,
      unlimited_daily_follow_ups: true,
      next_follow_up: card.followUpAt ? workflowTimeLabel(card.followUpAt, card.timezone) : null,
    },
    estimate_minutes: card.settings.minutes,
    address_check: card.addressCheck
      ? {
          status: card.addressCheck.status,
          address: card.addressCheck.formatted,
          km_from_area: card.addressCheck.km,
          area: card.settings.area?.name ?? null,
        }
      : null,
    lead_exists: Boolean(card.leadId),
    customer: { name: card.name, phone: card.phone, email: card.email, address: card.address },
    // Her reply goes the way they last wrote: an email back to an email, a text back to a text.
    reply_goes_by: workflowReplyChannel(card) === "email" ? "email" : "text",
    // Booking needs these; until then, ask for what's missing.
    still_needed_before_booking: workflowMissing(card),
    opted_out_of_texts: card.optedOut,
    notes: card.notes,
    ...labelContext(card, kit),
    // Reminders waiting for their time haven't been sent: they aren't part of the conversation.
    scheduled_to_send: card.messages
      .filter((message) => message.scheduled)
      .map((message) => ({ when: workflowTimeLabel(message.at, card.timezone), type: message.channel, text: message.text })),
    conversation: conversationFor(card),
    // Real appointments on any of their deals; the only proof an estimate is scheduled.
    appointments_booked: card.appointments.map((visit) => ({
      when: workflowTimeLabel(visit.startsAt, card.timezone),
      with: visit.with,
      upcoming: new Date(visit.startsAt).getTime() > Date.now(),
    })),
    history: describeHistory(card),
    times_we_offered: (card.offered ?? []).map((time) => ({
      when: workflowTimeLabel(time.startsAt, card.timezone),
      with: time.person,
      texted: workflowTimeLabel(time.sentAt, card.timezone),
      ...(time.dayOnly ? { we_only_named_the_day: true } : {}),
      still_open_as:
        options.find(
          (option) => option.offeredAt && option.personId === time.personId && new Date(option.startsAt).getTime() === new Date(time.startsAt).getTime(),
        )?.id ?? null,
    })),
    // Best fit first: t1 is the one to offer unless they asked for something else.
    open_times: options.slice(0, AI_OPTIONS).map(({ id, label, person, near, drive, offeredAt }) => ({
      id,
      when: label,
      with: person,
      near,
      fit:
        drive === null || drive === undefined
          ? "nothing else booked near it that day"
          : drive <= TIGHT_DRIVE_MINUTES
            ? "close to another visit that day"
            : "a long drive from another visit that day",
      ...(offeredAt ? { we_offered_it: true } : {}),
    })),
    no_times_because: noTimes,
    // Only while the manager is chatting, so a fresh read after a new message
    // isn't swayed by a draft nobody approved.
    current_recommendation:
      chat && card.suggestion
        ? {
            status: "Draft only: not approved, nothing was sent or booked.",
            recommendation: card.suggestion.action,
            summary: card.suggestion.summary,
            reason: card.suggestion.reason,
            // Times written out: {{t1}} ids are new on every read.
            message: card.suggestion.message.replace(TIME_SLOT, (whole, timeId: string, part?: "day" | "time") => {
              const time = card.suggestion!.times.find((item) => item.id === timeId);
              return time ? workflowTextTime(time.startsAt, card.timezone, part ?? null) : whole;
            }),
            times: card.suggestion.times.map(({ label, person }) => ({ when: label, with: person })),
            book: card.suggestion.book?.label ?? null,
          }
        : null,
    manager_chat: chat?.map((line) => ({ from: line.from === "you" ? "manager" : "you", text: line.text })) ?? null,
  };
}

/** What she reads to sort a maybe lead's message. */
function sortContext(card: WorkflowCardDetail, kit: Kit) {
  return {
    step: WORKFLOW_PROMPT_NAMES.sort,
    sorting: "maybe_lead",
    now: card.now,
    timezone: card.timezone,
    trigger: describeTrigger(card, "sort"),
    customer: { name: card.name, phone: card.phone, email: card.email, address: card.address },
    notes: card.notes,
    ...labelContext(card, kit),
    conversation: conversationFor(card),
    appointments_booked: card.appointments.map((visit) => ({
      when: workflowTimeLabel(visit.startsAt, card.timezone),
      upcoming: new Date(visit.startsAt).getTime() > Date.now(),
    })),
    history: describeHistory(card),
  };
}

const isFlowSignal = (value: string | null | undefined): value is "flow_wait" | "flow_call_no_answer" | "flow_text_sent" =>
  value === "flow_wait" || value === "flow_call_no_answer" || value === "flow_text_sent";

const asFlowStage = (stage: WorkflowStage): FlowStageId | null =>
  stage === "maybe" || stage === "cold" || stage === "warm" || stage === "booked" ? stage : null;

/** A manager-set snooze reminder that has come due (with no inbound reply after it). */
function isReminderDue(card: WorkflowCardDetail): boolean {
  if (card.snoozed || !card.snoozedUntil) return false;
  const dueAt = Date.parse(card.snoozedUntil);
  if (Number.isNaN(dueAt) || dueAt > Date.now()) return false;
  const latestIn = [...card.messages]
    .reverse()
    .find((message) => !message.scheduled && message.direction === "inbound");
  if (latestIn && Date.parse(latestIn.at) > dueAt) return false;
  return true;
}

/** The step a card is read at when nothing more specific is due: a retry, a nudge, the manager's chat. */
function naturalStep(card: WorkflowCardDetail): WorkflowStep {
  if (card.readStep && card.readStep !== "sort" && !isFlowSignal(card.readStep)) return card.readStep;
  if (isReminderDue(card)) return "follow_up";
  if (card.labels.some((label) => label.key === "follow_up_due")) return "follow_up";
  if (card.stage === "maybe") return "maybe_reply";
  const sent = card.messages.filter((message) => !message.scheduled && !message.failed);
  const last = sent.at(-1);
  if (last?.channel === "call" && last.call?.answered) return "after_call";
  if (card.stage === "cold") return sent.some((message) => message.direction === "outbound") ? "follow_up" : "first_text";
  return "lead_replies";
}

const clean = (value: string | null | undefined) => (value && value.trim() ? value.trim() : null);
const leadOf = (lead: WorkflowLeadFields) => ({
  name: clean(lead.name),
  address: clean(lead.address),
  email: clean(lead.email),
  phone: clean(lead.phone),
  request: clean(lead.request),
});
const labelsOut = (labels: LabelOut[]) =>
  labels.filter((label) => label.key?.trim()).map((label) => ({ key: label.key.trim(), reason: clean(label.reason)?.slice(0, 200) ?? null }));

type Override = { check: string; why: string; labels?: { key: string; reason: string }[] };

async function loadActiveFlow(): Promise<WorkflowFlowGraph> {
  try {
    const raw = await read<WorkflowFlowRecord | null>("workflow_flow", {});
    const parsed = raw?.graph ? WorkflowFlowGraphSchema.safeParse(raw.graph) : null;
    if (parsed?.success) return parsed.data;
  } catch {
    // Migration or initial version not saved yet; use default flow.
  }
  return DEFAULT_WORKFLOW_FLOW;
}

/**
 * Asmaa's recommendation at a writing step, not yet saved, with what the
 * rules changed. With `chat`, she's answering the manager and only changes
 * the recommendation when they asked her to.
 */
async function decide(
  card: WorkflowCardDetail,
  step: WorkflowStep,
  kit: Kit,
  chat: WorkflowChatLine[] | null,
  targetNodeId: string | null = null,
) {
  const [{ text: baseSystem, used }, activeFlow] = await Promise.all([
    Promise.resolve(instructions(step, kit)),
    loadActiveFlow(),
  ]);
  const inferredMaybeNode =
    !targetNodeId && !card.flowNodeId && card.stage === "maybe" && step === "maybe_reply"
      ? (() => {
          const lastSort = [...(card.trail ?? [])]
            .sort((a, b) => Date.parse(b.at) - Date.parse(a.at))
            .find((line) => line.step === "rule_sort");
          return lastSort?.check === "confirmed_no_deal" || lastSort?.check === "confirmed"
            ? "maybe_reply_lead"
            : "maybe_reply_unclear";
        })()
      : null;
  const activeNodeId = targetNodeId ?? card.flowNodeId ?? inferredMaybeNode;
  const flowConstraints = getAiStepConstraints(activeFlow, card.stage, step, activeNodeId);
  const constraintLines = [
    flowConstraints.objective ? `Stage objective: ${flowConstraints.objective}` : null,
    flowConstraints.allowedPaths.length
      ? `Allowed paths for this step (set flow_path_id to the exact id that matches):\n${flowConstraints.allowedPaths
          .map((p) => `- id="${p.id}" (${p.label})${p.description ? `: ${p.description}` : ""}${p.allowCustomerTime ? " [may set follow_up_at ONLY if customer explicitly named a date/time]" : ""}`)
          .join("\n")}`
      : null,
    flowConstraints.examples.length
      ? `Recommended example messages for this step (use as a soft guide for tone, phrasing, and what details to ask for — adapt naturally to what the customer actually said; never copy-paste blindly or re-ask details they already gave):\n${flowConstraints.examples
          .map((ex) => `- [${ex.scenario}]: "${ex.text}"`)
          .join("\n")}`
      : null,
    step === "maybe_reply"
      ? "Detail-gathering rule: Never ask bluntly for an address ('What's the street address?'). If we haven't had a real conversation yet (e.g. caught them in a meeting, left a voicemail, or only had a brief call), do NOT ask for their address yet — acknowledge missing each other warmly and invite them to reply by text to set up a free estimate or share a good time to call. Only once they've actively engaged about wanting a quote, ask warmly for their missing name and/or street address with the reason ('we'd love to come by for a free estimate, would you be able to share...'). Skip anything they already gave."
      : null,
    activeNodeId === "cold_suggest_close"
      ? "End-of-cadence close suggestion rule: This Cold lead has received Day 1 texts plus 4 daily follow-ups with no reply. Set recommendation to 'close' and close_reason to 'no_reply', with a short reason for the manager ('No reply after 5 days of texts — ready to close?'). Nothing closes automatically until the manager clicks Close."
      : step === "follow_up" || isReminderDue(card)
        ? "Follow-up readiness rule: A follow-up or manager reminder is due now. Draft a short, warm follow-up text (recommendation: 'text') ready for the manager to review and send. Do NOT return 'none' saying we are waiting on them unless they opted out or explicitly asked not to be contacted."
        : "Voicemail & callback follow-up rule: Drafts are for the manager to review before sending. If our last contact was an outbound call that went to voicemail or went unanswered and we have not texted them since, do NOT return 'none' just to wait on the voicemail — draft a short, warm follow-up text (recommendation: 'text') ready for the manager to review and send (e.g. mentioning we tried calling / left a quick voicemail and inviting an easy reply by text).",
    card.stage === "maybe" && !card.leadId && step === "follow_up"
      ? "Maybe lead rule: This card has no deal yet, so do NOT offer estimate times and do NOT push bluntly for a street address. If we haven't had a real conversation yet (e.g. caught them in a meeting or left a voicemail on a callback), don't ask for their address at all yet — warmly acknowledge missing each other, make texting feel easy, and ask if they'd like to set up a free estimate or let us know a good time to call. Only if they already actively asked for a quote by text and we're missing their address, soften it with the reason ('we'd love to come by for a free estimate, would you be able to share your street address?')."
      : null,
    step === "after_call"
      ? "Call outcome rule: Set call_reached_human to true ONLY if a real person actually spoke back and forth with us on the latest outbound call; set it to false if the call went to carrier voicemail, personal voicemail, or an automated call screener."
      : null,
    "Draft options rule: Whenever recommendation is 'text', also return 2 genuinely distinct alternative drafts in alternatives (e.g. label 'Shorter' for a punchy 1-sentence version, and a different helpful angle like 'Warmer', 'Offer 2 times', or 'Quick call'). Keep every option warm and low-pressure — never make 'Shorter' or any option sound blunt or pushy about asking for an address. Use the same {{t1}} / {{t2}} time placeholders whenever offering times. Return [] when recommendation is not 'text'.",
    "Flow timing rule: Follow-up timing is 100% controlled by the Flow graph. Always return follow_up_at as null unless the chosen flow_path_id allows a customer-named date/time AND the customer explicitly named one.",
  ].filter(Boolean);
  const managerOverride = chat
    ? [
        "## HIGHEST PRIORITY: Manager Chat Override",
        "The manager is talking directly to you in `manager_chat` (the latest message from `manager` is their instruction).",
        "- The manager's instruction ALWAYS OVERRIDES all step prompts, playbook rules, wording requirements (such as 'always ask about the project', 'one question at a time', 'don't offer times yet', 'never send twice', `we_texted_since`, or returning 'none' to wait).",
        "- If the manager asks to change, shorten, remove, add, reword, or draft a message (e.g. 'don't ask about the project, jump straight to the date', 'offer Thursday at 2:30 PM', or 'write a follow-up text'), DO EXACTLY WHAT THEY ASKED: set `update_recommendation: true`, `recommendation: \"text\"`, write the updated `message` plus 2 `alternatives` following their instruction, and briefly confirm what you changed in `answer`. If they named a custom time not in `open_times`, write that exact time cleanly in plain text.",
        "- If the manager explicitly asks to BOOK a specific date/time (e.g. 'book her for Thursday at 2:30 PM' or 'book 3pm anyway'): set `update_recommendation: true`, `recommendation: \"book\"`. If that exact slot is in `open_times`, set `book_time_id`. If it is NOT in `open_times` (busy or outside normal windows), set `book_time_id: null`, set `book_custom_at` to the local date & 24-hour time in `timezone` formatted as `YYYY-MM-DD HH:MM` (e.g. `2026-11-26 14:30`), set `book_person_name` to the estimator they named (or `null` for the primary estimator), and confirm in `answer` that the override booking is ready to click Book estimate.",
        "- NEVER refuse a manager's booking override or wording request because a time is outside `open_times` or a prompt rule says otherwise. Nothing is booked or sent until the manager holds/clicks the button.",
        "- The ONLY limit you must still respect is never claiming an estimate is already booked unless it is in `appointments_booked`.",
        "- If the manager is only asking a question (not asking to change the draft or book), answer plainly and set `update_recommendation: false`.",
      ].join("\n")
    : null;
  const system = [
    baseSystem,
    constraintLines.length ? `## Active Flow Rules\n${constraintLines.join("\n")}` : null,
    managerOverride,
  ]
    .filter(Boolean)
    .join("\n\n");
  const allowNoAddress = Boolean(chat);
  let times = await loadTimes(card, card.address, null, allowNoAddress);
  let input = writeContext(card, step, kit, times.options, times.noTimes, chat);
  let cardDecision: CardDecisionResult | null = null;
  let writerModelUsed: string | null = null;
  let writerLatencyMs: number | null = null;
  let writerAttempts: unknown[] | null = null;
  let raw: WriteRaw;

  const emptyLead: WorkflowLeadFields = { name: null, address: null, email: null, phone: null, request: null };

  const runGeminiWriter = async (writerInput: unknown, decision: CardDecisionResult | null): Promise<WriteRaw> => {
    const splitPathsLine =
      decision && decision.topPaths.length >= 2
        ? `- Multiple plausible angles detected (${decision.topPaths
            .map((p) => `${p.label} ${Math.round(p.probability * 100)}%`)
            .join(", ")}): write the top pick as \`message\`, and make the 2 \`alternatives\` explicitly cover the runner-up angle(s) with clear short labels so the manager can pick the best one in 1 click.`
        : null;
    const decisionGuidance = decision
      ? [
          "## Pre-Decided Routing (from Gemini Decisions API)",
          `- Action: ${decision.action}${decision.flowPathId ? ` · Top Flow path: ${decision.flowPathId}` : ""}`,
          splitPathsLine,
          decision.needsHuman
            ? "- Flagged for human review: still draft a helpful, warm suggested reply (plus 2 distinct alternatives) for the manager to edit/send (nothing is auto-sent)."
            : null,
          "- Focus purely on writing a warm, concise reply (plus 2 genuinely distinct alternatives), picking open_times ids if offering/booking, and extracting any new customer name/address/email/request.",
        ]
          .filter(Boolean)
          .join("\n")
      : null;
    const writerSystem = [system, decisionGuidance].filter(Boolean).join("\n\n");
    const res = await callGeminiJson<DraftRaw>({
      system: writerSystem,
      input: writerInput,
      schema: DRAFT_SCHEMA,
    });
    writerModelUsed = res.model;
    writerLatencyMs = res.latencyMs;
    writerAttempts = res.attempts ?? null;
    const d = res.data;
    const rec: SuggestionAction =
      chat
        ? d.recommendation
        : decision
          ? (decision.action === "none" && decision.needsFlexibleReply ? "text" : decision.action)
          : d.recommendation;
    return {
      answer: d.answer ?? "",
      update_recommendation: d.update_recommendation ?? true,
      recommendation: rec,
      close_reason: chat ? d.close_reason : (decision?.closeReason ?? d.close_reason ?? null),
      summary: d.summary ?? "",
      reason: d.reason ?? "",
      message: d.message ?? "",
      alternatives: Array.isArray(d.alternatives) ? d.alternatives : [],
      time_ids: Array.isArray(d.time_ids) ? d.time_ids : [],
      book_time_id: d.book_time_id ?? null,
      book_custom_at: d.book_custom_at ?? null,
      book_person_name: d.book_person_name ?? null,
      lead: d.lead ?? emptyLead,
      want_times: d.want_times ?? null,
      thinks_estimate_booked: decision?.thinksEstimateBooked ?? false,
      call_reached_human: decision?.callReachedHuman ?? null,
      flow_path_id: decision?.flowPathId ?? null,
      follow_up_at: d.follow_up_at ?? null,
      labels_add: (decision?.labelsToAdd ?? []).map((key) => ({ key, reason: null })),
      labels_remove: [],
    };
  };

  if (!hasOpenAiKey() && hasGeminiKey()) {
    if (!chat) {
      const isTextStep =
        step === "first_text" ||
        step === "follow_up" ||
        (step === "after_call" && card.stage === "cold");
      cardDecision = await evaluateCardDecision({
        context: input,
        step,
        stage: card.stage,
        isTextStep,
        optedOut: card.optedOut,
        allowedPaths: flowConstraints.allowedPaths,
        settableLabels: kit.labels
          .filter((l) => l.setBy === "asmaa")
          .map(({ key, name, when }) => ({ key, name, when })),
      }).catch(() => null);
    }

    const skipWriter =
      !chat &&
      cardDecision !== null &&
      (cardDecision.action === "close" || (cardDecision.action === "none" && !cardDecision.needsFlexibleReply));

    if (skipWriter && cardDecision) {
      const topConfPct = Math.round(cardDecision.actionConfidence * 100);
      raw = {
        answer: "",
        update_recommendation: true,
        recommendation: cardDecision.action,
        close_reason: cardDecision.closeReason,
        summary:
          cardDecision.action === "close"
            ? `Lead closed (${cardDecision.closeReason ?? "not_interested"}) · ${topConfPct}%`
            : `No reply needed right now · ${topConfPct}%`,
        reason:
          cardDecision.lowConfidenceReason ??
          `Decided by ${cardDecision.telemetry.model} (${topConfPct}% confidence).`,
        message: "",
        alternatives: [],
        time_ids: [],
        book_time_id: null,
        lead: emptyLead,
        want_times: null,
        thinks_estimate_booked: cardDecision.thinksEstimateBooked,
        call_reached_human: cardDecision.callReachedHuman,
        flow_path_id: cardDecision.flowPathId,
        follow_up_at: null,
        labels_add: cardDecision.labelsToAdd.map((key) => ({ key, reason: null })),
        labels_remove: [],
      };
    } else if (cardDecision || chat) {
      raw = await runGeminiWriter(input, cardDecision);
    } else {
      // Decisions API temporarily unavailable: full structured read on Gemini writer.
      const res = await callGeminiJson<WriteRaw>({ system, input, schema: WRITE_SCHEMA });
      writerModelUsed = res.model;
      writerLatencyMs = res.latencyMs;
      raw = res.data;
    }
  } else {
    raw = await callModel<WriteRaw>(system, input, "next_step", WRITE_SCHEMA);
  }
  // Once more with the address they gave, or the days they asked for. An
  // address they gave in the conversation: used when we had none, or when
  // ours wasn't confirmed in the area (a form's address is often where they
  // live, not the place to paint).
  const given = clean(raw.lead.address);
  const settled = card.addressCheck?.status === "ok" && card.addressCheck.input === card.address?.trim();
  const found = given && (!card.address || (!settled && given !== card.address.trim())) ? given : null;
  // What they asked for, from her first answer: the second one may leave it out.
  const want =
    raw.want_times && (raw.want_times.days.length || raw.want_times.part_of_day !== "any")
      ? { days: raw.want_times.days, partOfDay: raw.want_times.part_of_day }
      : null;
  if ((found && (raw.recommendation === "text" || raw.recommendation === "book")) || want) {
    times = await loadTimes(card, found ?? card.address, want, allowNoAddress);
    if (times.options.length) {
      input = writeContext(card, step, kit, times.options, times.noTimes, chat);
      if (!hasOpenAiKey() && hasGeminiKey()) {
        raw = cardDecision || chat
          ? await runGeminiWriter(input, cardDecision)
          : (await callGeminiJson<WriteRaw>({ system, input, schema: WRITE_SCHEMA })).data;
      } else {
        raw = await callModel<WriteRaw>(system, input, "next_step", WRITE_SCHEMA);
      }
    }
  }

  const byId = new Map(times.options.map((time) => [time.id, time]));
  // Every {{t1}} in the text is a real open time; a made-up one becomes plain words.
  const offered = new Set<string>();
  const sanitizeText = (rawText: string) =>
    rawText
      .trim()
      // We never use em or en dashes in texts: a comma reads the same.
      .replace(/\s*[—–]\s*/g, ", ")
      .slice(0, 1000)
      .replace(/\{\{\s*(t\d+)\s*(?::\s*(day|time)\s*)?\}\}/g, (_, timeId: string, part?: string) => {
        if (!byId.has(timeId)) return part === "day" ? "a day that works for you" : "a time that works for you";
        offered.add(timeId);
        return part ? `{{${timeId}:${part}}}` : `{{${timeId}}}`;
      });
  const message = raw.recommendation === "text" ? sanitizeText(raw.message) : "";
  const seenMsgs = new Set<string>(message ? [message.toLowerCase()] : []);
  const alternatives =
    raw.recommendation === "text" && Array.isArray(raw.alternatives)
      ? raw.alternatives
          .map((alt) => ({
            label: (alt.label || "Option").trim().slice(0, 28) || "Option",
            message: sanitizeText(alt.message || ""),
          }))
          .filter((alt) => {
            if (!alt.message) return false;
            const key = alt.message.toLowerCase();
            if (seenMsgs.has(key)) return false;
            seenMsgs.add(key);
            return true;
          })
          .slice(0, 2)
      : [];
  let recommendation: SuggestionAction = raw.recommendation;
  let book: WorkflowTime | null = raw.book_time_id ? (byId.get(raw.book_time_id) ?? null) : null;
  // Manager chat override: allow booking a custom date/time outside open_times (e.g. "book her for Thursday at 2:30 PM").
  if (chat && recommendation === "book" && !book && raw.book_custom_at) {
    const startsAt = zonedTime(raw.book_custom_at, card.timezone);
    if (startsAt) {
      const settings = await read<{ people?: Array<{ id: string; name: string; connected?: boolean }> }>(
        "get_workflow_settings",
        {},
      ).catch(() => null);
      const people = settings?.people ?? [];
      const wantedName = clean(raw.book_person_name)?.toLowerCase() ?? null;
      const chosenPerson =
        (wantedName ? people.find((p) => p.name.toLowerCase().includes(wantedName)) : null) ??
        people.find((p) => p.connected) ??
        people[0] ??
        (times.options[0] ? { id: times.options[0].personId, name: times.options[0].person } : null);
      if (chosenPerson) {
        book = {
          id: "override",
          personId: chosenPerson.id,
          person: chosenPerson.name,
          startsAt,
          label: workflowTimeLabel(startsAt, card.timezone),
          near: null,
          override: true,
        };
      }
    }
  }
  const overrides: Override[] = [];
  const stop = (check: string, why: string, attention: string) => {
    recommendation = "none";
    overrides.push({ check, why, labels: [{ key: "needs_attention", reason: attention }] });
  };
  if (recommendation === "book" && !book) stop("no_time", "She wanted to book a time that isn't open any more: nothing to approve.", "Picked a time that just filled up");
  if (recommendation === "text" && !message) stop("no_text", "She recommended a text but didn't write one: nothing to approve.", "Asmaa didn't write the text");
  // Only a real upcoming appointment means an estimate is booked, whatever she read.
  const hasUpcoming = card.appointments.some((visit) => new Date(visit.startsAt).getTime() > Date.now());
  if (!chat && raw.thinks_estimate_booked && !hasUpcoming) {
    stop("estimate_claim", "She thinks an estimate is booked, but there's no upcoming appointment.", "Says an estimate is set, none is booked");
  }
  // Booking needs their name, a phone number or email, and the address (from the card or what she read).
  const missing = workflowMissing(card, raw.lead);
  if (recommendation === "book" && missing.length) {
    stop("missing_details", `She wanted to book, but we don't have their ${missing.join(", ")} yet: ask for it first.`, `Need their ${missing.join(", ")} before booking`);
  }
  // The hard rules. A manager telling her what to do in the chat overrides them.
  const block = chat ? null : bookingBlock(card);
  if (block && (recommendation === "book" || (recommendation === "text" && offered.size))) {
    stop("booking_block", `She wanted to book an estimate. ${block}`, block.slice(0, 120));
  }
  // Human-review flag from Gemini Decisions API (only for genuine escalations like complaints/complex requests).
  // Split probabilities simply hold Auto-send and present multiple options (1/3) instead of blocking with a warning.
  if (!chat && cardDecision?.needsHuman) {
    const why = "Flagged for human review by Decisions API.";
    overrides.push({
      check: "needs_human",
      why,
      labels: [{ key: "needs_attention", reason: why }],
    });
  }

  // On after_call, determine whether the latest outbound call actually reached a human
  // or hit voicemail/call-screener (deterministic transcript check overrides false positives).
  let callReachedHuman: boolean | undefined = undefined;
  if (step === "after_call" && !chat) {
    const latestOutCall = [...card.messages]
      .reverse()
      .find((m) => m.direction === "outbound" && m.channel === "call");
    const looksVoicemail = latestOutCall
      ? detectVoicemailCall(latestOutCall.call?.transcript, latestOutCall.call?.summary)
      : false;
    callReachedHuman = looksVoicemail ? false : raw.call_reached_human === true;
  }

  // Resolve the Flow graph node and any immediate non-text Flow transition from the chosen path.
  const flowStage = asFlowStage(card.stage);
  const chosenPath = raw.flow_path_id
    ? flowConstraints.allowedPaths.find((p) => p.id === raw.flow_path_id) ?? null
    : null;
  const customerNamedIso = chosenPath?.allowCustomerTime ? zonedTime(raw.follow_up_at, card.timezone) : null;
  let resolvedNodeId: string | null = flowConstraints.nodeId;
  let routedAction: FlowNextAction | null = null;
  if (step === "after_call" && card.stage === "cold" && callReachedHuman === false) {
    // Voicemail on a Cold call: if the Cold Flow is texts-only (no call nodes), keep the card
    // on its forward text cadence; otherwise follow any legacy call node's no_answer edge.
    const coldStage = activeFlow.stages.cold;
    if (coldStage.nodes.some((n) => n.kind === "call")) {
      const arrivedAt = new Date(card.createdAt);
      const findNextColdCall = (startId: string | null): string | null => {
        if (!startId) return null;
        let cur = coldStage.nodes.find((n) => n.id === startId) ?? null;
        for (let hops = 0; hops < 4 && cur; hops += 1) {
          if (cur.kind === "call") return cur.id;
          const nextEdge = coldStage.edges.find((e) => e.source === cur!.id && e.pathId !== "replied");
          cur = nextEdge ? (coldStage.nodes.find((n) => n.id === nextEdge.target) ?? null) : null;
        }
        return null;
      };
      const callCursor =
        findNextColdCall(card.flowNodeId ?? null) ??
        (() => {
          const first = advanceFlow(activeFlow, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, arrivedAt, card.timezone);
          if (first.kind === "wait_manual") return first.node.id;
          if (first.kind === "schedule_wait") {
            const afterWait = advanceFlow(activeFlow, { stage: "cold", nodeId: first.node.id }, { kind: "wait_elapsed" }, arrivedAt, card.timezone);
            if (afterWait.kind === "wait_manual") return afterWait.node.id;
          }
          return "cold_call_1";
        })();
      const onNoAnswer = advanceFlow(
        activeFlow,
        { stage: "cold", nodeId: callCursor },
        { kind: "call_outcome", outcome: "no_answer" },
        new Date(),
        card.timezone,
      );
      if (onNoAnswer.kind === "run_ai") {
        resolvedNodeId = onNoAnswer.node.id;
      }
    }
  } else if (flowStage && flowConstraints.nodeId && chosenPath) {
    const routed = advanceFlow(
      activeFlow,
      { stage: flowStage, nodeId: flowConstraints.nodeId },
      { kind: "ai_path_selected", pathId: chosenPath.id, customerNamedIso },
      new Date(),
      card.timezone,
    );
    if (routed.kind === "run_ai") {
      resolvedNodeId = routed.node.id;
    } else if (routed.kind !== "noop" && recommendation !== "text" && recommendation !== "book") {
      routedAction = routed;
      if ("node" in routed) resolvedNodeId = routed.node.id;
    }
  }

  // If Asmaa decides "Nothing to send now" (without flagging needs_attention) while on
  // a Flow text node that leads to a wait (e.g. after a voicemail or existing text in
  // Maybe's daily loop), advance to that wait node instead of stranding the card off-flow.
  if (!chat && recommendation === "none" && !routedAction && flowStage && resolvedNodeId) {
    const hasNeedsAttention =
      overrides.some((o) => o.labels?.some((l) => l.key === "needs_attention")) ||
      raw.labels_add.some((l) => l.key?.trim() === "needs_attention");
    const activeNode = activeFlow.stages[flowStage].nodes.find((n) => n.id === resolvedNodeId) ?? null;
    if (!hasNeedsAttention && activeNode?.kind === "text") {
      const waitNext = advanceFlow(
        activeFlow,
        { stage: flowStage, nodeId: resolvedNodeId },
        { kind: "text_sent" },
        new Date(),
        card.timezone,
      );
      if (waitNext.kind === "schedule_wait") {
        routedAction = waitNext;
        resolvedNodeId = waitNext.node.id;
      }
    }
  }

  // Never overwrite an active future wait node on the card during a manual re-read/retry;
  // suggestion.flowNodeId carries the forward text node so sending advances cleanly from it.
  const currentCardNode =
    flowStage && card.flowNodeId
      ? activeFlow.stages[flowStage].nodes.find((n) => n.id === card.flowNodeId) ?? null
      : null;
  const keepActiveWaitCursor =
    !routedAction &&
    currentCardNode?.kind === "wait" &&
    Boolean(card.followUpAt && Date.parse(card.followUpAt) > Date.now());
  const savedFlowNodeId = keepActiveWaitCursor ? card.flowNodeId : resolvedNodeId;

  const suggestion: WorkflowSuggestion = {
    action: recommendation,
    summary: raw.summary.trim().slice(0, 160),
    reason: (overrides.at(-1)?.why ?? raw.reason).trim().slice(0, 300),
    message: recommendation === "text" ? message : "",
    ...(recommendation === "text" && alternatives.length ? { alternatives } : {}),
    times: recommendation === "text" ? [...offered].flatMap((timeId) => byId.get(timeId) ?? []) : [],
    book: recommendation === "book" ? book : null,
    lead: leadOf(raw.lead),
    options: times.options,
    noTimes: times.noTimes,
    days: times.days,
    followUpAt: customerNamedIso,
    closeReason: recommendation === "close" ? (raw.close_reason ?? "not_interested") : null,
    step,
    flowNodeId: resolvedNodeId,
    flowPathId: chosenPath?.id ?? null,
    want,
  };
  return {
    answer: raw.answer.trim().slice(0, 2000),
    update: chat ? raw.update_recommendation : true,
    suggestion,
    routedAction,
    flowAutoSend:
      !cardDecision?.holdAutoSend &&
      (resolvedNodeId && flowStage
        ? Boolean(activeFlow.stages[flowStage].nodes.find((n) => n.id === resolvedNodeId)?.config.autoSend)
        : flowConstraints.autoSend),
    save: {
      recommendation,
      asked: raw.recommendation,
      summary: suggestion.summary,
      reason: raw.reason.trim().slice(0, 300),
      suggestion,
      lead: suggestion.lead,
      labelsAdd: labelsOut(raw.labels_add),
      labelsRemove: raw.labels_remove,
      flowNodeId: savedFlowNodeId,
      ...(callReachedHuman !== undefined ? { callReachedHuman } : {}),
      followUpAt: null,
      overrides,
      detail: {
        step,
        model: writerModelUsed ?? cardDecision?.telemetry.model ?? model(),
        prompts: used,
        input,
        answer: raw,
        manager: chat,
        ...(cardDecision
          ? {
              decision: {
                model: cardDecision.telemetry.model,
                latencyMs: cardDecision.telemetry.latencyMs,
                inputTokens: cardDecision.telemetry.inputTokens,
                actionConfidence: cardDecision.actionConfidence,
                flowPathConfidence: cardDecision.flowPathConfidence,
                callReachedHumanProbability: cardDecision.callReachedHumanProbability,
                lowConfidenceReason: cardDecision.lowConfidenceReason,
                answers: cardDecision.telemetry.answers,
              },
            }
          : {}),
        ...(writerModelUsed ? { writer: { model: writerModelUsed, latencyMs: writerLatencyMs, ...(writerAttempts ? { attempts: writerAttempts } : {}) } } : {}),
      },
    },
  };
}

async function saveRead(cardId: string, step: WorkflowStep, payload: Record<string, unknown>): Promise<{ next: WorkflowStep | null; cardId: string }> {
  const supabase = await db();
  const { data, error } = await supabase.rpc("workflow_save_read", { requested_card: cardId, requested_step: step, requested_read: payload });
  revalidateBoard();
  if (error) throw new Error(error.message);
  return { next: (data?.next as WorkflowStep | null) ?? null, cardId: (data?.cardId as string | undefined) ?? cardId };
}

type ReadResult = { answer: string; update: boolean; suggestion: WorkflowSuggestion | null };

/** Apply a deterministic Flow engine action to a card in the database. */
async function applyFlowAction(cardId: string, action: FlowNextAction): Promise<void> {
  const supabase = await db();
  if (action.kind === "schedule_wait") {
    await supabase.rpc("workflow_apply_flow_step", {
      requested_card: cardId,
      requested_node_id: action.node.id,
      requested_follow_up_at: action.waitUntil,
      requested_summary: `Flow wait: ${action.node.label}`,
    });
    revalidateBoard();
    return;
  }
  if (action.kind === "wait_manual") {
    const sla = action.slaMinutes ? ` (within ${action.slaMinutes} min)` : "";
    await supabase.rpc("workflow_apply_flow_step", {
      requested_card: cardId,
      requested_node_id: action.node.id,
      requested_clear_follow_up: true,
      requested_attention: `${action.node.label}${sla}`,
      requested_summary: `Flow step due: ${action.node.label}${sla}`,
    });
    revalidateBoard();
    return;
  }
  if (action.kind === "move_stage") {
    await supabase.rpc("workflow_apply_flow_step", {
      requested_card: cardId,
      requested_node_id: action.nodeId ?? null,
      requested_move_to: action.targetStage,
      requested_clear_follow_up: true,
      requested_summary: action.reason,
    });
    revalidateBoard();
    return;
  }
  if (action.kind === "close_card") {
    await supabase.rpc("workflow_apply_flow_step", {
      requested_card: cardId,
      requested_node_id: action.nodeId ?? null,
      requested_close_reason: action.closeReason,
      requested_clear_follow_up: true,
      requested_summary: action.reason,
    });
    revalidateBoard();
    return;
  }
  if (action.kind === "run_ai") {
    await supabase.rpc("workflow_apply_flow_step", {
      requested_card: cardId,
      requested_node_id: action.node.id,
      requested_next_read: action.promptKey,
      requested_clear_follow_up: true,
      requested_summary: `Flow step: ${action.node.label}`,
    });
    revalidateBoard();
    await readCard(cardId, action.promptKey, null, 1, action.node.id);
    return;
  }
  // noop: no outgoing step in the Flow graph — clear any stale timer/read and stop.
  await supabase.rpc("workflow_apply_flow_step", {
    requested_card: cardId,
    requested_clear_follow_up: true,
    requested_summary: `Flow stopped: ${action.reason}`,
  });
  revalidateBoard();
}

/** Advance a card strictly along the active Flow graph for a lifecycle event. */
async function advanceCardFlow(cardId: string, event: FlowEvent, overrideNodeId?: string | null): Promise<void> {
  const [card, activeFlow] = await Promise.all([getWorkflowCard(cardId, false), loadActiveFlow()]);
  const flowStage = asFlowStage(card.stage);
  if (!flowStage) return;
  const stageNodes = activeFlow.stages[flowStage].nodes;
  const cardNode = card.flowNodeId ? stageNodes.find((n) => n.id === card.flowNodeId) ?? null : null;
  // When sending a drafted text while the card was sitting on a wait node, advance from the draft's forward text node.
  const nodeId =
    overrideNodeId ??
    (event.kind === "text_sent" && cardNode?.kind === "wait" && card.suggestion?.flowNodeId
      ? card.suggestion.flowNodeId
      : card.flowNodeId ?? card.suggestion?.flowNodeId ?? null);
  const action = advanceFlow(activeFlow, { stage: flowStage, nodeId }, event, new Date(), card.timezone);
  await applyFlowAction(cardId, action);
}

/** Runs lead sorting via Gemini Decisions API (`gemini-decision-1`), calling the writer only when lead fields need extraction. */
async function runSortClassification(
  system: string,
  input: Record<string, unknown>,
  mode: "maybe_lead" | "existing_customer",
): Promise<{ raw: SortRaw; modelUsed: string; decisionDetail?: Record<string, unknown> }> {
  const emptyLead: WorkflowLeadFields = { name: null, address: null, email: null, phone: null, request: null };
  if (hasOpenAiKey() || !hasGeminiKey()) {
    const raw = await callModel<SortRaw>(system, input, "sort", SORT_SCHEMA);
    return { raw, modelUsed: model() };
  }

  const decision = await evaluateSortDecision({ context: input, mode }).catch(() => null);
  if (!decision) {
    const res = await callGeminiJson<SortRaw>({ system, input, schema: SORT_SCHEMA });
    return { raw: res.data, modelUsed: res.model };
  }

  const labelsAdd: LabelOut[] = [];
  if (decision.needsHuman) {
    labelsAdd.push({ key: "needs_attention", reason: "Flagged for human review by Decisions API" });
  }

  const confPct = Math.round(decision.verdictConfidence * 100);
  let summary = `Sorted as ${decision.verdict.replace("_", " ")} (${confPct}%)`;
  let reason = decision.lowConfidenceReason ?? `Decided by ${decision.telemetry.model} (${confPct}% confidence).`;
  let lead = emptyLead;

  if (decision.verdict === "lead" || decision.verdict === "new_project") {
    const extract = await callGeminiJson<SortExtractRaw>({
      system: `${system}\n\nThe contact has already been classified as "${decision.verdict}". Extract any customer name, address, email, phone, and painting project request from the conversation, plus a short summary and reason.`,
      input,
      schema: SORT_EXTRACT_SCHEMA,
    }).catch(() => null);
    if (extract) {
      summary = extract.data.summary || summary;
      reason = extract.data.reason || reason;
      lead = extract.data.lead ?? emptyLead;
    }
  }

  return {
    raw: {
      verdict: decision.verdict,
      summary,
      reason,
      lead,
      labels_add: labelsAdd,
      labels_remove: [],
    },
    modelUsed: decision.telemetry.model,
    decisionDetail: {
      model: decision.telemetry.model,
      latencyMs: decision.telemetry.latencyMs,
      inputTokens: decision.telemetry.inputTokens,
      verdictConfidence: decision.verdictConfidence,
      needsHumanProbability: decision.needsHumanProbability,
      lowConfidenceReason: decision.lowConfidenceReason,
      answers: decision.telemetry.answers,
    },
  };
}

/**
 * Asmaa reads a card at a step and saves her read: sort a maybe lead's
 * message (the rules act on her verdict, and a lead or "not sure yet" gets
 * its reply written straight after), or write the one recommendation.
 */
async function readCard(
  id: string,
  step: WorkflowStep | null,
  chat: WorkflowChatLine[] | null,
  depth = 0,
  targetNodeId: string | null = null,
): Promise<ReadResult> {
  const [card, kit] = await Promise.all([getWorkflowCard(id, false), loadKit()]);
  if (card.stage === "booked" || card.stage === "closed") throw new Error("This card is done: Asmaa doesn't read Booked or Closed cards.");
  if (card.aiOff) throw new Error(`Asmaa is off for this number (${card.aiOff}).`);
  const cardRead = card.readStep && !isFlowSignal(card.readStep) ? card.readStep : null;
  const at = step ?? (chat ? naturalStep(card) : (cardRead ?? naturalStep(card)));
  if (at === "sort") {
    const { text: system, used } = instructions("sort", kit);
    const input = sortContext(card, kit);
    const { raw, modelUsed, decisionDetail } = await runSortClassification(system, input, "maybe_lead");
    const saved = await saveRead(card.id, "sort", {
      verdict: raw.verdict,
      summary: raw.summary.trim().slice(0, 160),
      reason: raw.reason.trim().slice(0, 300),
      lead: leadOf(raw.lead),
      labelsAdd: labelsOut(raw.labels_add),
      labelsRemove: raw.labels_remove,
      detail: {
        step: "sort",
        model: modelUsed,
        prompts: used,
        input,
        answer: raw,
        ...(decisionDetail ? { decision: decisionDetail } : {}),
      },
    });
    if (saved.next && depth === 0) {
      const nextNodeId =
        saved.next === "maybe_reply"
          ? raw.verdict === "lead" || raw.verdict === "new_project"
            ? "maybe_reply_lead"
            : "maybe_reply_unclear"
          : null;
      return readCard(saved.cardId, saved.next, null, 1, nextNodeId);
    }
    return { answer: "", update: true, suggestion: null };
  }
  const result = await decide(card, at, kit, chat, targetNodeId);
  if (!result.update) return { answer: result.answer, update: false, suggestion: null };
  await saveRead(card.id, at, result.save);
  if (!chat && result.routedAction) {
    await applyFlowAction(card.id, result.routedAction);
  }
  if (!chat && systemOrg() && !isReminderDue(card)) {
    await sendOnHerOwn(card, result.suggestion, result.save.overrides.length > 0, result.flowAutoSend);
  }
  return { answer: result.answer, update: true, suggestion: result.suggestion };
}

/**
 * The background reader sends a text when the active Flow node has Auto-send on:
 * only a text the rules didn't change. The database checks texting hours; anything
 * refused stays Reply ready for a manager. Right after sending, advances the Flow
 * strictly along the graph (`text_sent`).
 */
async function sendOnHerOwn(
  card: WorkflowCardDetail,
  suggestion: WorkflowSuggestion,
  changedByRules: boolean,
  flowAutoSend = false,
) {
  if (suggestion.action !== "text" || changedByRules || !suggestion.message.trim()) return;
  try {
    if (!flowAutoSend) {
      const settings = await read<{ auto?: WorkflowStep[] }>("get_workflow_settings", {});
      if (!suggestion.step || !settings?.auto?.includes(suggestion.step)) return;
    }
    const byId = new Map(suggestion.times.map((time) => [time.id, time]));
    const mentions = [...suggestion.message.matchAll(new RegExp(TIME_SLOT.source, "g"))];
    // An offered time she can't name is a text a person should look at.
    if (mentions.some((match) => !byId.has(match[1]))) return;
    const body = suggestion.message.replace(new RegExp(TIME_SLOT.source, "g"), (_, timeId: string, part?: string) =>
      workflowTextTime(byId.get(timeId)!.startsAt, card.timezone, part === "day" || part === "time" ? part : null),
    );
    const supabase = await db();
    const { error } = await supabase.rpc("workflow_send_text", {
      requested_card: card.id,
      requested_body: body,
      ...leadArgs(suggestion.lead),
      requested_edited: false,
      requested_auto: true,
    });
    if (error) return;
    const offered = [...new Set(mentions.map((match) => match[1]))].flatMap((timeId) => {
      const time = byId.get(timeId)!;
      const dayOnly = mentions.every((match) => match[1] !== timeId || match[2] === "day");
      return dayOnly ? [] : [{ personId: time.personId, person: time.person, startsAt: time.startsAt, dayOnly: false }];
    });
    if (offered.length) await supabase.rpc("workflow_save_offered", { requested_card: card.id, requested_offered: offered.slice(0, 6) });
    // Advance strictly along the Flow graph after sending (wait, close, or nothing).
    await advanceCardFlow(card.id, { kind: "text_sent" }, suggestion.flowNodeId ?? card.flowNodeId ?? null).catch(() => null);
  } catch {
    // Left for approval.
  }
}

/** Process one event from `private.workflow_event_queue` through the single pure reducer and atomic commit RPC. */
export async function processWorkflowEvent(input: {
  eventId: string;
  cardId: string;
  eventType: string;
  payload: Record<string, unknown>;
}): Promise<ActionResult> {
  if (!systemOrg()) return { ok: false, error: "Only the background runner processes queued events." };
  try {
    const [card, activeFlow] = await Promise.all([getWorkflowCard(input.cardId, false), loadActiveFlow()]);
    const state: ReducerCardState = {
      id: card.id,
      stage: card.stage,
      flowNodeId: card.flowNodeId ?? null,
      followUpAt: card.followUpAt ?? null,
      snoozed: Boolean(card.snoozed),
      snoozedUntil: card.snoozedUntil ?? null,
      waitingOnThem: card.labels.some((l) => l.key === "waiting_on_them"),
      hasLead: Boolean(card.leadId),
      timezone: card.timezone,
      createdAt: card.createdAt,
    };

    const p = input.payload ?? {};
    let event: WorkflowEventInput | null = null;
    if (input.eventType === "lead_created") event = { type: "lead_created", arrivedAt: typeof p.arrivedAt === "string" ? p.arrivedAt : undefined };
    else if (input.eventType === "inbound_message") event = { type: "inbound_message", channel: (p.channel === "email" || p.channel === "call" ? p.channel : "sms") };
    else if (input.eventType === "outbound_message") event = { type: "outbound_message", channel: (p.channel === "email" || p.channel === "call" ? p.channel : "sms"), answered: Boolean(p.answered) };
    else if (input.eventType === "call_notes_ready") event = { type: "call_notes_ready", reachedHuman: Boolean(p.reachedHuman) };
    else if (input.eventType === "manual_send") event = { type: "manual_send", nodeId: typeof p.nodeId === "string" ? p.nodeId : null };
    else if (input.eventType === "wait_elapsed") event = { type: "wait_elapsed" };
    else if (input.eventType === "snooze_elapsed") event = { type: "snooze_elapsed" };
    else if (input.eventType === "appointment_booked" || input.eventType === "calendar_booked") {
      event = { type: "appointment_booked", source: input.eventType === "calendar_booked" ? "calendar" : "serviceflow", label: typeof p.label === "string" ? p.label : undefined };
    } else if (input.eventType === "deal_changed" && (p.dealState === "proposal_sent" || p.dealState === "job_won" || p.dealState === "lost")) {
      event = { type: "deal_changed", dealState: p.dealState };
    }

    if (!event) return { ok: true };

    const transition = reduceWorkflowEvent(state, event, activeFlow, null, new Date());
    const supabase = await db();
    const { error } = await supabase.rpc("workflow_commit_transition", {
      requested_card: card.id,
      requested_transition: transition,
      requested_event: input.eventId,
    });
    if (error) throw new Error(error.message);
    revalidateBoard();
    return { ok: true };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "Failed to process workflow event." };
  }
}

/** Background runner entry point: runs queued Flow events (wait elapsed / call outcome / text sent) or AI reads. */
export async function runScheduledCardStep(id: string): Promise<ActionResult & { suggestion?: WorkflowSuggestion | null }> {
  if (!systemOrg()) await requireStaff();
  try {
    const card = await getWorkflowCard(id, false);
    if (card.readStep === "flow_wait") {
      await advanceCardFlow(id, { kind: "wait_elapsed" });
      return { ok: true, suggestion: null };
    }
    if (card.readStep === "flow_call_no_answer") {
      await advanceCardFlow(id, { kind: "call_outcome", outcome: "no_answer" });
      return { ok: true, suggestion: null };
    }
    if (card.readStep === "flow_text_sent") {
      await advanceCardFlow(id, { kind: "text_sent" });
      return { ok: true, suggestion: null };
    }
    const { suggestion } = await readCard(id, null, null);
    return { ok: true, suggestion };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "Flow step failed." };
  }
}

/** Asmaa reads a card now (its due step, or the natural one) and saves her recommendation. */
export async function suggestNext(id: string): Promise<ActionResult & { suggestion?: WorkflowSuggestion | null }> {
  // The background reader (app/api/workflows/draft) has no signed-in user.
  if (!systemOrg()) await requireStaff();
  try {
    const { suggestion } = await readCard(id, null, null);
    return { ok: true, suggestion };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "Asmaa couldn't read the card." };
  }
}

type SortConversation = {
  conversationId: string;
  name: string | null;
  now: string;
  timezone: string;
  state: string | null;
  messages: { direction: string; channel: string; at: string; text: string | null }[];
  jobs: unknown[];
  proposals: unknown[];
  appointments: unknown[];
};

/**
 * A message from a customer with work on the go (or an estimate booked): no
 * card, but Asmaa checks whether it's a new project, which makes a new deal
 * and a Warm leads card. For the background reader only.
 */
export async function sortWorkflowConversation(conversationId: string): Promise<ActionResult> {
  if (!systemOrg()) return { ok: false, error: "Only the background reader sorts conversations." };
  try {
    const [kit, found] = await Promise.all([loadKit(), read<SortConversation>("workflow_sort_context", { requested_conversation: conversationId })]);
    const { text: system, used } = instructions("sort", kit);
    const input = {
      step: WORKFLOW_PROMPT_NAMES.sort,
      sorting: "existing_customer",
      now: found.now,
      timezone: found.timezone,
      customer: { name: found.name },
      where_they_are_with_us: found.state,
      conversation: found.messages.map((message) => ({
        from: message.direction === "inbound" ? "them" : "us",
        type: message.channel,
        at: message.at,
        text: message.text,
      })),
      jobs: found.jobs,
      proposals: found.proposals,
      appointments: found.appointments,
      labels_now: [],
      labels_you_can_set: [],
    };
    const { raw, modelUsed, decisionDetail } = await runSortClassification(system, input, "existing_customer");
    const supabase = await db();
    const { data, error } = await supabase.rpc("workflow_save_sort", {
      requested_conversation: conversationId,
      requested_read: {
        verdict: raw.verdict,
        summary: raw.summary.trim().slice(0, 160),
        reason: raw.reason.trim().slice(0, 300),
        lead: leadOf(raw.lead),
        detail: {
          step: "sort",
          model: modelUsed,
          prompts: used,
          input,
          answer: raw,
          ...(decisionDetail ? { decision: decisionDetail } : {}),
        },
      },
    });
    if (error) throw new Error(error.message);
    if (data?.next && data?.cardId) await readCard(data.cardId as string, data.next as WorkflowStep, null, 1);
    return { ok: true };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "Asmaa couldn't sort it." };
  }
}

/**
 * The manager's chat with Asmaa about a card. She answers questions from what
 * is on the card, and an instruction replaces the saved recommendation
 * (returned, to approve as usual). Nothing here reaches the customer.
 */
export async function chatWorkflowAI(
  id: string,
  lines: WorkflowChatLine[],
): Promise<ActionResult & { answer?: string; suggestion?: WorkflowSuggestion | null }> {
  await requireStaff();
  const chat = lines
    .filter((line) => (line.from === "you" || line.from === "ai") && typeof line.text === "string" && line.text.trim())
    .slice(-12)
    .map((line) => ({ from: line.from, text: line.text.trim().slice(0, 1000) }));
  if (!chat.length || chat[chat.length - 1].from !== "you") return { ok: false, error: "Ask Asmaa something." };
  try {
    const result = await readCard(id, null, chat);
    return { ok: true, answer: result.answer, suggestion: result.update ? result.suggestion : undefined };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "Asmaa couldn't answer." };
  }
}

/**
 * Draft a follow-up text immediately using the follow_up step (never blocked
 * by missed-call or waiting-on-them rules). Used by "Create follow-up" and
 * when opening a card whose snooze reminder just came due.
 */
export async function draftWorkflowFollowUp(
  id: string,
): Promise<ActionResult & { suggestion?: WorkflowSuggestion | null }> {
  await requireStaff();
  try {
    const result = await readCard(id, "follow_up", [
      {
        from: "you",
        text: "The manager clicked Create follow-up. Always write a short, ready-to-send follow-up text now (step: 'text'). Never return 'none' even if a previous call has no summary or transcript.",
      },
    ]);
    return { ok: true, suggestion: result.suggestion };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "Asmaa couldn't draft a follow-up." };
  }
}

/**
 * What just happened on the card: a new lead form, a missed call, a
 * voicemail, a call we answered, a text, an email or a follow-up that came
 * due. Plain facts; the step's prompt decides what to do with them.
 */
function describeTrigger(card: WorkflowCardDetail, step: WorkflowStep) {
  const created = new Date(card.createdAt).getTime();
  const inbound = card.messages.filter((message) => message.direction === "inbound");
  const last = inbound.at(-1);
  const isLeadForm = card.kind === "lead" && !inbound.some((message) => new Date(message.at).getTime() >= created);
  const reminderDue = isReminderDue(card);
  const typeOf = (message: (typeof inbound)[number]) =>
    message.channel === "call"
      ? message.text?.startsWith("Voicemail:")
        ? "voicemail"
        : message.call?.answered
          ? "answered_call"
          : "missed_call"
      : message.channel === "email"
        ? "email"
        : "text";
  // A follow-up or snooze reminder whose time has come (a reply would have cleared it).
  const type = step === "follow_up"
    ? reminderDue
      ? "reminder_follow_up"
      : "follow_up"
    : isLeadForm || !last
      ? card.kind === "lead"
        ? "lead_form"
        : card.kind
      : typeOf(last);
  const at = step === "follow_up" && reminderDue && card.snoozedUntil
    ? card.snoozedUntil
    : isLeadForm || !last
      ? card.createdAt
      : last.at;
  // Missed calls back to back, with nothing from us in between.
  let missedInARow = 0;
  for (const message of [...card.messages].reverse()) {
    if (message.direction === "outbound") break;
    if (message.channel === "call" && typeOf(message) === "missed_call") missedInARow += 1;
    else break;
  }
  const before = card.messages.filter((message) => new Date(message.at).getTime() < new Date(at).getTime());
  const history = card.history;
  return {
    type,
    at: workflowTimeLabel(at, card.timezone),
    reminder_due: reminderDue,
    missed_calls_in_a_row: missedInARow,
    // Nothing from them or us before this, and no other deals, proposals or jobs.
    first_contact:
      !before.length &&
      !(history?.deals.some((deal) => !deal.thisCard) || history?.proposals.length || history?.jobs.length || history?.pastVisits.length),
    // Only actual outbound texts/emails count — never outbound phone calls or scheduled reminders.
    we_texted_since: card.messages.some(
      (message) =>
        message.direction === "outbound" &&
        (message.channel === "sms" || message.channel === "email") &&
        !message.scheduled &&
        !message.failed &&
        new Date(message.at).getTime() > new Date(at).getTime(),
    ),
  };
}

/**
 * "2026-11-17 10:00" in the company's time zone as an ISO time, for the AI's
 * follow-up pick. Null when it isn't a real, future time.
 */
function zonedTime(local: string | null | undefined, timeZone: string): string | null {
  const match = local?.trim().match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
  if (!match) return null;
  const [year, month, day, hour, minute] = match.slice(1).map(Number);
  const asUtc = Date.UTC(year, month - 1, day, hour, minute);
  // The zone's offset at that moment: how that UTC instant reads there.
  const there = new Date(new Date(asUtc).toLocaleString("en-US", { timeZone }));
  const here = new Date(new Date(asUtc).toLocaleString("en-US", { timeZone: "UTC" }));
  const at = new Date(asUtc - (there.getTime() - here.getTime()));
  return Number.isNaN(at.getTime()) || at.getTime() <= Date.now() ? null : at.toISOString();
}

/** Their deals, proposals, jobs and past visits, in words the AI reads easily. */
function describeHistory(card: WorkflowCardDetail) {
  const history = card.history;
  if (!history) return null;
  const day = (iso: string | null) => (iso ? new Date(iso).toLocaleDateString("en-CA", { timeZone: card.timezone, year: "numeric", month: "short", day: "numeric" }) : null);
  return {
    // No deal status: whether an estimate is booked comes from appointments_booked only.
    deals: history.deals.map((deal) => ({ started: day(deal.createdAt), address: deal.address, this_card: deal.thisCard })),
    proposals: history.proposals.map((proposal) => ({
      name: proposal.name,
      status: proposal.status,
      amount: proposal.amountCents ? money(proposal.amountCents) : null,
      sent: day(proposal.sentAt),
      accepted: day(proposal.acceptedAt),
      declined: day(proposal.declinedAt),
    })),
    jobs: history.jobs.map((job) => ({
      name: job.name,
      status: job.status,
      amount: job.amountCents ? money(job.amountCents) : null,
      scheduled: job.scheduledOn,
      completed: job.completedOn,
      address: job.address,
    })),
    past_visits: history.pastVisits.map((visit) => ({ when: day(visit.startsAt), status: visit.status })),
  };
}


/**
 * One day's openings for a card, for picking a time by hand: each connected
 * salesperson's visits, drives and open blocks on `date` (YYYY-MM-DD, up to
 * four weeks out). Empty when nobody has room that day.
 */
function stripBlockDrives(days: DrawnDay[]): DrawnDay[] {
  return days.map((day) => ({
    ...day,
    visits: day.visits.map((visit) => ({ ...visit, driveFrom: null, driveTo: null })),
    blocks: day.blocks.map((block) => ({ ...block, before: null, after: null })),
  }));
}

export async function getWorkflowDay(
  id: string,
  date: string,
  address: string | null,
  /** A time held for this customer: drawn as a visit, so open times go around it. */
  ownHold?: Pick<WorkflowTime, "personId" | "startsAt"> | null,
): Promise<ActionResult & { days?: DrawnDay[]; hasAddress?: boolean }> {
  await requireStaff();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return { ok: false, error: "Pick a day." };
  try {
    const card = await staffRead<WorkflowCardDetail>("workflow_card", { requested_card: id });
    const route = await routeFrom(card, card.address ?? clean(address));
    const where = route.where ?? null;
    const allowed = new Set(card.people.filter((person) => person.connected).map((person) => person.id));
    const reply = await callEdge<{ days?: DrawnDay[] }>("booking", {
      address: where,
      minutes: card.settings.minutes,
      days: [date],
      includeDay: true,
      window: "any",
      holds: [
        ...holdsFor(card),
        ...(ownHold
          ? [
              {
                userId: ownHold.personId,
                startsAt: ownHold.startsAt,
                endsAt: new Date(Date.parse(ownHold.startsAt) + card.settings.minutes * 60_000).toISOString(),
                location: where,
                title: `Held for ${(card.name ?? "them").split(" ")[0]} · not booked`,
              },
            ]
          : []),
      ],
    });
    const days = mergeHeld(reply.days ?? []).filter((day) => day.date === date && allowed.has(day.userId));
    return { ok: true, days: where ? days : stripBlockDrives(days), hasAddress: Boolean(where) };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "That day couldn't load." };
  }
}

/** "Show more dates": open times for the two weeks from `from`, one per person per day, with their days drawn. */
export async function getWorkflowMoreTimes(
  id: string,
  from: string,
  address: string | null,
): Promise<ActionResult & { options?: WorkflowTime[]; days?: DrawnDay[]; hasAddress?: boolean }> {
  await requireStaff();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(from)) return { ok: false, error: "Pick a day." };
  try {
    const card = await staffRead<WorkflowCardDetail>("workflow_card", { requested_card: id });
    const route = await routeFrom(card, card.address ?? clean(address));
    const where = route.where ?? null;
    const allowed = new Set(card.people.filter((person) => person.connected).map((person) => person.id));
    const reply = await callEdge<{ windows?: Window[]; days?: DrawnDay[] }>("booking", {
      address: where,
      minutes: card.settings.minutes,
      from,
      window: "any",
      holds: holdsFor(card),
    });
    const days = mergeHeld(reply.days ?? []).filter((day) => allowed.has(day.userId));
    return {
      ok: true,
      options: optionsFrom(card, reply.windows ?? [], allowed, `m${from}-`, Boolean(where)),
      days: where ? days : stripBlockDrives(days),
      hasAddress: Boolean(where),
    };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "More dates couldn't load." };
  }
}

const leadArgs = (lead: WorkflowLeadFields) => ({
  requested_name: clean(lead.name),
  requested_address: clean(lead.address),
  requested_email: clean(lead.email),
  requested_request: clean(lead.request),
  requested_phone: clean(lead.phone),
});

/**
 * Send the approved text (making them a lead first when their name and
 * address are known), and remember the times it offered so their reply can
 * be booked as exactly that time.
 */
export async function approveText(
  id: string,
  message: string,
  lead: WorkflowLeadFields,
  offered: (Pick<WorkflowTime, "personId" | "person" | "startsAt"> & { dayOnly?: boolean })[] = [],
  /** A time in the text was swapped for another before sending. */
  edited = false,
  /** Text or email; null goes the way they last wrote. */
  channel: WorkflowReplyChannel | null = null,
  /** Optional custom follow-up chosen in the draft box before clicking Send. */
  followUpOverride?: { set: true; at: string | null },
): Promise<ActionResult> {
  const sent = await staffWrite(
    "workflow_send_text",
    { requested_card: id, requested_body: message, ...leadArgs(lead), requested_edited: edited, requested_channel: channel },
    PATHS,
  );
  if (!sent.ok) return sent;
  const times = offered
    .filter((item) => !item.dayOnly)
    .slice(0, 6)
    .map(({ personId, person, startsAt }) => ({ personId, person, startsAt, dayOnly: false }));
  // The text went out either way; a miss here only loses the shortcut.
  if (times.length) await staffWrite("workflow_save_offered", { requested_card: id, requested_offered: times }, PATHS).catch(() => null);
  // Advance strictly along the active Flow graph (schedule next Wait, Close, or stop).
  await advanceCardFlow(id, { kind: "text_sent" }).catch(() => null);
  if (followUpOverride?.set) {
    await staffWrite("workflow_set_follow_up", { requested_card: id, requested_follow_up_at: followUpOverride.at }, PATHS).catch(() => null);
  }
  return sent;
}

/** Book the approved time (supports manager override and custom duration from flexible calendar). */
export async function approveBooking(
  id: string,
  time: Pick<WorkflowTime, "personId" | "startsAt" | "override" | "minutes">,
  lead: WorkflowLeadFields,
): Promise<ActionResult> {
  return staffWrite(
    "workflow_book",
    {
      requested_card: id,
      requested_person: time.personId,
      requested_starts_at: time.startsAt,
      requested_override: Boolean(time.override),
      requested_minutes: time.minutes ?? null,
      ...leadArgs(lead),
    },
    [...PATHS, "/appointments", "/pipeline/sales"],
  );
}

/** Close a card, with why. */
export async function closeWorkflowCard(id: string, reason: WorkflowCloseReason, note?: string | null): Promise<ActionResult> {
  return staffWrite("workflow_close", { requested_card: id, requested_reason: reason, requested_note: note ?? null }, PATHS);
}

/** Snooze a card until they message (`until` null) or until a reminder time. */
export async function snoozeWorkflowCard(id: string, until: string | null): Promise<ActionResult> {
  return staffWrite("workflow_snooze", { requested_card: id, requested_until: until }, PATHS);
}

/** Wake a snoozed card now. */
export async function wakeWorkflowCard(id: string): Promise<ActionResult> {
  return staffWrite("workflow_wake", { requested_card: id }, PATHS);
}

/** Override or clear the scheduled follow-up time attached to a card's last sent message. */
export async function setWorkflowFollowUp(id: string, at: string | null): Promise<ActionResult> {
  return staffWrite("workflow_set_follow_up", { requested_card: id, requested_at: at }, PATHS);
}

/** Clear "Waiting for a reply" without snoozing the card; a newer inbound message alerts again. */
export async function dismissWorkflowReply(id: string): Promise<ActionResult> {
  return staffWrite("workflow_dismiss_reply", { requested_card: id }, PATHS);
}

/** Undo "No reply needed" on a card. */
export async function undismissWorkflowReply(id: string): Promise<ActionResult> {
  return staffWrite("workflow_undismiss_reply", { requested_card: id }, PATHS);
}

/** Update customer name, address, or email directly from the card sidebar; re-checks the service area when address changes. */
export async function updateWorkflowContact(
  id: string,
  fields: { name?: string; address?: string; email?: string },
): Promise<ActionResult> {
  const result = await staffWrite(
    "workflow_update_contact",
    {
      requested_card: id,
      requested_name: fields.name !== undefined ? fields.name : null,
      requested_address: fields.address !== undefined ? fields.address : null,
      requested_email: fields.email !== undefined ? fields.email : null,
    },
    [...PATHS, "/pipeline/sales"],
  );
  if (!result.ok) return result;
  if (fields.address?.trim()) {
    const fresh = await staffRead<WorkflowCardDetail>("workflow_card", { requested_card: id }).catch(() => null);
    if (fresh) await checkAddress(fresh, fields.address.trim()).catch(() => null);
  }
  return result;
}

/** Reopen a closed card: back to Warm leads (Maybe lead without a deal). */
export async function reopenWorkflowCard(id: string): Promise<ActionResult> {
  return staffWrite("workflow_reopen", { requested_card: id }, PATHS);
}

/** A maybe lead is a lead: a deal (their name is needed), Warm leads. Asmaa writes the reply. */
export async function confirmWorkflowLead(id: string, lead: WorkflowLeadFields): Promise<ActionResult> {
  return staffWrite("workflow_confirm_lead", { requested_card: id, ...leadArgs(lead) }, PATHS);
}

/** What a manager checks on Create lead. */
export type WorkflowNewLead = { name: string; phone: string; email: string; address: string; request: string };

/**
 * Create lead: the one way a Maybe lead becomes a deal. Their other Maybe
 * cards (the same phone or email) join this one, and the deal goes to
 * DripJobs when the company's Zapier hook is saved.
 */
export async function createWorkflowLead(id: string, lead: WorkflowNewLead): Promise<ActionResult> {
  return staffWrite(
    "workflow_create_lead",
    {
      requested_card: id,
      requested_name: clean(lead.name),
      requested_phone: clean(lead.phone),
      requested_email: clean(lead.email),
      requested_address: clean(lead.address),
      requested_request: clean(lead.request),
    },
    [...PATHS, "/pipeline/sales"],
  );
}

/** Asmaa never reads this number again: its open cards close, and it never makes a card. */
export async function turnWorkflowAiOff(
  where: { cardId?: string | null; conversationId?: string | null },
  category: WorkflowAiOffCategory,
  note: string | null,
): Promise<ActionResult> {
  return staffWrite(
    "workflow_ai_off_add",
    {
      requested_card: where.cardId ?? null,
      requested_conversation: where.conversationId ?? null,
      requested_category: category,
      requested_note: note,
    },
    PATHS,
  );
}

/** Asmaa reads this number again. */
export async function removeWorkflowAiOff(phone: string): Promise<ActionResult> {
  return staffWrite("workflow_ai_off_remove", { requested_phone: phone }, PATHS);
}

/** Take or remove a held time (offered to another customer, or to this card when `includeSelf` is true). */
export async function releaseWorkflowHold(
  id: string,
  personId: string,
  startsAt: string,
  includeSelf = false,
): Promise<ActionResult> {
  return staffWrite(
    "workflow_release_hold",
    { requested_card: id, requested_person: personId, requested_starts_at: startsAt, include_self: includeSelf },
    PATHS,
  );
}

/** Undo removing a hold. */
export async function restoreWorkflowHold(
  id: string,
  personId: string,
  startsAt: string,
  includeSelf = false,
): Promise<ActionResult> {
  return staffWrite(
    "workflow_restore_hold",
    { requested_card: id, requested_person: personId, requested_starts_at: startsAt, include_self: includeSelf },
    PATHS,
  );
}

/** Move a time held for them (texted, not booked) to another open time. */
export async function moveWorkflowHold(
  id: string,
  from: Pick<WorkflowTime, "personId" | "startsAt">,
  to: Pick<WorkflowTime, "personId" | "startsAt">,
): Promise<ActionResult> {
  return staffWrite(
    "workflow_move_hold",
    {
      requested_card: id,
      from_person: from.personId,
      from_starts_at: from.startsAt,
      requested_person: to.personId,
      requested_starts_at: to.startsAt,
    },
    PATHS,
  );
}

/**
 * The service area: the place `name` finds on Google (addresses are looked up
 * near it), and either an outline drawn on the map or how far out from it the
 * company goes.
 */
export async function saveWorkflowArea(
  name: string,
  radiusKm: number,
  polygon: [number, number][] | null,
): Promise<ActionResult & { area?: WorkflowArea }> {
  await requireStaff();
  const text = name.trim();
  if (!text) return { ok: false, error: "Type the city or area you work in." };
  if (!Number.isFinite(radiusKm) || radiusKm < 5 || radiusKm > 300) return { ok: false, error: "Pick a radius." };
  const outline = polygon?.length ? polygon.map(([lat, lng]) => [Number(lat.toFixed(5)), Number(lng.toFixed(5))] as [number, number]) : null;
  if (outline && (outline.length < 3 || outline.length > 200)) return { ok: false, error: "The outline needs at least 3 points." };
  const found = await findPlaces(text, null);
  if (!found) return { ok: false, error: "Google couldn't look that up right now." };
  if (!found.length) return { ok: false, error: `Couldn't find "${text}".` };
  const area: WorkflowArea = { name: text, lat: found[0].lat, lng: found[0].lng, radiusKm, polygon: outline };
  const result = await staffWrite("save_workflow_area", { requested_area: area }, PATHS);
  return result.ok ? { ...result, area } : result;
}

/** Where Google puts an address, to try it against the area being drawn. */
export async function lookUpAreaAddress(
  address: string,
  near: { lat: number; lng: number } | null,
): Promise<{ ok: true; place: { formatted: string; lat: number; lng: number } } | { ok: false; error: string }> {
  await requireStaff();
  const text = address.trim();
  if (!text) return { ok: false, error: "Type an address." };
  const found = await findPlaces(text, near ? { name: "", lat: near.lat, lng: near.lng, radiusKm: 50 } : null);
  if (!found) return { ok: false, error: "Google couldn't look that up right now." };
  if (!found.length) return { ok: false, error: `Couldn't find "${text}".` };
  return { ok: true, place: found[0] };
}


export async function saveWorkflowOptions(minutes: number, followUps: number, holdMinutes: number): Promise<ActionResult> {
  return staffWrite(
    "save_workflow_options",
    { requested_minutes: minutes, requested_follow_ups: followUps, requested_hold_minutes: holdMinutes },
    PATHS,
  );
}

/** Let Asmaa send one kind of text on her own, or go back to approval. */
export async function saveWorkflowAuto(step: WorkflowStep, on: boolean): Promise<ActionResult> {
  return staffWrite("save_workflow_auto", { requested_step: step, requested_on: on }, PATHS);
}

/** Health, her track record and this week's results. */
export async function getWorkflowScoreboard(): Promise<WorkflowScoreboard | null> {
  return staffRead<WorkflowScoreboard>("workflow_scoreboard", {}).catch(() => null);
}

/** Daily recap ("what happened today" or a specific YYYY-MM-DD day in company timezone). */
export async function getWorkflowDayMetrics(day?: string | null): Promise<WorkflowDayMetrics | null> {
  const args = day && /^\d{4}-\d{2}-\d{2}$/.test(day) ? { requested_day: day } : {};
  return staffRead<WorkflowDayMetrics>("workflow_day_metrics", args).catch(() => null);
}

/** Flow funnel progress, 5-min call SLA impact, Asmaa draft accuracy, and close reasons. */
export async function getWorkflowFlowMetrics(days = 30): Promise<WorkflowFlowMetrics | null> {
  return staffRead<WorkflowFlowMetrics>("workflow_flow_metrics", { requested_days: days }).catch(() => null);
}

// ─── Flows, prompts, labels, the trail, the panel ──────────────────────────

/** Save a step's (or a shared) prompt as a new version. */
export async function saveWorkflowPrompt(key: WorkflowPromptKey, body: string): Promise<ActionResult & { version?: number }> {
  await requireStaff();
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("save_workflow_prompt", { requested_step: key, requested_body: body });
  if (error) return { ok: false, error: error.message };
  revalidatePath("/workflows");
  return { ok: true, version: data as number };
}

export async function getWorkflowPromptVersions(key: WorkflowPromptKey): Promise<(WorkflowPrompt & { version: number })[]> {
  return staffRead<(WorkflowPrompt & { version: number })[]>("workflow_prompt_versions", { requested_step: key });
}

export async function saveWorkflowLabel(key: string | null, name: string, color: string, when: string): Promise<ActionResult> {
  return staffWrite(
    "save_workflow_label",
    { requested_key: key, requested_name: name, requested_color: color, requested_when: when },
    PATHS,
  );
}

export async function deleteWorkflowLabel(key: string): Promise<ActionResult> {
  return staffWrite("delete_workflow_label", { requested_key: key }, PATHS);
}

/** One line of a card's flow in full: Asmaa's prompt versions, what she was given, her answer. */
export async function getWorkflowTrailDetail(id: string): Promise<WorkflowTrailDetail | null> {
  return staffRead<WorkflowTrailDetail | null>("workflow_trail_detail", { requested_id: id });
}

/** How many times each rule fired in the last 30 days, keyed "rule:check". */
export async function getWorkflowRuleCounts(): Promise<Record<string, number>> {
  return staffRead<Record<string, number>>("workflow_flow_counts", { requested_days: 30 }).catch(() => ({}));
}

/** The last cards through a rule or step, for the Flows map. */
export async function getWorkflowStepRecent(step: string): Promise<WorkflowStepRecent[]> {
  return staffRead<WorkflowStepRecent[]>("workflow_step_recent", { requested_step: step });
}

/** A card's name, column and flow, to replay it on the Flows map. */
export async function getWorkflowCardFlow(id: string): Promise<{ name: string; stage: WorkflowStage; trail: WorkflowCardDetail["trail"] } | null> {
  try {
    const card = await staffRead<WorkflowCardDetail>("workflow_card", { requested_card: id });
    return { name: card.name ?? card.phone ?? "Unknown", stage: card.stage, trail: card.trail };
  } catch {
    return null;
  }
}

/** The communication panel's conversations. */
export async function getWorkflowPanel(): Promise<WorkflowPanelItem[]> {
  return staffRead<WorkflowPanelItem[]>("workflow_panel", { requested_limit: 150 });
}

// ─── Visual Flow (versioned graph per company) ─────────────────────────────

/** Returns the active published Flow graph + version history (or default seed hydrated from live settings). */
export async function getWorkflowFlow(): Promise<WorkflowFlowRecord> {
  try {
    const raw = await staffRead<WorkflowFlowRecord | null>("workflow_flow", {});
    if (raw?.graph) {
      const parsed = WorkflowFlowGraphSchema.safeParse(raw.graph);
      if (parsed.success) {
        return {
          version: raw.version,
          note: raw.note ?? null,
          at: raw.at ?? null,
          by: raw.by ?? null,
          graph: parsed.data,
          versions: raw.versions ?? [],
        };
      }
    }
  } catch {
    // RPC not deployed yet or first-time setup — fall back to default seeded flow.
  }

  // Hydrate default seed from the company's current live auto-send settings.
  let seeded = DEFAULT_WORKFLOW_FLOW;
  try {
    const settings = await staffRead<{ auto?: WorkflowStep[] }>("get_workflow_settings", {});
    const autoSet = new Set(settings?.auto ?? []);
    seeded = {
      schemaVersion: 1,
      stages: {
        maybe: {
          ...DEFAULT_WORKFLOW_FLOW.stages.maybe,
          nodes: DEFAULT_WORKFLOW_FLOW.stages.maybe.nodes.map((n) =>
            n.kind === "text" && n.config.promptKey ? { ...n, config: { ...n.config, autoSend: autoSet.has(n.config.promptKey) } } : n,
          ),
        },
        cold: {
          ...DEFAULT_WORKFLOW_FLOW.stages.cold,
          nodes: DEFAULT_WORKFLOW_FLOW.stages.cold.nodes.map((n) =>
            n.kind === "text" && n.config.promptKey ? { ...n, config: { ...n.config, autoSend: autoSet.has(n.config.promptKey) } } : n,
          ),
        },
        warm: {
          ...DEFAULT_WORKFLOW_FLOW.stages.warm,
          nodes: DEFAULT_WORKFLOW_FLOW.stages.warm.nodes.map((n) =>
            n.kind === "text" && n.config.promptKey ? { ...n, config: { ...n.config, autoSend: autoSet.has(n.config.promptKey) } } : n,
          ),
        },
        booked: {
          ...DEFAULT_WORKFLOW_FLOW.stages.booked,
          nodes: DEFAULT_WORKFLOW_FLOW.stages.booked.nodes.map((n) =>
            n.kind === "text" && n.config.promptKey ? { ...n, config: { ...n.config, autoSend: autoSet.has(n.config.promptKey) } } : n,
          ),
        },
      },
    };
  } catch {
    // Keep defaults if settings aren't initialized yet.
  }

  return {
    version: 0,
    note: "Current workflow",
    at: null,
    by: null,
    graph: seeded,
    versions: [],
  };
}

/** Loads a specific historical flow version for preview or comparison. */
export async function getWorkflowFlowVersion(version: number): Promise<{ version: number; note: string | null; at: string; by: string | null; graph: WorkflowFlowGraph } | null> {
  const raw = await staffRead<{ version: number; note: string | null; at: string; by: string | null; graph: unknown } | null>(
    "workflow_flow_version",
    { requested_version: version },
  );
  if (!raw) return null;
  const parsed = WorkflowFlowGraphSchema.safeParse(raw.graph);
  if (!parsed.success) return null;
  return { ...raw, graph: parsed.data };
}

/** Saves an edited Flow graph as a new version and syncs derived execution settings. */
export async function saveWorkflowFlow(
  graph: WorkflowFlowGraph,
  note?: string,
): Promise<ActionResult & { version?: number }> {
  await requireStaff();
  const parsed = WorkflowFlowGraphSchema.safeParse(graph);
  if (!parsed.success) {
    return { ok: false, error: parsed.error.issues[0]?.message ?? "Flow graph is invalid." };
  }
  const derived = deriveFlowExecutionSettings(parsed.data);
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("save_workflow_flow", {
    requested_graph: parsed.data,
    requested_note: note?.trim() || null,
    requested_auto: derived.autoSteps,
    requested_follow_ups: Math.min(6, Math.max(1, derived.coldTextCount)),
  });
  if (error) return { ok: false, error: error.message };
  revalidatePath("/workflows");
  return { ok: true, version: data as number };
}

/** Restores a previous flow version by publishing a copy as the latest version. */
export async function restoreWorkflowFlow(version: number): Promise<ActionResult & { version?: number }> {
  await requireStaff();
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("restore_workflow_flow", { requested_version: version });
  if (error) return { ok: false, error: error.message };
  revalidatePath("/workflows");
  return { ok: true, version: data as number };
}
