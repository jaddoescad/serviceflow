import type { TagTone } from "@/components/ui";
import type { DrawnDay } from "@/lib/booking-types";

// Appointment workflows: the board of things that could become a booked
// estimate, and the AI's suggestion for each (see the migration
// appointment_workflows and lib/actions/workflows.ts).

export type WorkflowStage = "communication" | "new" | "waiting" | "needs_you" | "booked" | "closed";
export type WorkflowKind = "lead" | "missed_call" | "voicemail" | "call" | "text" | "email";
export type SuggestionAction = "text" | "book" | "wait" | "needs_you" | "close";

export const WORKFLOW_STAGES: { id: WorkflowStage; name: string; tone: TagTone }[] = [
  // Everything that comes in; the AI moves what can be booked to New.
  { id: "communication", name: "Communication", tone: "purple" },
  { id: "new", name: "New", tone: "blue" },
  { id: "waiting", name: "Waiting on them", tone: "gray" },
  { id: "needs_you", name: "Needs you", tone: "yellow" },
  { id: "booked", name: "Booked", tone: "green" },
  { id: "closed", name: "Closed", tone: "gray" },
];

export const WORKFLOW_KINDS: Record<WorkflowKind, string> = {
  lead: "Lead",
  missed_call: "Missed call",
  voicemail: "Voicemail",
  call: "Call",
  text: "Text",
  email: "Email",
};

/** An open time someone with a connected calendar could do. */
export type WorkflowTime = {
  id: string;
  personId: string;
  person: string;
  startsAt: string;
  label: string;
  near: string | null;
  /** Minutes from the closest visit next to it that day; null with nothing next to it. */
  drive?: number | null;
  /** When we texted them this exact time, if we did. */
  offeredAt?: string | null;
};

/** Where the company works: a centre (addresses are looked up near it) and either an outline drawn on the map or a radius around it. */
export type WorkflowArea = {
  name: string;
  lat: number;
  lng: number;
  radiusKm: number;
  /** [lat, lng] points of an outline drawn on the map; when there is one, the radius isn't used. */
  polygon?: [number, number][] | null;
};

/** The point is inside the outline (ray casting; fine at a city's scale). */
export function insideOutline(point: { lat: number; lng: number }, outline: [number, number][]): boolean {
  let inside = false;
  for (let i = 0, j = outline.length - 1; i < outline.length; j = i++) {
    const [latI, lngI] = outline[i];
    const [latJ, lngJ] = outline[j];
    if (latI > point.lat !== latJ > point.lat && point.lng < ((lngJ - lngI) * (point.lat - latI)) / (latJ - latI) + lngI) inside = !inside;
  }
  return inside;
}

/** The area has a drawn outline to check against. */
export const hasOutline = (area: WorkflowArea | null | undefined): area is WorkflowArea & { polygon: [number, number][] } =>
  Array.isArray(area?.polygon) && area.polygon.length >= 3;

/** An address looked up near the service area: inside it, outside it, or not found nearby. */
export type WorkflowAddressCheck = {
  input: string;
  formatted: string | null;
  lat: number | null;
  lng: number | null;
  km: number | null;
  status: "ok" | "outside" | "unclear";
  checkedAt?: string;
};

/** A time an approved text offered them. */
export type WorkflowOfferedTime = { personId: string; person: string | null; startsAt: string; sentAt: string };

/** Everything this person has done with us, across all their deals. */
export type WorkflowHistory = {
  deals: { id: string; status: string; createdAt: string; address: string | null; thisCard: boolean }[];
  proposals: {
    dealId: string;
    name: string | null;
    status: string;
    amountCents: number | null;
    sentAt: string | null;
    acceptedAt: string | null;
    declinedAt: string | null;
  }[];
  jobs: {
    id: string;
    name: string | null;
    status: string;
    amountCents: number | null;
    scheduledOn: string | null;
    completedOn: string | null;
    address: string | null;
  }[];
  pastVisits: { startsAt: string; status: string }[];
};

export type WorkflowLeadFields = {
  name: string | null;
  address: string | null;
  email: string | null;
  request: string | null;
};

export type WorkflowSuggestion = {
  action: SuggestionAction;
  summary: string;
  reason: string;
  /** The text to send; each offered time is a {{t1}}-style placeholder for one of `times`. */
  message: string;
  /** The times the message offers. */
  times: WorkflowTime[];
  /** The time to book, for "book". */
  book: WorkflowTime | null;
  lead: WorkflowLeadFields;
  /** Every open time it looked at, to book another instead. */
  options: WorkflowTime[];
  /** Why there were no times to offer. */
  noTimes: string | null;
  /** The days those times are in, drawn like the appointment dialog: visits, drives, open blocks. */
  days: DrawnDay[];
  /** If they don't answer, when to follow up (the AI's pick; the database falls back to the next weekday at 10 AM). */
  followUpAt?: string | null;
};

export type WorkflowCardSummary = {
  id: string;
  stage: WorkflowStage;
  kind: WorkflowKind;
  leadId: string | null;
  name: string;
  phone: string | null;
  address: string | null;
  source: string | null;
  reason: string | null;
  activityAt: string;
  suggestion: { action: SuggestionAction; summary: string } | null;
  latest: string | null;
  appointment: { startsAt: string; with: string | null } | null;
  /** When a card waiting on them comes back for a follow-up. */
  followUpAt?: string | null;
};

export type WorkflowPerson = {
  id: string;
  name: string;
  calendar: string | null;
  connected: boolean;
  calendarError: boolean | null;
};

export type WorkflowSkill = { title: string; prompt: string };

export type WorkflowSettings = {
  prompt: string;
  skills: WorkflowSkill[];
  minutes: number;
  /** Texts in a row without a reply before a card closes. */
  followUpMax: number;
  area: WorkflowArea | null;
  people: WorkflowPerson[];
};

export type WorkflowMessage = {
  direction: "inbound" | "outbound";
  channel: string;
  text: string | null;
  subject: string | null;
  /** Who sent it, for ours. */
  by: string | null;
  /** Written by the AI and approved by `by`. */
  ai: boolean;
  at: string;
  /** Ours, waiting for its time (an appointment reminder): not sent yet; `at` is when it goes out. */
  scheduled?: boolean;
  /** Files sent with it: a customer's photos, as links ready to open. */
  attachments?: { url: string; name: string | null; contentType: string | null }[];
  /** Quo's id for a call. */
  callId: string | null;
  /** A call: whether it was answered, and what Quo wrote about it once fetched (`notes` says it was looked for). */
  call: {
    answered: boolean;
    seconds?: number;
    notes?: "completed" | "absent" | "failed";
    summary?: string[];
    nextSteps?: string[];
    transcript?: string;
  } | null;
};

/** What the AI suggested and what a manager did on the card. */
export type WorkflowEvent = {
  kind: "suggested" | "needs_you" | "sent" | "booked" | "taken" | "closed" | "reopened" | "follow_up";
  summary: string | null;
  by: string | null;
  at: string;
};

export type WorkflowCardDetail = {
  id: string;
  stage: WorkflowStage;
  kind: WorkflowKind;
  reason: string | null;
  leadId: string | null;
  conversationId: string | null;
  name: string | null;
  phone: string | null;
  email: string | null;
  address: string | null;
  source: string | null;
  leadStatus: string | null;
  optedOut: boolean;
  timezone: string;
  now: string;
  notes: string[];
  messages: WorkflowMessage[];
  events: WorkflowEvent[];
  createdAt: string;
  /** Scheduled visits on any of their deals. */
  appointments: { startsAt: string; with: string | null }[];
  history: WorkflowHistory;
  /** When it follows up if they don't answer; past means a follow-up is due now. */
  followUpAt: string | null;
  /** Our texts since they last wrote or called. */
  unanswered: number;
  followUpMax: number;
  offered: WorkflowOfferedTime[];
  settings: { prompt: string; skills: WorkflowSkill[]; minutes: number; area: WorkflowArea | null };
  /** The address checked against the service area (kept so it's looked up once). */
  addressCheck: WorkflowAddressCheck | null;
  /** Times texted to other customers in the last 24 hours who might still take them: not offered here. */
  held: { personId: string; startsAt: string; for: string; address: string | null }[];
  people: WorkflowPerson[];
  suggestion: WorkflowSuggestion | null;
  suggestedAt: string | null;
};

/** "Tuesday, Nov 17 at 10:30 AM" in the company's time zone: how a time reads in a text and on the card. */
/** A drive this short or shorter from another visit keeps the day tight; the booking function ranks these first. */
export const TIGHT_DRIVE_MINUTES = 15;
/** Longer than this from another visit is across town (red, as on the day drawing). */
export const FAR_DRIVE_MINUTES = 30;

export function workflowTimeLabel(iso: string, timeZone: string): string {
  const at = new Date(iso);
  const day = at.toLocaleDateString("en-US", { timeZone, weekday: "long", month: "short", day: "numeric" });
  const time = at.toLocaleTimeString("en-US", { timeZone, hour: "numeric", minute: "2-digit" });
  return `${day} at ${time}`;
}
