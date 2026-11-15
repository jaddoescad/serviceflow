"use server";

import { revalidatePath } from "next/cache";
import { requireStaff } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import {
  TIGHT_DRIVE_MINUTES,
  hasOutline,
  insideOutline,
  workflowTimeLabel,
  type WorkflowCardDetail,
  type WorkflowLeadFields,
  type WorkflowSkill,
  type WorkflowStage,
  type WorkflowSuggestion,
  type WorkflowAddressCheck,
  type WorkflowArea,
  type WorkflowTime,
} from "@/lib/workflow-types";
import type { DrawnDay } from "@/lib/booking-types";
import { callEdge } from "./edge";
import { staffRead, staffWrite, type ActionResult } from "./rpc";

// Appointment workflows. Nothing here acts on its own: suggestNext asks the AI
// for the next step on a card and saves it; a manager approves it with
// approveText / approveBooking, which go through the lead agent's rules in the
// database (texting hours, STOP, two unanswered texts, a time still free).

const PATHS = ["/workflows"];
// Open times kept for the card to pick from; the AI is shown the closest few.
const MAX_OPTIONS = 24;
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
export async function getWorkflowCard(id: string): Promise<WorkflowCardDetail> {
  const read = () => staffRead<WorkflowCardDetail>("workflow_card", { requested_card: id });
  const card = await read();
  const callIds = card.messages
    .filter((message) => message.callId && message.call?.answered && !message.call.notes && (message.call.seconds ?? 0) >= MIN_CALL_SECONDS)
    .map((message) => message.callId!)
    .slice(-5);
  if (!callIds.length) return card;
  const fetched = await callEdge<{ saved?: number }>("quo", { action: "call-notes", callIds }).catch(() => null);
  return fetched?.saved ? read() : card;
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
  const supabase = await createClient();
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
): Promise<{ options: WorkflowTime[]; noTimes: string | null; days: DrawnDay[] }> {
  const connected = card.people.filter((person) => person.connected);
  if (!card.people.length) return { options: [], days: [], noTimes: "Nobody takes appointments yet." };
  if (!connected.length) return { options: [], days: [], noTimes: "No salesperson has connected their calendar." };
  if (!address) return { options: [], days: [], noTimes: "No address yet." };
  let windows: Window[];
  let days: DrawnDay[];
  try {
    const reply = await callEdge<{ windows?: Window[]; days?: DrawnDay[] }>("booking", {
      address,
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
  // Times texted to someone else who might still take them. A free stretch
  // whose best start is held offers its next-best start instead, so one
  // held time never takes the whole day away.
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
    const key = `${window.userId}:${start}`;
    if (seen.has(key)) continue;
    seen.add(key);
    // Another start in the stretch is next to the same visit.
    const near = closer(window.before, window.after);
    options.push({
      id: `t${options.length + 1}`,
      personId: window.userId,
      person: window.name ?? "",
      startsAt: start,
      label: workflowTimeLabel(start, card.timezone),
      near: nearLabel(near),
      drive: near?.minutes ?? null,
    });
    if (options.length >= MAX_OPTIONS) break;
  }
  // The offered times' days first, so each can be drawn.
  const offered = new Set(options.map((option) => `${option.personId}:${dayOf(option.startsAt, card.timezone)}`));
  const drawn = days
    .filter((day) => allowed.has(day.userId))
    .sort((a, b) => Number(offered.has(`${b.userId}:${b.date}`)) - Number(offered.has(`${a.userId}:${a.date}`)))
    .slice(0, MAX_DAYS);
  return { options, days: drawn, noTimes: options.length ? null : "No open times in the next three weeks." };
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
    const reply = await callEdge<{ windows?: typeof windows }>("booking", {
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
async function loadTimes(card: WorkflowCardDetail, address: string | null, preference: Preference | null) {
  const route = await routeFrom(card, address);
  if (!route.where) return { options: [] as WorkflowTime[], days: [] as DrawnDay[], noTimes: route.noTimes };
  const [times, offered] = await Promise.all([openTimes(card, route.where, preference), offeredStillOpen(card, route.where)]);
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

/** A line of the manager's chat with the AI about a card. */
export type WorkflowChatLine = { from: "you" | "ai"; text: string };

type Raw = {
  answer: string;
  update_suggestion: boolean;
  action: WorkflowSuggestion["action"];
  summary: string;
  reason: string;
  message: string;
  time_ids: string[];
  book_time_id: string | null;
  lead: WorkflowLeadFields;
  want_times: { days: string[]; part_of_day: Preference["partOfDay"] } | null;
  thinks_estimate_booked: boolean;
  follow_up_at: string | null;
};

const nullableString = { type: ["string", "null"] };
const SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["answer", "update_suggestion", "action", "summary", "reason", "message", "time_ids", "book_time_id", "lead", "want_times", "thinks_estimate_booked", "follow_up_at"],
  properties: {
    answer: { type: "string" },
    update_suggestion: { type: "boolean" },
    thinks_estimate_booked: { type: "boolean" },
    follow_up_at: nullableString,
    action: { type: "string", enum: ["text", "book", "wait", "needs_you", "close"] },
    summary: { type: "string" },
    reason: { type: "string" },
    message: { type: "string" },
    time_ids: { type: "array", items: { type: "string" } },
    book_time_id: nullableString,
    lead: {
      type: "object",
      additionalProperties: false,
      required: ["name", "address", "email", "request"],
      properties: { name: nullableString, address: nullableString, email: nullableString, request: nullableString },
    },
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
  },
};

/** The AI's whole prompt, from Settings (plus the skills). Nothing of it lives in code. */
function instructions(card: WorkflowCardDetail) {
  const prompt = card.settings.prompt.trim();
  if (!prompt) throw new Error("The AI has no prompt yet. Write it in Appointment workflows › Settings.");
  const skills = card.settings.skills
    .filter((skill) => skill.prompt.trim())
    .map((skill) => `### ${skill.title.trim() || "Skill"}\n${skill.prompt.trim()}`)
    .join("\n\n");
  return skills ? `${prompt}\n\nSkills:\n${skills}` : prompt;
}

async function ask(card: WorkflowCardDetail, options: WorkflowTime[], noTimes: string | null, chat: WorkflowChatLine[] | null): Promise<Raw> {
  const key = process.env.OPENAI_API_KEY;
  if (!key) throw new Error("The AI isn't set up yet (OPENAI_API_KEY).");
  const context = {
    now: card.now,
    timezone: card.timezone,
    came_in_as: card.kind === "lead" ? `Lead (${card.source ?? "form"})` : card.kind.replace("_", " "),
    trigger: describeTrigger(card),
    follow_ups: {
      texts_without_reply: card.unanswered ?? 0,
      max_texts_without_reply: card.followUpMax ?? 3,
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
    opted_out_of_texts: card.optedOut,
    notes: card.notes,
    // Reminders waiting for their time haven't been sent: they aren't part of the conversation.
    scheduled_to_send: card.messages
      .filter((message) => message.scheduled)
      .map((message) => ({ when: workflowTimeLabel(message.at, card.timezone), type: message.channel, text: message.text })),
    conversation: card.messages.filter((message) => !message.scheduled).map((message) => ({
      from: message.direction === "inbound" ? "them" : "us",
      type: message.channel,
      at: message.at,
      text: message.text,
      // You can't see them, but the manager can on the card.
      ...(message.attachments?.length ? { sent_photos_or_files: message.attachments.length } : {}),
      call_summary: message.call?.summary,
      call_next_steps: message.call?.nextSteps,
      call_transcript: message.call?.transcript?.slice(0, 6000),
    })),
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
      still_open_as: options.find((option) => option.offeredAt && option.personId === time.personId && new Date(option.startsAt).getTime() === new Date(time.startsAt).getTime())?.id ?? null,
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
    // Only while the manager is chatting, so a fresh run after a new message
    // isn't swayed by a draft nobody approved.
    current_suggestion: chat && card.suggestion
      ? {
          status: "Draft only: not approved, nothing was sent or booked.",
          action: card.suggestion.action,
          summary: card.suggestion.summary,
          reason: card.suggestion.reason,
          // Times written out: {{t1}} ids are new on every call.
          message: card.suggestion.message.replace(/\{\{(t\d+)\}\}/g, (whole, timeId: string) => card.suggestion!.times.find((time) => time.id === timeId)?.label ?? whole),
          times: card.suggestion.times.map(({ label, person }) => ({ when: label, with: person })),
          book: card.suggestion.book?.label ?? null,
        }
      : null,
    manager_chat: chat?.map((line) => ({ from: line.from === "you" ? "manager" : "you", text: line.text })) ?? null,
  };
  const response = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: process.env.OPENAI_MODEL ?? "gpt-6.1-sol",
      reasoning_effort: process.env.OPENAI_REASONING_EFFORT ?? "low",
      messages: [
        { role: "system", content: instructions(card) },
        { role: "user", content: JSON.stringify(context) },
      ],
      response_format: { type: "json_schema", json_schema: { name: "next_step", strict: true, schema: SCHEMA } },
    }),
    cache: "no-store",
  });
  const json = (await response.json().catch(() => null)) as
    | { choices?: { message?: { content?: string } }[]; error?: { message?: string } }
    | null;
  if (!response.ok) throw new Error(json?.error?.message ?? `The AI failed (${response.status}).`);
  const content = json?.choices?.[0]?.message?.content;
  if (!content) throw new Error("The AI gave no answer.");
  return JSON.parse(content) as Raw;
}

/**
 * What just happened on the card, so the AI follows the right playbook in
 * Settings: a new lead form, a missed call, a voicemail, a call we answered,
 * a text or an email. Plain facts; the playbooks decide what to do with them.
 */
function describeTrigger(card: WorkflowCardDetail) {
  const created = new Date(card.createdAt).getTime();
  const inbound = card.messages.filter((message) => message.direction === "inbound");
  const last = inbound.at(-1);
  const isLeadForm = card.kind === "lead" && !inbound.some((message) => new Date(message.at).getTime() >= created);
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
  // A follow-up whose time has come (a reply would have cleared it).
  const followUpDue = Boolean(card.followUpAt && new Date(card.followUpAt).getTime() <= Date.now());
  const type = followUpDue
    ? "follow_up"
    : isLeadForm || !last
      ? card.kind === "lead"
        ? "lead_form"
        : card.kind
      : typeOf(last);
  const at = isLeadForm || !last ? card.createdAt : last.at;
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
    missed_calls_in_a_row: missedInARow,
    // Nothing from them or us before this, and no other deals, proposals or jobs.
    first_contact:
      !before.length &&
      !(history?.deals.some((deal) => !deal.thisCard) || history?.proposals.length || history?.jobs.length || history?.pastVisits.length),
    we_texted_since: card.messages.some((message) => message.direction === "outbound" && new Date(message.at).getTime() > new Date(at).getTime()),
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

const clean = (value: string | null | undefined) => (value && value.trim() ? value.trim() : null);

/**
 * The AI's next step for a card, not yet saved. With `chat`, it is answering
 * the manager, and only changes the suggestion when they asked it to.
 */
async function decide(id: string, chat: WorkflowChatLine[] | null) {
    const card = await getWorkflowCard(id);
    let times = await loadTimes(card, card.address, null);
    let raw = await ask(card, times.options, times.noTimes, chat);
    // Once more with the address they gave, or the days they asked for.
    // An address they gave in the conversation: used when we had none, or when
    // ours wasn't confirmed in the area (a form's address is often where they
    // live, not the place to paint).
    const given = clean(raw.lead.address);
    const settled = card.addressCheck?.status === "ok" && card.addressCheck.input === card.address?.trim();
    const found = given && (!card.address || (!settled && given !== card.address.trim())) ? given : null;
    const wanted = raw.want_times && (raw.want_times.days.length || raw.want_times.part_of_day !== "any");
    if ((found && (raw.action === "text" || raw.action === "book")) || wanted) {
      times = await loadTimes(
        card,
        found ?? card.address,
        wanted ? { days: raw.want_times!.days, partOfDay: raw.want_times!.part_of_day } : null,
      );
      if (times.options.length) raw = await ask(card, times.options, times.noTimes, chat);
    }

    const byId = new Map(times.options.map((time) => [time.id, time]));
    const lead = { name: clean(raw.lead.name), address: clean(raw.lead.address), email: clean(raw.lead.email), request: clean(raw.lead.request) };
    // Every {{t1}} in the text is a real open time; a made-up one becomes plain words.
    const offered = new Set<string>();
    const message =
      raw.action === "text"
        ? raw.message
            .trim()
            // We never use em or en dashes in texts: a comma reads the same.
            .replace(/\s*[\u2014\u2013]\s*/g, ", ")
            .slice(0, 1000)
            .replace(/\{\{\s*(t\d+)\s*\}\}/g, (_, timeId: string) => {
              if (!byId.has(timeId)) return "a time that works for you";
              offered.add(timeId);
              return `{{${timeId}}}`;
            })
        : "";
    let suggestion: WorkflowSuggestion = {
      action: raw.action,
      summary: raw.summary.trim().slice(0, 160),
      reason: raw.reason.trim().slice(0, 300),
      message,
      times: [...offered].flatMap((timeId) => byId.get(timeId) ?? []),
      book: raw.book_time_id ? byId.get(raw.book_time_id) ?? null : null,
      lead,
      options: times.options,
      noTimes: times.noTimes,
      days: times.days,
      followUpAt: raw.action === "text" || raw.action === "wait" ? zonedTime(raw.follow_up_at, card.timezone) : null,
    };
    if (suggestion.action === "book" && !suggestion.book) {
      suggestion = { ...suggestion, action: "needs_you", reason: "They picked a time, but it isn't open any more." };
    }
    if (suggestion.action === "text" && !suggestion.message) {
      suggestion = { ...suggestion, action: "needs_you", reason: "The AI didn't write a text." };
    }
    // Only a real upcoming appointment means an estimate is booked, whatever the AI read.
    const hasUpcoming = card.appointments.some((visit) => new Date(visit.startsAt).getTime() > Date.now());
    if (!chat && raw.thinks_estimate_booked && !hasUpcoming) {
      suggestion = {
        ...suggestion,
        action: "needs_you",
        summary: "AI thinks an estimate is booked; none is",
        reason: "The AI thinks they already have an estimate booked, but there's no upcoming appointment. Check before replying.",
      };
    }
    // The hard rules. A manager telling it what to do in the chat overrides them.
    const block = chat ? null : bookingBlock(card);
    if (block && (suggestion.action === "book" || (suggestion.action === "text" && suggestion.times.length))) {
      suggestion = { ...suggestion, action: "needs_you", summary: "Wanted to book an estimate; check first", reason: block };
    }
    return { answer: raw.answer.trim().slice(0, 2000), update: chat ? raw.update_suggestion : true, suggestion };
}

async function saveSuggestion(id: string, suggestion: WorkflowSuggestion): Promise<string | null> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("save_workflow_suggestion", { requested_card: id, requested_suggestion: suggestion });
  revalidatePath("/workflows");
  return error?.message ?? null;
}

/** Ask the AI for the next step on a card and save it. */
export async function suggestNext(id: string): Promise<ActionResult & { suggestion?: WorkflowSuggestion }> {
  await requireStaff();
  try {
    const { suggestion } = await decide(id, null);
    const error = await saveSuggestion(id, suggestion);
    return error ? { ok: false, error } : { ok: true, suggestion };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "The AI couldn't suggest anything." };
  }
}

/**
 * The manager's chat with the AI about a card. It answers questions from what
 * is on the card, and an instruction replaces the saved suggestion (returned,
 * to approve as usual). Nothing here reaches the customer.
 */
export async function chatWorkflowAI(
  id: string,
  lines: WorkflowChatLine[],
): Promise<ActionResult & { answer?: string; suggestion?: WorkflowSuggestion }> {
  await requireStaff();
  const chat = lines
    .filter((line) => (line.from === "you" || line.from === "ai") && typeof line.text === "string" && line.text.trim())
    .slice(-12)
    .map((line) => ({ from: line.from, text: line.text.trim().slice(0, 1000) }));
  if (!chat.length || chat[chat.length - 1].from !== "you") return { ok: false, error: "Ask the AI something." };
  try {
    const { answer, update, suggestion } = await decide(id, chat);
    if (!update) return { ok: true, answer };
    const error = await saveSuggestion(id, suggestion);
    return error ? { ok: false, error } : { ok: true, answer, suggestion };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "The AI couldn't answer." };
  }
}

/**
 * One day's openings for a card, for picking a time by hand: each connected
 * salesperson's visits, drives and open blocks on `date` (YYYY-MM-DD, up to
 * four weeks out). Empty when nobody has room that day.
 */
export async function getWorkflowDay(id: string, date: string, address: string | null): Promise<ActionResult & { days?: DrawnDay[] }> {
  await requireStaff();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return { ok: false, error: "Pick a day." };
  try {
    const card = await staffRead<WorkflowCardDetail>("workflow_card", { requested_card: id });
    const route = await routeFrom(card, card.address ?? clean(address));
    if (!route.where) return { ok: false, error: route.noTimes ?? "Add their address first: the drive depends on it." };
    const where = route.where;
    const allowed = new Set(card.people.filter((person) => person.connected).map((person) => person.id));
    const reply = await callEdge<{ days?: DrawnDay[] }>("booking", {
      address: where,
      minutes: card.settings.minutes,
      days: [date],
      window: "any",
      holds: holdsFor(card),
    });
    return { ok: true, days: mergeHeld(reply.days ?? []).filter((day) => day.date === date && allowed.has(day.userId)) };
  } catch (reason) {
    return { ok: false, error: reason instanceof Error ? reason.message : "That day couldn't load." };
  }
}

const leadArgs = (lead: WorkflowLeadFields) => ({
  requested_name: clean(lead.name),
  requested_address: clean(lead.address),
  requested_email: clean(lead.email),
  requested_request: clean(lead.request),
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
  offered: Pick<WorkflowTime, "personId" | "person" | "startsAt">[] = [],
): Promise<ActionResult> {
  const sent = await staffWrite("workflow_send_text", { requested_card: id, requested_body: message, ...leadArgs(lead) }, PATHS);
  if (!sent.ok) return sent;
  const times = offered.slice(0, 6).map(({ personId, person, startsAt }) => ({ personId, person, startsAt }));
  // The text went out either way; a miss here only loses the shortcut.
  if (times.length) await staffWrite("workflow_save_offered", { requested_card: id, requested_offered: times }, PATHS).catch(() => null);
  return sent;
}

/** Book the approved time. */
export async function approveBooking(
  id: string,
  time: Pick<WorkflowTime, "personId" | "startsAt">,
  lead: WorkflowLeadFields,
): Promise<ActionResult> {
  return staffWrite(
    "workflow_book",
    { requested_card: id, requested_person: time.personId, requested_starts_at: time.startsAt, ...leadArgs(lead) },
    [...PATHS, "/appointments", "/pipeline/sales"],
  );
}

export async function moveWorkflowCard(id: string, stage: WorkflowStage, reason?: string): Promise<ActionResult> {
  return staffWrite("workflow_move", { requested_card: id, requested_stage: stage, requested_reason: reason ?? null }, PATHS);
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



export async function saveWorkflowSettings(
  prompt: string,
  skills: WorkflowSkill[],
  minutes: number,
  followUps: number,
): Promise<ActionResult> {
  return staffWrite(
    "save_workflow_settings",
    { requested_prompt: prompt, requested_skills: skills, requested_minutes: minutes, requested_follow_ups: followUps },
    PATHS,
  );
}
