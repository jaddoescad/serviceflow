import type { TagTone } from "@/components/ui";
import type { DrawnDay } from "@/lib/booking-types";

// Appointment workflows: the board of things that could become a booked
// estimate (see the migration workflow_blueprint and lib/actions/workflows.ts).
// The Flows tab draws the rules and steps (lib/workflow-flows.ts).

/** The columns, left to right. Cards only move right; reopening is the one way back. The last three follow the deal in Sales. */
export type WorkflowStage = "maybe" | "cold" | "warm" | "booked" | "proposal_sent" | "job_won" | "closed";
export type WorkflowKind = "lead" | "missed_call" | "voicemail" | "call" | "text" | "email";
/** Asmaa's recommendation: at most one per card. "none" means nothing to send now. */
export type SuggestionAction = "text" | "book" | "close" | "none";

export const WORKFLOW_STAGES: { id: WorkflowStage; name: string; tone: TagTone; hint: string }[] = [
  { id: "maybe", name: "Maybe lead", tone: "purple", hint: "Might be a lead; not confirmed yet" },
  { id: "cold", name: "Cold Leads", tone: "blue", hint: "A lead who hasn't replied yet" },
  { id: "warm", name: "Warm Leads", tone: "orange", hint: "Has replied at least once; booking happens here" },
  { id: "booked", name: "Estimate Scheduled", tone: "yellow", hint: "An estimate is booked; Sales Pipeline takes over from here" },
  { id: "proposal_sent", name: "Proposal sent", tone: "blue", hint: "Their deal has a proposal out" },
  { id: "job_won", name: "Job won", tone: "green", hint: "A proposal was accepted, or the job is on" },
  { id: "closed", name: "Archived", tone: "gray", hint: "Archived in its home column" },
];

/** The 4 columns drawn on the Appointment Workflows board (Sales Pipeline owns Proposal sent & Job won; archived cards stay under each column's Archived drawer). */
export const WORKFLOW_BOARD_STAGES = WORKFLOW_STAGES.filter(
  (stage): stage is { id: "maybe" | "cold" | "warm" | "booked"; name: string; tone: TagTone; hint: string } =>
    stage.id === "maybe" || stage.id === "cold" || stage.id === "warm" || stage.id === "booked",
);

export const WORKFLOW_KINDS: Record<WorkflowKind, string> = {
  lead: "Lead",
  missed_call: "Missed call",
  voicemail: "Voicemail",
  call: "Call",
  text: "Text",
  email: "Email",
};

export const stageOf = (id: WorkflowStage) => WORKFLOW_STAGES.find((stage) => stage.id === id) ?? WORKFLOW_STAGES[0];

/** The steps where Asmaa reads a card, each with its own prompt. */
export type WorkflowStep = "sort" | "first_text" | "maybe_reply" | "lead_replies" | "follow_up" | "after_call";
/** Deterministic Flow engine signals queued in `read_step`. */
export type WorkflowFlowSignal = "flow_wait" | "flow_call_no_answer" | "flow_text_sent";
export type WorkflowReadStep = WorkflowStep | WorkflowFlowSignal;
/** Prompts every step can pull in. */
export type WorkflowSharedPrompt = "asmaa" | "voice" | "company_facts" | "times" | "labels";
export type WorkflowPromptKey = WorkflowStep | WorkflowSharedPrompt;

export const WORKFLOW_PROMPT_NAMES: Record<WorkflowPromptKey, string> = {
  sort: "Sort a new message",
  first_text: "First text to a form lead",
  maybe_reply: "Reply to a maybe lead",
  lead_replies: "A lead replies",
  follow_up: "Follow-up",
  after_call: "After a call",
  asmaa: "Asmaa",
  voice: "Voice",
  company_facts: "Company facts",
  times: "Times",
  labels: "Labels",
};

/** A prompt's current version. */
export type WorkflowPrompt = { version: number; body: string; at: string; by: string | null };

/** A label on a card. */
export type WorkflowCardLabel = { key: string; reason?: string; by?: "rule" | "asmaa" | "manager"; at?: string };

/** A label the company uses: built in, or its own (Asmaa sets those, going by `when`). */
export type WorkflowLabelDef = {
  key: string;
  name: string;
  color: TagTone;
  when: string;
  setBy: "rule" | "asmaa";
  builtin: boolean;
};

export type WorkflowCloseReason = "no_reply" | "not_interested" | "outside_area" | "not_a_lead" | "spam" | "dealt_with";

export const CLOSE_REASONS: { id: WorkflowCloseReason; name: string }[] = [
  { id: "not_interested", name: "Not interested" },
  { id: "no_reply", name: "No reply" },
  { id: "outside_area", name: "Outside area" },
  { id: "not_a_lead", name: "Not a lead" },
  { id: "spam", name: "Spam" },
  { id: "dealt_with", name: "Dealt with" },
];

export type WorkflowAiOffCategory = "crew" | "subcontractor" | "supplier" | "job_applicant" | "spam" | "other";

export const AI_OFF_CATEGORIES: { id: WorkflowAiOffCategory; name: string }[] = [
  { id: "crew", name: "Crew" },
  { id: "subcontractor", name: "Subcontractor" },
  { id: "supplier", name: "Supplier" },
  { id: "job_applicant", name: "Job applicant" },
  { id: "spam", name: "Spam" },
  { id: "other", name: "Other" },
];

/** A number Asmaa never reads: no cards, panel only. */
export type WorkflowAiOff = { phone: string; name: string | null; category: WorkflowAiOffCategory; note: string | null; at: string };

/** One line of a card's flow: what came in, the rule or step and the check that matched, the move, the labels, who. */
export type WorkflowTrailLine = {
  id: string;
  at: string;
  step: string;
  check: string | null;
  signal: string | null;
  from: WorkflowStage | null;
  to: WorkflowStage | null;
  added: string[];
  removed: string[];
  actor: "rule" | "asmaa" | "manager";
  by: string | null;
  summary: string | null;
  hasDetail: boolean;
};

/** What Asmaa was given and answered at one step (kept 90 days). */
export type WorkflowReadDetail = {
  step: WorkflowStep;
  model?: string;
  prompts: { key: WorkflowPromptKey; version: number }[];
  input: unknown;
  answer: unknown;
  manager?: { from: "you" | "ai"; text: string }[] | null;
  decision?: {
    model?: string;
    latencyMs?: number;
    inputTokens?: number | null;
    lowConfidenceReason?: string | null;
    answers?: Record<
      string,
      {
        type?: string;
        value?: string | boolean;
        probability?: number;
        confidence?: number;
        score?: number;
      }
    >;
  };
  writer?: { model?: string; latencyMs?: number | null };
};

export type WorkflowTrailDetail = WorkflowTrailLine & { cardId: string | null; detail: WorkflowReadDetail | Record<string, unknown> | null };

/** A card that went through a rule or step lately, for the Flows map. */
export type WorkflowStepRecent = {
  id: string;
  at: string;
  check: string | null;
  summary: string | null;
  actor: "rule" | "asmaa" | "manager";
  from: WorkflowStage | null;
  to: WorkflowStage | null;
  cardId: string | null;
  hasDetail: boolean;
  name: string | null;
};

/** A conversation in the communication panel. */
export type WorkflowPanelItem = {
  id: string;
  name: string;
  handle: string | null;
  contactId: string | null;
  unread: boolean;
  at: string;
  preview: string | null;
  channel: string | null;
  direction: "inbound" | "outbound" | null;
  /** Why Asmaa doesn't read this number (a team member, or the AI off list). */
  aiOff: string | null;
  card: { id: string; stage: WorkflowStage; upcoming: boolean } | null;
  /** Where they are with us, when there's no open card. */
  state: "active_job" | "proposal_out" | "past_customer" | null;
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
  /** Custom duration in minutes when manually resized/edited on the flexible calendar. */
  minutes?: number | null;
  /** True when a manager explicitly asked to book outside normal open_times / calendar availability. */
  override?: boolean;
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
export type WorkflowOfferedTime = {
  personId: string;
  person: string | null;
  startsAt: string;
  sentAt: string;
  /** A manager took this time for someone else ("Use this time"). */
  releasedAt?: string;
  /** The text only named the day ("Would you have some availability on Wednesday?"), not the time. */
  dayOnly?: boolean;
};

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
  /** A phone number they gave in a message (an email, say). */
  phone?: string | null;
  request: string | null;
};

/** How a reply goes: a text, or an email. */
export type WorkflowReplyChannel = "sms" | "email";

/** What a booking needs that the card doesn't have yet: their name, a phone number or email, and the address. */
export function workflowMissing(
  card: { name: string | null; phone: string | null; email: string | null; address: string | null },
  lead?: Partial<WorkflowLeadFields> | null,
): string[] {
  const has = (value: string | null | undefined) => Boolean(value && value.trim());
  const name = has(card.name) && !/^[+0-9 ()-]+$/.test(card.name!) && !card.name!.includes("@") ? card.name : lead?.name;
  return [
    has(name) ? null : "name",
    has(card.phone) || has(lead?.phone) || has(card.email) || has(lead?.email) ? null : "phone number or email",
    has(card.address) || has(lead?.address) ? null : "address",
  ].filter((item): item is string => Boolean(item));
}

/** Email back to an email, a text back to a text; whichever they can get otherwise. */
export function workflowReplyChannel(card: {
  phone: string | null;
  email: string | null;
  messages: { direction: string; channel: string; scheduled?: boolean; failed?: boolean }[];
}): WorkflowReplyChannel {
  const last = [...card.messages].reverse().find((message) => !message.scheduled && message.direction === "inbound" && (message.channel === "sms" || message.channel === "email"));
  if (last?.channel === "email" && card.email) return "email";
  // Our last text to them didn't go through (Quo can't text that number): email instead.
  const lastText = [...card.messages].reverse().find((message) => message.direction === "outbound" && message.channel === "sms" && !message.scheduled);
  if (lastText?.failed && card.email) return "email";
  if (card.phone) return "sms";
  return card.email ? "email" : "sms";
}

/** An alternate draft reply Asmaa offers so the manager can flip through options with Back / Next. */
export type WorkflowDraftOption = {
  /** Short 1-3 word angle label (e.g. "Shorter", "Offer 2 times", "Warm check-in"). */
  label: string;
  /** Draft text using the same {{t1}}-style time placeholders as `message`. */
  message: string;
};

export type WorkflowSuggestion = {
  action: SuggestionAction;
  summary: string;
  reason: string;
  /** The text to send; each offered time is a {{t1}}-style placeholder for one of `times`. */
  message: string;
  /** Optional alternate draft replies the manager can cycle through before sending. */
  alternatives?: WorkflowDraftOption[];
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
  /** Only populated when the customer explicitly named a date/time on a Flow path that allows it. */
  followUpAt?: string | null;
  /** With "close": why. */
  closeReason?: WorkflowCloseReason | null;
  /** The step that wrote it. */
  step?: WorkflowStep;
  /** The exact Flow node this suggestion belongs to. */
  flowNodeId?: string | null;
  /** The Flow router path chosen by Asmaa, if any. */
  flowPathId?: string | null;
  /** The days and part of day they asked for, so the times can be found again when the card is opened. */
  want?: { days: string[]; partOfDay: "any" | "morning" | "afternoon" } | null;
};

export type WorkflowCardSummary = {
  id: string;
  stage: WorkflowStage;
  /** Column this card was archived from (so archived cards stay in their home column). */
  closedFrom?: WorkflowStage | null;
  kind: WorkflowKind;
  leadId: string | null;
  name: string;
  phone: string | null;
  address: string | null;
  source: string | null;
  conversationId: string | null;
  labels: WorkflowCardLabel[];
  activityAt: string;
  closedAt: string | null;
  /** The step Asmaa reads next, or a queued Flow transition signal. */
  readStep: WorkflowReadStep | null;
  /** Current node id in the active Flow graph. */
  flowNodeId?: string | null;
  suggestion: { action: SuggestionAction; summary: string } | null;
  latest: string | null;
  appointment: { startsAt: string; with: string | null } | null;
  /** When it comes back for a follow-up if they don't answer. */
  followUpAt: string | null;
  /** Their message or missed call we haven't answered yet: when it came in. */
  unansweredSince?: string | null;
  /** Snoozed: off the list until they message, or until `snoozedUntil` (a reminder). */
  snoozed?: boolean;
  snoozedUntil?: string | null;
  /** Asmaa's last read of this card failed: what went wrong. */
  readFailed?: string | null;
};

export type WorkflowPerson = {
  id: string;
  name: string;
  calendar: string | null;
  connected: boolean;
  calendarError: boolean | null;
};

export type WorkflowSettings = {
  minutes: number;
  /** Texts in a row without a reply before a card closes. */
  followUpMax: number;
  /** How long a time texted to someone is held for them; 0 doesn't hold. */
  holdMinutes: number;
  area: WorkflowArea | null;
  people: WorkflowPerson[];
  /** The kinds of text Asmaa sends on her own; everything else needs a click. */
  auto?: WorkflowStep[];
};

/** The steps whose texts can be set to go out on their own. */
export const AUTO_STEPS: WorkflowStep[] = ["first_text", "follow_up"];

export type WorkflowStepRecord = { written: number; sent: number; asWritten: number; timeChanged: number; auto: number };
export type WorkflowWeek = {
  newLeads: number;
  sorted: number;
  reversed: number;
  textsSent: number;
  booked: number;
  firstTextMinutes: number | null;
};
/** Health, the track record per step (30 days) and results (this week, last week). */
export type WorkflowScoreboard = {
  health: { overdue: number; callsWaiting: number; failed: number; lastReadAt: string | null };
  waiting: { yours: number; oldest: string | null };
  record: Partial<Record<WorkflowStep, WorkflowStepRecord>>;
  results: { thisWeek: WorkflowWeek; lastWeek: WorkflowWeek };
};

/** Flow performance metrics: how far customers get, SLA impact, step draft accuracy, and close reasons. */
export type WorkflowFlowMetrics = {
  days: number;
  totals: { cards: number; realLeads?: number; booked: number; open: number; closed: number };
  cold: {
    entered: number;
    calledCount?: number;
    calledWithin5m: number;
    missedCallSla: number;
    gotFirstText: number;
    replied: number;
    neededFollowUp: number;
    repliedAfterFollowUp: number;
    booked: number;
    closedNoReply: number;
    called5mReplied: number;
    called5mBooked: number;
    missed5mReplied: number;
    missed5mBooked: number;
    medianFirstCallMin: number | null;
    medianFirstTextMin: number | null;
  };
  maybe: {
    entered: number;
    sortedLead: number;
    sortedUnclear: number;
    createdLead: number;
    booked: number;
    closedNotLead: number;
  };
  warm: {
    entered: number;
    hasAddress: number;
    offeredTime: number;
    booked: number;
    stillOpen: number;
    closed: number;
  };
  steps: {
    step: WorkflowStep;
    written: number;
    sent: number;
    asWritten: number;
    edited: number;
    auto: number;
  }[];
  closes: { key: string; count: number }[];
};

/** Daily appointment workflow recap ("what happened today" / "yesterday"). */
export type WorkflowDayMetrics = {
  /** YYYY-MM-DD in the company's timezone. */
  day: string;
  /** Company's IANA timezone, e.g. "America/Toronto". */
  timezone: string;
  /** True when `day` is today in the company's timezone. */
  isToday: boolean;
  intake: {
    total: number;
    formLeads: number;
    maybe: number;
    missedCalls: number;
    voicemails: number;
    texts: number;
    calls: number;
    emails: number;
  };
  outcomes: {
    booked: number;
    bookedFromToday: number;
    bookedFromEarlier: number;
    replied: number;
    closed: number;
  };
  sla: {
    formLeads: number;
    calledCount: number;
    calledWithin5m: number;
    missedCallSla: number;
    pendingCallSla: number;
    gotFirstText: number;
    medianFirstCallMin: number | null;
    medianFirstTextMin: number | null;
  };
  activity: {
    outboundCalls: number;
    outboundCallsAnswered: number;
    textsSent: number;
    asmaaWritten: number;
    asmaaSent: number;
    asmaaAsWritten: number;
    asmaaEdited: number;
    asmaaAuto: number;
    followUpsSent: number;
    timesOffered: number;
  };
  closes: { key: string; count: number }[];
  bookedItems: {
    cardId: string;
    name: string;
    source: string | null;
    bookedAt: string;
    summary: string | null;
    fromToday: boolean;
    appointment: { startsAt: string; with: string | null } | null;
  }[];
  formLeadItems: {
    cardId: string;
    name: string;
    source: string | null;
    arrivedAt: string;
    stage: WorkflowStage;
    slaStatus: "hit" | "missed" | "pending";
    callMinutes: number | null;
    textMinutes: number | null;
  }[];
  closedItems: {
    cardId: string;
    name: string;
    closeKey: string;
    closedAt: string;
  }[];
  live: {
    waitingForReply: number;
    readyToBook: number;
    needsAttention: number;
    followUpDue: number;
    waitingCards: {
      cardId: string;
      name: string;
      stage: WorkflowStage;
      waitingSince: string;
      kind: WorkflowKind;
      status: "needs_attention" | "ready_to_book" | "new_lead" | "waiting";
    }[];
  };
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
  /** Ours, refused by Quo or the mail service: the customer never got it. `error` is the reason given. */
  failed?: boolean;
  error?: string | null;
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

export type WorkflowCardDetail = {
  id: string;
  stage: WorkflowStage;
  closedFrom?: WorkflowStage | null;
  kind: WorkflowKind;
  reason: string | null;
  leadId: string | null;
  conversationId: string | null;
  contactId: string | null;
  labels: WorkflowCardLabel[];
  readStep: WorkflowReadStep | null;
  closedAt: string | null;
  /** Why Asmaa doesn't read their number, if she doesn't. */
  aiOff: string | null;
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
  trail: WorkflowTrailLine[];
  createdAt: string;
  /** Their message, missed call or reminder we haven't answered yet: when it came in. */
  unansweredSince?: string | null;
  /** Snoozed: off the list until they message, or until `snoozedUntil` (a reminder). */
  snoozed?: boolean;
  snoozedUntil?: string | null;
  /** Scheduled visits on any of their deals. */
  appointments: { startsAt: string; with: string | null }[];
  history: WorkflowHistory;
  /** When the active Flow wait node resumes; null when not on a wait node. */
  followUpAt: string | null;
  /** Current node id in the active Flow graph. */
  flowNodeId?: string | null;
  /** Our texts since they last wrote or called. */
  unanswered: number;
  followUpMax: number;
  offered: WorkflowOfferedTime[];
  settings: { minutes: number; area: WorkflowArea | null; holdMinutes?: number };
  /** The address checked against the service area (kept so it's looked up once). */
  addressCheck: WorkflowAddressCheck | null;
  /** Times texted to other customers within the hold time who might still take them: not offered here. */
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

/** A time placeholder in a suggested text: {{t1}} for "Wednesday at 10 AM", {{t1:day}} for "Wednesday", {{t1:time}} for "10 AM". */
export const TIME_SLOT = /\{\{(t\d+)(?::(day|time))?\}\}/g;

/** "Wednesday" within the coming week, else "Wednesday, Nov 25": a text that asks about a day before offering a time. */
export function workflowDayLabel(iso: string, timeZone: string): string {
  const at = new Date(iso);
  const soon = at.getTime() - Date.now() < 6 * 86_400_000;
  return at.toLocaleDateString("en-US", soon ? { timeZone, weekday: "long" } : { timeZone, weekday: "long", month: "short", day: "numeric" });
}

/** "10 AM" or "1:30 PM", the way people text a time. */
export function workflowClockLabel(iso: string, timeZone: string): string {
  return new Date(iso).toLocaleTimeString("en-US", { timeZone, hour: "numeric", minute: "2-digit" }).replace(":00", "");
}

/** A time as it reads in a text to the customer: "Wednesday at 10 AM", "Wednesday, Nov 25 at 1:30 PM". */
export function workflowTextTime(iso: string, timeZone: string, part: "day" | "time" | null = null): string {
  if (part === "day") return workflowDayLabel(iso, timeZone);
  if (part === "time") return workflowClockLabel(iso, timeZone);
  return `${workflowDayLabel(iso, timeZone)} at ${workflowClockLabel(iso, timeZone)}`;
}

export function workflowTimeLabel(iso: string, timeZone: string): string {
  const at = new Date(iso);
  const day = at.toLocaleDateString("en-US", { timeZone, weekday: "long", month: "short", day: "numeric" });
  const time = at.toLocaleTimeString("en-US", { timeZone, hour: "numeric", minute: "2-digit" });
  return `${day} at ${time}`;
}
