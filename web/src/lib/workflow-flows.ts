import type { WorkflowSharedPrompt, WorkflowStage, WorkflowStep } from "./workflow-types";

// The blueprint of Appointment workflows: every rule (no AI) and every step
// where Asmaa reads a card, as the Flows tab draws them. The ids are the ones
// the database records on each card's trail (step + check, see the migration
// workflow_blueprint), so a card's path lights up on the map. The rules run
// in the database; this describes them, it doesn't run them.

/** One check of a rule, in the order the rule tries them; the first that matches wins. */
export type FlowCheck = {
  id: string;
  when: string;
  then: string;
  /** Where the card ends up: a column, the panel only, or no change. */
  lands?: WorkflowStage | "panel" | "same" | "nothing";
  /** The step Asmaa reads next. */
  reads?: WorkflowStep;
};

export type FlowRule = { id: string; title: string; trigger: string; checks: FlowCheck[]; note?: string };

export type FlowStepInfo = {
  id: WorkflowStep;
  title: string;
  columns: WorkflowStage[];
  purpose: string;
  /** Shared prompts it pulls in, after its own. */
  shared: WorkflowSharedPrompt[];
  given: string[];
  outputs: { id: string; text: string }[];
  /** The rules that act on her answer. */
  then: string;
};

export const FLOW_RULES: FlowRule[] = [
  {
    id: "land_form",
    title: "A lead comes in",
    trigger: "A new lead: a website form, the phone agent, or a deal someone makes by hand.",
    checks: [
      { id: "skip", when: "The company doesn't use Appointment workflows, the lead isn't new, or it's more than 2 days old", then: "Nothing happens", lands: "nothing" },
      { id: "joins_open_card", when: "They already have an open card with no deal (a maybe lead who then filled the form)", then: "The deal joins that card. A maybe lead moves to Warm leads. Asmaa writes a reply.", lands: "warm", reads: "lead_replies" },
      { id: "new_card", when: "Otherwise", then: "A new card in Cold leads (Returning customer if they had a deal before). Asmaa writes the first text.", lands: "cold", reads: "first_text" },
    ],
  },
  {
    id: "land_message",
    title: "They text, call or email",
    trigger: "A text, a call (picked up or missed), a voicemail or an email from them.",
    checks: [
      { id: "ai_off", when: "Their number is ignored, or it's a team member's phone", then: "Communication panel only, no card. Asmaa never reads it.", lands: "panel" },
      { id: "old", when: "The message is more than 2 days old (an import)", then: "Nothing happens", lands: "nothing" },
      { id: "first_reply", when: "They have a card in Cold leads", then: "Moves to Warm leads. The recommendation is thrown away. Asmaa reads it.", lands: "warm", reads: "lead_replies" },
      { id: "open_card", when: "They have an open card in Maybe lead or Warm leads", then: "Stays. The recommendation is thrown away; Waiting on them and Follow-up due come off. Asmaa reads it (Sort for a maybe lead).", lands: "same", reads: "lead_replies" },
      { id: "booked_customer", when: "Their card is in Booked", then: "Communication panel only, no card. Asmaa checks whether it's a new project.", lands: "panel", reads: "sort" },
      { id: "proposal_out", when: "Their card is in Proposal sent, or they have a proposal out", then: "Communication panel only, no card. Asmaa checks whether it's a new project.", lands: "panel", reads: "sort" },
      { id: "active_job", when: "Their card is in Job won, or they have a job on the go", then: "Communication panel only, no card. Asmaa checks whether it's a new project.", lands: "panel", reads: "sort" },
      { id: "came_back", when: "Their lead was closed in the last 60 days (or it's this conversation's closed card)", then: "Reopens in Warm leads (Maybe lead if there's no deal) with Came back. Asmaa reads it.", lands: "warm", reads: "lead_replies" },
      { id: "known_contact", when: "Someone we know, with nothing open", then: "A new Maybe lead card (Returning customer if they had a deal). Asmaa sorts it.", lands: "maybe", reads: "sort" },
      { id: "unknown_number", when: "A number or email address we don't know (a real person, not a newsletter or notification)", then: "A new Maybe lead card. Asmaa sorts it.", lands: "maybe", reads: "sort" },
    ],
    note: "Asmaa reads a card a quiet minute after their last message, so she reads the whole thought.",
  },
  {
    id: "land_team",
    title: "We text, call or email them",
    trigger: "Someone on the team texts or calls them from Quo, or emails them from Gmail (not from the card).",
    checks: [
      { id: "skip", when: "An ignored number, no open card, they've written since, or it's more than 2 hours old", then: "Nothing happens", lands: "nothing" },
      { id: "booked", when: "They have an upcoming estimate", then: "Moves to Booked", lands: "booked" },
      { id: "answered_call", when: "We called and they picked up (15 seconds or more)", then: "The recommendation is thrown away. Asmaa reads the call once Quo has its notes.", lands: "same", reads: "after_call" },
      { id: "texted", when: "We texted them", then: "No move. Waiting on them; follow-up the next weekday morning.", lands: "same" },
      { id: "emailed", when: "We emailed them from Gmail", then: "No move. Waiting on them; follow-up the next weekday morning.", lands: "same" },
      { id: "no_answer", when: "We called and they didn't answer", then: "No move. Waiting on them; follow-up the next weekday morning.", lands: "same" },
    ],
  },
  {
    id: "land_call_notes",
    title: "A call's notes come in late",
    trigger: "Quo writes a call's summary and transcript a few minutes after it ends.",
    checks: [
      { id: "redo", when: "Asmaa read the card before the notes came", then: "Her recommendation is thrown away and she reads it again.", lands: "same", reads: "after_call" },
    ],
  },
  {
    id: "land_follow_up",
    title: "A follow-up time comes",
    trigger: "Checked every 10 minutes for open cards whose follow-up time has passed.",
    checks: [
      { id: "max_texts", when: "Our last texts all went unanswered (as many as Settings allows)", then: "Moves to Closed with No reply", lands: "closed" },
      { id: "due", when: "Otherwise", then: "Waiting on them comes off, Follow-up due goes on. Asmaa writes the follow-up.", lands: "same", reads: "follow_up" },
    ],
  },
  {
    id: "land_booking",
    title: "An estimate is booked",
    trigger: "An appointment on their deal, or a DripJobs event on the shared calendar.",
    checks: [
      { id: "serviceflow", when: "An estimate is booked in ServiceFlow for their deal", then: "Moves to Booked", lands: "booked" },
      { id: "dripjobs", when: "A DripJobs \"Name - On-Site Estimate\" event matches their full name, or their street and first name", then: "Moves to Booked", lands: "booked" },
    ],
  },
  {
    id: "land_deal",
    title: "The deal moves on in Sales",
    trigger: "Something happens on the card's deal: a proposal, a job, or its status in Sales. Read only: Sales isn't changed.",
    checks: [
      { id: "job_won", when: "A proposal is accepted, a job is made, or the deal is marked won", then: "Moves to Job won (even from Closed)", lands: "job_won" },
      { id: "proposal_sent", when: "A proposal is sent, or the deal is marked Proposal sent (from an open card or Booked)", then: "Moves to Proposal sent", lands: "proposal_sent" },
      { id: "lost", when: "The deal is marked lost", then: "Moves to Closed with Not interested", lands: "closed" },
    ],
    note: "Asmaa doesn't read cards in Proposal sent or Job won; their messages show in the Communication panel.",
  },
  {
    id: "rule_sort",
    title: "After Asmaa sorts a message",
    trigger: "The rules act on her verdict.",
    checks: [
      { id: "confirmed", when: "She says it's a lead and the card already has a deal", then: "Moves to Warm leads. She writes the reply.", lands: "warm", reads: "lead_replies" },
      { id: "confirmed_no_deal", when: "She says it's a lead (no deal yet)", then: "Stays a Maybe lead: she never makes a deal. She writes the reply; you make the deal with It's a lead.", lands: "same", reads: "lead_replies" },
      { id: "no_deal", when: "A card in Cold or Warm leads with no deal", then: "Back to Maybe lead until you make the deal", lands: "maybe" },
      { id: "unclear", when: "She isn't sure yet", then: "Stays a Maybe lead. She replies to find out how we can help.", lands: "same", reads: "maybe_reply" },
      { id: "not_a_lead", when: "Not a lead, or about work we already did", then: "Moves to Closed with Not a lead", lands: "closed" },
      { id: "spam", when: "Spam", then: "Moves to Closed with Spam", lands: "closed" },
    ],
    note: "For someone with work on the go (no card), a new project makes a Maybe lead card (no deal); anything else stays in the Communication panel. Deals are only made by you: It's a lead, or Book.",
  },
  {
    id: "rule_labels",
    title: "After Asmaa writes a recommendation",
    trigger: "The rules check her answer, then label the card.",
    checks: [
      { id: "booking_block", when: "She offers or books a time for someone with an estimate, a job or a live proposal", then: "Nothing to approve: Needs attention, with why", lands: "same" },
      { id: "estimate_claim", when: "She thinks an estimate is booked, but none is", then: "Nothing to approve: Needs attention", lands: "same" },
      { id: "no_time", when: "She wants to book a time that isn't open any more", then: "Nothing to approve: Needs attention", lands: "same" },
      { id: "no_text", when: "She recommends a text but didn't write one", then: "Nothing to approve: Needs attention", lands: "same" },
      { id: "missing_details", when: "She wants to book, but we don't have their name, a phone number or email, or the address", then: "Nothing to approve: Needs attention, with what's missing", lands: "same" },
      { id: "text", when: "A text to send", then: "Reply ready", lands: "same" },
      { id: "book", when: "A time to book", then: "Ready to book", lands: "same" },
    ],
  },
  {
    id: "manager",
    title: "What you do",
    trigger: "Nothing is sent or booked without your click.",
    checks: [
      { id: "sent_text", when: "Send her reply (a text, or an email if they emailed)", then: "Waiting on them; Needs attention comes off; follow-up no sooner than the next weekday morning", lands: "same" },
      { id: "booked", when: "Book the estimate (needs the address)", then: "Moves to Booked", lands: "booked" },
      { id: "confirmed_lead", when: "Create lead on a maybe lead (needs their name and email)", then: "Moves to Warm leads with a deal; Asmaa writes the reply", lands: "warm", reads: "lead_replies" },
      { id: "closed", when: "Close it, with a reason", then: "Moves to Closed", lands: "closed" },
      { id: "reopened", when: "Reopen a closed card", then: "Back to Warm leads (Maybe lead without a deal)", lands: "warm" },
      { id: "ai_off", when: "Ignore the number", then: "Closes its cards; it never makes a card again", lands: "closed" },
      { id: "dripjobs", when: "Placed from DripJobs", then: "Put in the column its deal is in on the DripJobs Sales pipeline" },
      { id: "added_maybe", when: "Added as a maybe lead", then: "A number that wrote or called with no card: Asmaa sorts it", lands: "maybe", reads: "sort" },
      { id: "read_again", when: "Asked Asmaa to read it", then: "She reads the card again", lands: "same" },
    ],
  },
];

const GIVEN_CONVERSATION = "The whole conversation: texts, emails, voicemails, and calls with Quo's summary and transcript";
const GIVEN_HISTORY = "Their history with us: deals, proposals, jobs, past visits, booked estimates";
const GIVEN_LABELS = "The card's labels, and the labels she can set with their \"when\" lines";
const GIVEN_TIMES = "Open times ranked by drive (t1 adds the least driving), and the times we already texted them";
const GIVEN_ADDRESS = "Whether their address is inside the service area";
const GIVEN_CHAT = "Your chat with her about the card, when you ask";

const WRITE_OUTPUTS = [
  { id: "text", text: "A text for you to send (Reply ready)" },
  { id: "book", text: "A time to book that they agreed to (Ready to book)" },
  { id: "close", text: "Close it, with why (you click Close)" },
  { id: "none", text: "Nothing to send now: waiting on them, or Needs attention with why" },
];

export const FLOW_STEPS: FlowStepInfo[] = [
  {
    id: "sort",
    title: "Sort a new message",
    columns: ["maybe"],
    purpose: "Decide what a message from a maybe lead (or from a customer with work on the go) is. No reply in this step.",
    shared: ["asmaa", "company_facts", "labels"],
    given: [GIVEN_CONVERSATION, GIVEN_HISTORY, GIVEN_LABELS],
    outputs: [
      { id: "lead", text: "A lead: wants painting" },
      { id: "new_project", text: "A new project from someone we know" },
      { id: "unclear", text: "Not sure yet (the default)" },
      { id: "existing_work", text: "About work we already quoted or did" },
      { id: "not_a_lead", text: "Not a lead: job applicant, supplier, wrong number…" },
      { id: "spam", text: "Spam" },
    ],
    then: "rule_sort",
  },
  {
    id: "first_text",
    title: "First text to a form lead",
    columns: ["cold"],
    purpose: "Reply fast to a new lead: thank them and go straight to asking about a day for a free estimate.",
    shared: ["asmaa", "voice", "company_facts", "times", "labels"],
    given: ["What they wrote on the form", GIVEN_HISTORY, GIVEN_TIMES, GIVEN_ADDRESS, GIVEN_LABELS],
    outputs: WRITE_OUTPUTS,
    then: "rule_labels",
  },
  {
    id: "maybe_reply",
    title: "Reply to a maybe lead",
    columns: ["maybe"],
    purpose: "Find out kindly what they need: first how we can help, then the address, then their name and email. No times yet.",
    shared: ["asmaa", "voice", "company_facts", "labels"],
    given: [GIVEN_CONVERSATION, GIVEN_HISTORY, GIVEN_LABELS, GIVEN_CHAT],
    outputs: WRITE_OUTPUTS,
    then: "rule_labels",
  },
  {
    id: "lead_replies",
    title: "A lead replies",
    columns: ["warm"],
    purpose: "Answer what they asked, then move one step closer to a booked estimate.",
    shared: ["asmaa", "voice", "company_facts", "times", "labels"],
    given: [GIVEN_CONVERSATION, GIVEN_HISTORY, GIVEN_TIMES, GIVEN_ADDRESS, GIVEN_LABELS, GIVEN_CHAT],
    outputs: WRITE_OUTPUTS,
    then: "rule_labels",
  },
  {
    id: "after_call",
    title: "After a call",
    columns: ["warm", "cold"],
    purpose: "Read what was said on the call and do what was agreed: book it, text a day, or wait for them.",
    shared: ["asmaa", "voice", "company_facts", "times", "labels"],
    given: ["The call's summary, next steps and transcript", GIVEN_CONVERSATION, GIVEN_TIMES, GIVEN_LABELS, GIVEN_CHAT],
    outputs: WRITE_OUTPUTS,
    then: "rule_labels",
  },
  {
    id: "follow_up",
    title: "Follow-up",
    columns: ["maybe", "cold", "warm"],
    purpose: "They didn't answer by the follow-up time: check in, lighter each time, the last one leaving the door open.",
    shared: ["asmaa", "voice", "times", "labels"],
    given: [GIVEN_CONVERSATION, "How many of our texts are unanswered, and the most before it closes", GIVEN_TIMES, GIVEN_LABELS],
    outputs: WRITE_OUTPUTS,
    then: "rule_labels",
  },
];

export const flowRule = (id: string) => FLOW_RULES.find((rule) => rule.id === id) ?? null;
export const flowStep = (id: string) => FLOW_STEPS.find((step) => step.id === id) ?? null;

// ─── The map ────────────────────────────────────────────────────────────────
// The board's columns are the boxes and the arrows are the moves between
// them. Each arrow stands for the rule checks that make that move (the step
// and check every card records on its trail), so a card's path lights up.

export const MAP_WIDTH = 1860;
export const MAP_HEIGHT = 870;

/** A trail line's step and check. */
export type MapMatch = [step: string, check: string];

/** A rule and the checks of it that something on the map stands for. */
export type MapWay = { rule: string; checks: string[] };

export type MapBox = {
  id: string;
  kind: "entry" | "panel";
  title: string;
  sub: string;
  ways: MapWay[];
  x: number;
  y: number;
  w: number;
  h: number;
};

export type MapColumn = { stage: WorkflowStage; x: number; y: number; w: number; h: number };

export type MapEdge = {
  id: string;
  /** The move in a sentence, for its panel. */
  title: string;
  /** On the arrow; empty draws none (the box it starts from says it). */
  label: string;
  ways: MapWay[];
  /** Trail lines that take it without being one of its ways. */
  also?: MapMatch[];
  /** Instead of its ways and `also`: the trail lines that take it (and its count). */
  matches?: MapMatch[];
  /** Only for cards moving out of these columns (the same rule, drawn twice). */
  from?: WorkflowStage[];
  to: WorkflowStage | "panel";
  points: [number, number][];
  labelAt: [number, number];
  dashed?: boolean;
};

export const MAP_GROUP = { x: 290, y: 200, w: 650, h: 644 };

export const MAP_COLUMNS: MapColumn[] = [
  { stage: "maybe", x: 310, y: 244, w: 270, h: 200 },
  { stage: "cold", x: 310, y: 462, w: 270, h: 160 },
  { stage: "warm", x: 650, y: 244, w: 270, h: 378 },
  { stage: "booked", x: 1100, y: 244, w: 210, h: 170 },
  { stage: "proposal_sent", x: 1380, y: 244, w: 210, h: 170 },
  { stage: "job_won", x: 1660, y: 244, w: 180, h: 170 },
  { stage: "closed", x: 1100, y: 520, w: 740, h: 200 },
];

/** Where Asmaa reads cards in each open column, in plain words. */
export const COLUMN_STEPS: Partial<Record<WorkflowStage, { step: WorkflowStep; label: string }[]>> = {
  maybe: [
    { step: "sort", label: "Sorts it: a lead or not?" },
    { step: "maybe_reply", label: "Asks how we can help" },
    { step: "follow_up", label: "Follows up" },
  ],
  cold: [
    { step: "first_text", label: "Writes the first text" },
    { step: "follow_up", label: "Follows up" },
  ],
  warm: [
    { step: "lead_replies", label: "Replies and offers a day" },
    { step: "after_call", label: "Reads a call" },
    { step: "follow_up", label: "Follows up" },
  ],
};

/** What happens in the columns Asmaa doesn't write in. */
export const COLUMN_NOTES: Partial<Record<WorkflowStage, string>> = {
  booked: "Asmaa stops writing. Moves on when the deal does in Sales.",
  proposal_sent: "Follows their deal in Sales. Their messages show in the Communication panel.",
  job_won: "Done. Their messages show in the Communication panel.",
  closed:
    "Every closed card says why: No reply, Not interested, Not a lead, Outside area, Spam or Dealt with. Closed cards leave the board after 14 days.",
};

export const MAP_BOXES: MapBox[] = [
  {
    id: "entry_customer", kind: "entry", title: "A customer writes or calls", sub: "They have a booked estimate, a proposal or a job",
    ways: [{ rule: "land_message", checks: ["booked_customer", "proposal_out", "active_job"] }], x: 20, y: 12, w: 230, h: 80,
  },
  {
    id: "entry_ai_off", kind: "entry", title: "Crew, suppliers, spam", sub: "Ignored numbers, and team phones",
    ways: [{ rule: "land_message", checks: ["ai_off"] }], x: 20, y: 100, w: 230, h: 80,
  },
  {
    id: "entry_message", kind: "entry", title: "Someone new texts or calls", sub: "Or someone we know with nothing open",
    ways: [{ rule: "land_message", checks: ["unknown_number", "known_contact"] }], x: 20, y: 260, w: 230, h: 80,
  },
  {
    id: "entry_form", kind: "entry", title: "A form lead comes in", sub: "Website form, phone agent, or a deal made by hand",
    ways: [{ rule: "land_form", checks: ["new_card"] }], x: 20, y: 500, w: 230, h: 80,
  },
  {
    id: "panel", kind: "panel", title: "Communication panel only (no card)",
    sub: "Their messages show beside the board, not as a card. Asmaa only checks whether it's a new project.",
    ways: [{ rule: "land_message", checks: ["booked_customer", "proposal_out", "active_job", "ai_off"] }], x: 310, y: 12, w: 610, h: 168,
  },
];

/** While a card is in Maybe, Cold or Warm: what happens without it moving. */
export const WHILE_OPEN: { id: string; when: string; then: string; ways: MapWay[] }[] = [
  { id: "w_writes", when: "They write again", then: "Asmaa reads it a minute later", ways: [{ rule: "land_message", checks: ["open_card"] }] },
  {
    id: "w_team", when: "We text or call them from Quo", then: "Waiting on them; follow-up the next weekday morning",
    ways: [{ rule: "land_team", checks: ["texted", "no_answer"] }],
  },
  {
    id: "w_call", when: "We call and they pick up", then: "Asmaa reads the call once Quo's notes are in",
    ways: [{ rule: "land_team", checks: ["answered_call"] }, { rule: "land_call_notes", checks: ["redo"] }],
  },
  { id: "w_follow", when: "Their follow-up time comes", then: "Asmaa writes the follow-up", ways: [{ rule: "land_follow_up", checks: ["due"] }] },
];

export const WHILE_OPEN_BOX = { x: 310, y: 640, w: 610, h: 132 };
export const APPROVE_BOX = { x: 310, y: 784, w: 610, h: 46 };
export const APPROVE_WAYS: MapWay[] = [{ rule: "manager", checks: ["sent_text", "booked", "confirmed_lead", "closed", "reopened", "ai_off"] }];

const col = (stage: WorkflowStage) => MAP_COLUMNS.find((item) => item.stage === stage)!;

export const MAP_EDGES: MapEdge[] = [
  {
    id: "e_customer", title: "A customer with a booking, a proposal or a job writes", label: "", to: "panel",
    ways: [{ rule: "land_message", checks: ["booked_customer", "proposal_out", "active_job"] }],
    points: [[250, 52], [310, 52]], labelAt: [280, 52],
  },
  {
    id: "e_ai_off", title: "Crew, suppliers or spam write", label: "", to: "panel",
    ways: [{ rule: "land_message", checks: ["ai_off"] }], points: [[250, 140], [310, 140]], labelAt: [280, 140],
  },
  {
    id: "e_new", title: "Someone new texts or calls", label: "", to: "maybe",
    ways: [{ rule: "land_message", checks: ["unknown_number", "known_contact"] }], also: [["manager", "added_maybe"]],
    points: [[250, 300], [col("maybe").x, 300]], labelAt: [280, 300],
  },
  {
    id: "e_form", title: "A form lead comes in", label: "", to: "cold",
    ways: [{ rule: "land_form", checks: ["new_card"] }], points: [[250, 540], [col("cold").x, 540]], labelAt: [280, 540],
  },
  {
    id: "e_maybe_warm", title: "A maybe lead turns out to be a lead", label: "It's a lead", to: "warm",
    ways: [{ rule: "rule_sort", checks: ["confirmed"] }, { rule: "manager", checks: ["confirmed_lead"] }, { rule: "land_form", checks: ["joins_open_card"] }],
    points: [[580, 300], [650, 300]], labelAt: [615, 284],
  },
  {
    id: "e_cold_warm", title: "A cold lead replies", label: "They reply", to: "warm",
    ways: [{ rule: "land_message", checks: ["first_reply"] }], points: [[580, 560], [650, 560]], labelAt: [615, 544],
  },
  {
    id: "e_new_project", title: "A customer asks about a new project", label: "A new project", to: "warm",
    ways: [{ rule: "land_message", checks: ["booked_customer", "proposal_out", "active_job"] }], matches: [["sort", "new_project"]],
    points: [[785, 180], [785, 244]], labelAt: [785, 222],
  },
  {
    id: "e_booked", title: "An estimate gets booked", label: "Estimate booked", to: "booked",
    ways: [{ rule: "manager", checks: ["booked"] }, { rule: "land_booking", checks: ["serviceflow", "dripjobs"] }, { rule: "land_team", checks: ["booked"] }],
    points: [[940, 330], [col("booked").x, 330]], labelAt: [1020, 314],
  },
  {
    id: "e_sent", title: "A proposal is sent", label: "Sent", to: "proposal_sent",
    ways: [{ rule: "land_deal", checks: ["proposal_sent"] }], points: [[1310, 330], [col("proposal_sent").x, 330]], labelAt: [1345, 314],
  },
  {
    id: "e_won", title: "The proposal is accepted, or a job is made", label: "Accepted", to: "job_won",
    ways: [{ rule: "land_deal", checks: ["job_won"] }], points: [[1590, 330], [col("job_won").x, 330]], labelAt: [1625, 314],
  },
  {
    id: "e_booked_lost", title: "The deal is marked lost in Sales", label: "Marked lost", to: "closed", from: ["booked"],
    ways: [{ rule: "land_deal", checks: ["lost"] }], points: [[1205, 414], [1205, 520]], labelAt: [1205, 467],
  },
  {
    id: "e_proposal_lost", title: "The deal is marked lost in Sales", label: "Marked lost", to: "closed", from: ["proposal_sent"],
    ways: [{ rule: "land_deal", checks: ["lost"] }], points: [[1485, 414], [1485, 520]], labelAt: [1485, 467],
  },
  {
    id: "e_closed", title: "An open lead closes", label: "Not a lead, no reply, or you close it", to: "closed", from: ["maybe", "cold", "warm"],
    ways: [
      { rule: "land_follow_up", checks: ["max_texts"] },
      { rule: "rule_sort", checks: ["not_a_lead", "spam"] },
      { rule: "manager", checks: ["closed", "ai_off"] },
      { rule: "land_deal", checks: ["lost"] },
    ],
    points: [[940, 680], [col("closed").x, 680]], labelAt: [1020, 680],
  },
  {
    id: "e_came_back", title: "A closed lead writes again", label: "Writes again", to: "warm", dashed: true,
    ways: [{ rule: "land_message", checks: ["came_back"] }, { rule: "manager", checks: ["reopened"] }],
    points: [[col("closed").x, 580], [920, 580]], labelAt: [1020, 564],
  },
];

/** Every trail (step, check) a way stands for. */
export const wayMatches = (ways: MapWay[]): MapMatch[] => ways.flatMap((way) => way.checks.map((check): MapMatch => [way.rule, check]));

/** The trail lines that take an arrow. */
export const edgeMatches = (edge: MapEdge): MapMatch[] => edge.matches ?? [...wayMatches(edge.ways), ...(edge.also ?? [])];

const hits = (matches: MapMatch[], step: string, check: string | null) => matches.some(([s, c]) => s === step && c === check);

/**
 * The map items a card's trail went through, numbered by the first line that
 * reached each: arrows, boxes, the "while open" lines, Asmaa's steps in the
 * column the card was in, and the columns themselves.
 */
export function mapPath(trail: { step: string; check: string | null; from: WorkflowStage | null; to: WorkflowStage | null }[]) {
  const items = new Map<string, number>();
  const mark = (id: string, order: number) => {
    if (!items.has(id)) items.set(id, order);
  };
  let stage: WorkflowStage | null = null;
  trail.forEach((line, index) => {
    const order = index + 1;
    const before = line.from ?? stage;
    for (const edge of MAP_EDGES) {
      if (!hits(edgeMatches(edge), line.step, line.check)) continue;
      if (edge.from && before && !edge.from.includes(before)) continue;
      mark(edge.id, order);
    }
    for (const box of MAP_BOXES) if (hits(wayMatches(box.ways), line.step, line.check)) mark(box.id, order);
    for (const row of WHILE_OPEN) if (hits(wayMatches(row.ways), line.step, line.check)) mark(row.id, order);
    if (hits(wayMatches(APPROVE_WAYS), line.step, line.check)) mark("approve", order);
    if (stage && (COLUMN_STEPS[stage] ?? []).some((item) => item.step === line.step)) mark(`step:${stage}:${line.step}`, order);
    if (line.to) {
      stage = line.to;
      mark(`col:${line.to}`, order);
    } else if (!stage && line.from) {
      stage = line.from;
    }
  });
  return items;
}

/** Plain words for a trail line's step. */
export function stepTitle(step: string): string {
  return flowRule(step)?.title ?? flowStep(step)?.title ?? (step === "history" ? "Before the rebuild" : step);
}

/** Plain words for a check. */
export function checkText(step: string, check: string | null): string | null {
  if (!check) return null;
  const rule = flowRule(step);
  if (rule) return rule.checks.find((item) => item.id === check)?.when ?? check.replace(/_/g, " ");
  const info = flowStep(step);
  if (info) return info.outputs.find((item) => item.id === check)?.text ?? check.replace(/_/g, " ");
  return check.replace(/_/g, " ");
}

// ─── The Playbook: each column's page ───────────────────────────────────────
// For every column: the rule checks that bring a lead in, what happens while
// it's there, what moves it out, the prompts Asmaa uses there and who may do
// what. Checks are named by rule and check id, so the wording is FLOW_RULES'.

/** A rule's check, as "rule.check". */
export type PlayRef = `${string}.${string}`;

export type PlayAction = {
  what: string;
  /** auto: no click. approval: you click. switch: approval unless switched on for that step. never: she can't. */
  how: "auto" | "approval" | "switch" | "never";
  step?: WorkflowStep;
  note?: string;
};

export type StagePlay = {
  /** One line on what the column is for. */
  about: string;
  in: PlayRef[];
  here: PlayRef[];
  out: { ref: PlayRef; to: WorkflowStage }[];
  /** Asmaa's prompts in this column, in the order a lead meets them. */
  prompts: WorkflowStep[];
  asmaa: PlayAction[];
  you: string[];
  /** Extra lines the rules can't say. */
  notes?: string[];
  /** This column's own wording for a check, over PLAY_SAY. */
  say?: Record<string, { when?: string; then?: string }>;
};

/** Each check in one short line, as a column's page says it (FLOW_RULES has the full wording). */
export const PLAY_SAY: Record<string, { when?: string; then?: string }> = {
  "land_message.unknown_number": { when: "A number we don't know texts, calls or emails" },
  "land_message.known_contact": { when: "Someone we know writes, with nothing open" },
  "land_message.open_card": { when: "They write again", then: "Her recommendation is thrown away and she reads it again" },
  "land_message.first_reply": { when: "They reply" },
  "land_message.came_back": { when: "A lead closed in the last 60 days writes again" },
  "land_message.booked_customer": { when: "They write or call", then: "Communication panel only. She checks whether it's a new project." },
  "land_message.proposal_out": { when: "They write or call", then: "Communication panel only. She checks whether it's a new project." },
  "land_message.active_job": { when: "They write or call", then: "Communication panel only. She checks whether it's a new project." },
  "land_form.new_card": { when: "A new form lead: website form, phone agent, or a deal made by hand" },
  "land_form.joins_open_card": { when: "They fill in the form" },
  "land_team.texted": { when: "We text them from Quo", then: "Waiting on them. Follow-up the next weekday morning." },
  "land_team.no_answer": { when: "We call and they don't answer", then: "Waiting on them. Follow-up the next weekday morning." },
  "land_team.answered_call": { when: "We call and they pick up", then: "She reads the call once Quo has its notes" },
  "land_team.booked": { when: "We text or call them and an estimate is already coming up" },
  "land_call_notes.redo": { when: "A call's notes arrive after she read the card", then: "She reads it again" },
  "land_follow_up.due": { when: "Their follow-up time comes", then: "She writes the follow-up" },
  "land_follow_up.max_texts": { when: "Our last texts all went unanswered (the number in Settings)" },
  "land_booking.serviceflow": { when: "An estimate is booked in ServiceFlow" },
  "land_booking.dripjobs": { when: "A DripJobs on-site estimate matches their name or street" },
  "land_deal.proposal_sent": { when: "A proposal is sent in Sales" },
  "land_deal.job_won": { when: "The proposal is accepted, or a job is made" },
  "land_deal.lost": { when: "The deal is marked lost in Sales" },
  "rule_sort.confirmed": { when: "She sorts it as a lead" },
  "rule_sort.unclear": { when: "She isn't sure yet", then: "She writes a reply asking how we can help" },
  "rule_sort.not_a_lead": { when: "She sorts it as not a lead" },
  "rule_sort.spam": { when: "She sorts it as spam" },
  "manager.confirmed_lead": { when: "You mark it as a lead" },
  "manager.closed": { when: "You close it, with a reason" },
  "manager.ai_off": { when: "You ignore the number" },
  "manager.booked": { when: "You book the estimate" },
  "manager.reopened": { when: "You reopen a closed card" },
  "manager.dripjobs": { when: "Placed here from DripJobs" },
  "manager.added_maybe": { when: "You add a number from the Communication panel" },
};

/** When each prompt runs, in plain words. */
export const PROMPT_RUNS: Record<WorkflowStep, string[]> = {
  sort: ["A new maybe lead comes in", "A maybe lead writes or calls again", "A customer in Booked, Proposal sent or Job won writes: is it a new project?"],
  maybe_reply: ["She sorted a message and isn't sure yet", "You chat with her about the card"],
  first_text: ["A new form lead lands in Cold leads"],
  lead_replies: ["A lead writes", "A cold lead replies for the first time", "A maybe lead turns out to be a lead", "A closed lead comes back"],
  after_call: ["We call and they pick up (15 seconds or more)", "The call's notes arrive after she read the card"],
  follow_up: ["The follow-up time comes with no answer from them"],
};

const OPEN_HERE: PlayRef[] = ["land_team.texted", "land_team.emailed", "land_team.no_answer", "land_follow_up.due"];
const CALL_HERE: PlayRef[] = ["land_team.answered_call", "land_call_notes.redo"];
const TO_BOOKED: StagePlay["out"] = [
  { ref: "manager.booked", to: "booked" },
  { ref: "land_booking.serviceflow", to: "booked" },
  { ref: "land_booking.dripjobs", to: "booked" },
  { ref: "land_team.booked", to: "booked" },
];
const DEAL_ON: StagePlay["out"] = [
  { ref: "land_deal.proposal_sent", to: "proposal_sent" },
  { ref: "land_deal.job_won", to: "job_won" },
];
const TO_CLOSED: StagePlay["out"] = [
  { ref: "land_follow_up.max_texts", to: "closed" },
  { ref: "manager.closed", to: "closed" },
  { ref: "manager.ai_off", to: "closed" },
];
const WRITE_ACTIONS = (reply: WorkflowStep, replyName: string): PlayAction[] => [
  { what: replyName, how: AUTO_SWITCH.includes(reply) ? "switch" : "approval", step: reply },
  { what: "Act on a call", how: "approval", step: "after_call" },
  { what: "Follow-up texts", how: "switch", step: "follow_up" },
  { what: "Recommend closing", how: "approval" },
  { what: "Set labels", how: "auto" },
  { what: "Book an estimate", how: "never" },
  { what: "Talk prices, complaints or rescheduling", how: "never" },
];
/** The texts that can be switched to go out on their own (the database enforces the same list). */
const AUTO_SWITCH: WorkflowStep[] = ["first_text", "follow_up"];
const YOU_OPEN = ["Send her text", "Book the estimate", "Chat with her", "Ask her to read again", "Close", "Ignore the number"];

export const STAGE_PLAY: Record<WorkflowStage, StagePlay> = {
  maybe: {
    about: "Someone wrote, called or emailed and has no deal yet. Asmaa never makes a deal: you do, with It's a lead (their name, and a phone number or email).",
    in: ["land_message.unknown_number", "land_message.known_contact", "manager.added_maybe", "land_message.came_back", "manager.reopened", "rule_sort.no_deal"],
    here: ["land_message.open_card", "rule_sort.unclear", "rule_sort.confirmed_no_deal", ...OPEN_HERE, "land_team.answered_call"],
    say: {
      "land_message.open_card": { then: "Her recommendation is thrown away and she sorts it again" },
      "land_team.answered_call": { then: "She sorts it again once Quo has the call's notes" },
      "land_message.came_back": { when: "A closed lead with no deal writes again" },
      "manager.reopened": { when: "You reopen a closed card that has no deal" },
    },
    out: [
      { ref: "manager.confirmed_lead", to: "warm" },
      { ref: "land_form.joins_open_card", to: "warm" },
      { ref: "rule_sort.not_a_lead", to: "closed" },
      { ref: "rule_sort.spam", to: "closed" },
      ...TO_CLOSED,
    ],
    prompts: ["sort", "maybe_reply", "follow_up"],
    asmaa: [
      { what: "Sort messages", how: "auto", step: "sort" },
      { what: "Close spam and not-a-lead", how: "auto", step: "sort" },
      { what: "Set labels", how: "auto" },
      { what: "Ask how we can help", how: "approval", step: "maybe_reply" },
      { what: "Follow-up texts", how: "switch", step: "follow_up" },
      { what: "Offer estimate times", how: "never" },
    ],
    you: ["Send her text", "Mark as a lead", "Chat with her", "Ask her to read again", "Close", "Ignore the number", "Add a number from the Communication panel"],
  },
  cold: {
    about: "A form lead we haven't heard back from yet.",
    in: ["land_form.new_card", "manager.dripjobs"],
    here: [...OPEN_HERE, ...CALL_HERE],
    out: [{ ref: "land_message.first_reply", to: "warm" }, ...TO_BOOKED, ...DEAL_ON, ...TO_CLOSED, { ref: "land_deal.lost", to: "closed" }],
    prompts: ["first_text", "after_call", "follow_up"],
    asmaa: WRITE_ACTIONS("first_text", "First text"),
    you: YOU_OPEN,
  },
  warm: {
    about: "A lead we're talking with. The goal is a booked estimate.",
    in: ["land_message.first_reply", "manager.confirmed_lead", "land_form.joins_open_card", "land_message.came_back", "manager.reopened", "manager.dripjobs"],
    here: ["land_message.open_card", ...OPEN_HERE, ...CALL_HERE],
    out: [...TO_BOOKED, ...DEAL_ON, ...TO_CLOSED, { ref: "land_deal.lost", to: "closed" }],
    prompts: ["lead_replies", "after_call", "follow_up"],
    asmaa: WRITE_ACTIONS("lead_replies", "Replies"),
    you: YOU_OPEN,
    notes: ["A customer in Booked, Proposal sent or Job won who asks about a new project gets a new deal and a card here."],
  },
  booked: {
    about: "The estimate is on the calendar. Asmaa stops writing.",
    in: ["manager.booked", "land_booking.serviceflow", "land_booking.dripjobs", "land_team.booked", "manager.dripjobs"],
    here: ["land_message.booked_customer"],
    out: [...DEAL_ON, { ref: "land_deal.lost", to: "closed" }],
    prompts: [],
    asmaa: [
      { what: "Spot a new project", how: "auto", step: "sort" },
      { what: "Reply", how: "never" },
    ],
    you: ["Reply from the Communication panel", "Close"],
  },
  proposal_sent: {
    about: "They have our proposal. The card follows the deal in Sales.",
    in: ["land_deal.proposal_sent", "manager.dripjobs"],
    here: ["land_message.proposal_out"],
    out: [
      { ref: "land_deal.job_won", to: "job_won" },
      { ref: "land_deal.lost", to: "closed" },
    ],
    prompts: [],
    asmaa: [
      { what: "Spot a new project", how: "auto", step: "sort" },
      { what: "Reply", how: "never" },
    ],
    you: ["Reply from the Communication panel", "Close"],
  },
  job_won: {
    about: "They accepted. Done.",
    in: ["land_deal.job_won", "manager.dripjobs"],
    here: ["land_message.active_job"],
    out: [],
    prompts: [],
    asmaa: [
      { what: "Spot a new project", how: "auto", step: "sort" },
      { what: "Reply", how: "never" },
    ],
    you: ["Reply from the Communication panel"],
  },
  closed: {
    about: "Every closed card says why. It leaves the board after 14 days.",
    in: ["land_follow_up.max_texts", "rule_sort.not_a_lead", "rule_sort.spam", "manager.closed", "manager.ai_off", "land_deal.lost"],
    here: [],
    out: [
      { ref: "land_message.came_back", to: "warm" },
      { ref: "manager.reopened", to: "warm" },
      { ref: "land_deal.job_won", to: "job_won" },
    ],
    prompts: [],
    asmaa: [],
    you: ["Reopen"],
    notes: ["Reasons: No reply, Not interested, Not a lead, Outside area, Spam, Dealt with.", "A card with no deal goes back to Maybe lead instead of Warm leads."],
    say: { "manager.reopened": { when: "You reopen it" } },
  },
};

/** A "rule.check" as a column's page says it: what happened, what it does, and who does it. */
export function playLine(stage: WorkflowStage, ref: PlayRef) {
  const [ruleId, checkId] = ref.split(".");
  const rule = flowRule(ruleId);
  const check = rule?.checks.find((item) => item.id === checkId);
  if (!rule || !check) return null;
  const say = { ...PLAY_SAY[ref], ...STAGE_PLAY[stage].say?.[ref] };
  const who: "You" | "Asmaa" | "Rule" = ruleId === "manager" ? "You" : ruleId === "rule_sort" ? "Asmaa" : "Rule";
  return { when: say.when ?? check.when, then: say.then ?? check.then, who };
}

/**
 * What you can do on a card, as actions: what it needs, its steps in order,
 * and what happens if it fails. `check` is its line on the card's trail
 * (manager.<check>), which counts its runs.
 */
export type YouAction = { check?: string; needs?: string[]; steps: string[]; fails?: string };

export const YOU_ACTIONS: Record<string, YouAction> = {
  "Send her text": {
    check: "sent_text",
    needs: ["Her text (you can change its times first)", "Their phone number, or their email address for an email"],
    steps: [
      "Goes the way they last wrote: a text from Quo, or an email from Gmail in their email thread. Send as Text or Email switches it",
      "Adds Waiting on them",
      "Takes off Reply ready, Follow-up due and Needs attention",
      "Sets the follow-up, never sooner than the next weekday morning",
    ],
    fails: "The error shows on the card. Nothing is sent and the card doesn't change.",
  },
  "Book the estimate": {
    check: "booked",
    needs: ["Their name, a phone number or email, and the job address", "An open time and a salesperson"],
    steps: ["Books the appointment in ServiceFlow", "Sends them your usual confirmation", "Moves the card to Booked"],
    fails: "The error shows on the card. Nothing is booked or texted.",
  },
  "Mark as a lead": {
    check: "confirmed_lead",
    needs: ["Their name and email (Create lead fills in what we know; you add the rest)"],
    steps: [
      "Makes their contact and deal; another Maybe lead with the same phone or email joins this one",
      "Moves the card to Warm leads",
      "Sends the deal to DripJobs (Zapier)",
      "Asmaa writes the reply with the A lead replies prompt",
    ],
  },
  Close: {
    check: "closed",
    needs: ["A reason: No reply, Not interested, Not a lead, Outside area, Spam or Dealt with"],
    steps: ["Moves the card to Closed", "Adds the reason as its label"],
  },
  Reopen: { check: "reopened", steps: ["Moves the card back to Warm leads (Maybe lead if it has no deal)"] },
  "Ignore the number": {
    check: "ai_off",
    steps: ["Adds the number to Ignored numbers in Settings", "Closes its cards", "It never makes a card again; its texts still show in the Inbox"],
  },
  "Ask her to read again": { check: "read_again", steps: ["Asmaa reads the card again and gives a new recommendation"] },
  "Chat with her": { steps: ["Asmaa answers you in the card's chat, and can change her recommendation"] },
  "Add a number from the Communication panel": { check: "added_maybe", steps: ["Makes a Maybe lead card for it", "Asmaa sorts it"] },
  "Reply from the Communication panel": { steps: ["Sends your message from Quo, or from Gmail for an email. The card doesn't move."] },
};

/**
 * A stage's rules as items, one per rule: what brings a lead in, what happens
 * while it's there, and what moves it on. What a manager clicks isn't a rule;
 * that's on the stage's Actions tab.
 */
export type StageRule = { ref: PlayRef; kind: "in" | "here" | "out"; to?: WorkflowStage };

const isRule = (ref: PlayRef) => !ref.startsWith("manager.");

export function stageRules(stage: WorkflowStage): StageRule[] {
  const play = STAGE_PLAY[stage];
  return [
    ...play.in.filter(isRule).map((ref): StageRule => ({ ref, kind: "in" })),
    ...play.here.filter(isRule).map((ref): StageRule => ({ ref, kind: "here" })),
    ...play.out.filter((item) => isRule(item.ref)).map((item): StageRule => ({ ref: item.ref, kind: "out", to: item.to })),
  ];
}

/** The stages a rule shows under. */
export const ruleStages = (ref: PlayRef): WorkflowStage[] =>
  (Object.keys(STAGE_PLAY) as WorkflowStage[]).filter((stage) => stageRules(stage).some((item) => item.ref === ref));

/** One rule in full: the event it belongs to, its own check, and the checks tried before it (the first that matches wins). */
export function ruleDetail(ref: PlayRef) {
  const [ruleId, checkId] = ref.split(".");
  const rule = flowRule(ruleId);
  const index = rule?.checks.findIndex((item) => item.id === checkId) ?? -1;
  if (!rule || index < 0) return null;
  return { rule, check: rule.checks[index], position: index + 1, total: rule.checks.length, earlier: rule.checks.slice(0, index) };
}

/** The columns each prompt is used in. */
export const promptStages = (step: WorkflowStep): WorkflowStage[] =>
  (Object.keys(STAGE_PLAY) as WorkflowStage[]).filter((stage) => STAGE_PLAY[stage].prompts.includes(step));

/**
 * What isn't a prompt: the parts of a read that are fixed in the app. No
 * instruction to Asmaa is in here; it's the form her answer comes back on and
 * the limits the app holds her to whatever the prompts say.
 */
export const BUILT_IN: { title: string; sub: string; rows: { name: string; text: string }[] }[] = [
  {
    title: "How a read is put together",
    sub: "The same for every prompt.",
    rows: [
      { name: "Instructions", text: "Asmaa, then the stage's prompt, then the General prompts that prompt uses. Only the current versions, word for word. Nothing is added." },
      { name: "What she's given", text: "The card as data: the conversation, their history, open times, labels. Listed under each prompt as \"She reads\"." },
      { name: "When", text: "A quiet minute after their last message. The reader runs every minute, three cards at a time." },
      { name: "Record", text: "Every read keeps the prompt versions it used, what she was given and her answer. Open any read from \"Her last reads\"." },
      {
        name: "Times in her text",
        text: "Worked out again from the calendars each time you open the card, never kept from when she wrote it. A time she offered stays if it's still open; otherwise the best open time now takes its place (same person and day first). Her words stay; only the time changes.",
      },
      { name: "Sending a reply", text: "Waiting on them goes on; Reply ready, Follow-up due and Needs attention come off. The follow-up is never sooner than the next weekday morning." },
      { name: "Text or email", text: "Her reply goes the way they last wrote: an email back to an email, a text back to a text (or whichever we have). \"Send as\" on the card switches it. She's told which, so she writes for it." },
      { name: "Email", text: "Emails go out from the company's Gmail (Settings › Messaging & reviews › Gmail). A reply joins their email thread; it shows in Gmail's Sent folder. Without Gmail connected, the email relay sends it." },
      { name: "Gmail sync", text: "Emails sent and received in Gmail show in the conversation, matched to the contact by email address. Newsletters and notifications from people we don't know are left out. An email from someone new makes a Maybe lead like a new number." },
      { name: "Their details", text: "A name, phone number or email she reads in their messages fills the blanks on their contact. It never changes what's already there." },
      {
        name: "Waiting for a reply",
        text: "Their last text, email, voicemail or missed call came after our last text or call. The card turns red, goes to the top of its column, and is listed at the top of the board. \"Ok\", \"thanks\", \"sounds good\" or an emoji on its own doesn't count. Closed cards don't count.",
      },
    ],
  },
  {
    title: "The form Sort answers on",
    sub: "She fills these fields. She can't answer outside them.",
    rows: [
      { name: "Verdict", text: "One of: lead, new project, unclear, existing work, not a lead, spam." },
      { name: "Summary and reason", text: "One line each, shown on the card." },
      { name: "Lead details", text: "Name, address, email, phone number and what they asked for, when the conversation says them." },
      { name: "Labels", text: "Labels to add (with why) and to remove." },
    ],
  },
  {
    title: "The form every other prompt answers on",
    sub: "She fills these fields. She can't answer outside them.",
    rows: [
      { name: "Recommendation", text: "One of: text, book, close, none." },
      { name: "Message", text: "The text to send, with slots for times." },
      { name: "Times", text: "Which open times to offer, or the one time to book. Only from the list she was given." },
      { name: "Close reason", text: "One of: not interested, outside area, not a lead." },
      { name: "Wanted days", text: "The days and part of day they asked for, so the next read gets times that fit." },
      { name: "Follow-up", text: "When to check in again if they don't answer." },
      { name: "Estimate booked?", text: "Whether she believes an estimate is already booked. The app checks it." },
      { name: "Summary, reason, lead details, labels", text: "As for Sort." },
      { name: "Chat answer", text: "Her reply when you chat with her about the card, and whether it changes the recommendation." },
    ],
  },
  {
    title: "Limits the app holds her to",
    sub: "These win over anything a prompt says.",
    rows: [
      { name: "Sending", text: "Nothing is sent without your click, except a kind of text you switched on. Only the first text and follow-ups can be switched." },
      { name: "On her own", text: "A text the checks changed, or a card flagged Needs attention, always waits for you." },
      { name: "Hours", text: "Customers are only texted 8 AM to 8 PM. Emails can go any time." },
      { name: "STOP", text: "Someone who texted STOP is never texted again." },
      { name: "Booking", text: "She never books. A time that's no longer open can't be approved. A booking needs the address too; until then she asks for it." },
      { name: "Maybe lead", text: "Anyone without a deal is a Maybe lead, never Cold or Warm. Deals are never made automatically: only Create lead, which needs their name and email (DripJobs needs an email). Booking also needs the address." },
      { name: "Follow-ups", text: "After the number of unanswered texts in Settings, the card closes with No reply." },
      { name: "Ignored numbers", text: "She never reads an ignored number, or a team member's phone." },
    ],
  },
];
