import { z } from "zod";

type WorkflowStage = "maybe" | "cold" | "warm" | "booked" | "proposal_sent" | "job_won" | "closed";
type WorkflowStep = "sort" | "first_text" | "maybe_reply" | "lead_replies" | "follow_up" | "after_call";
type WorkflowPromptKey = WorkflowStep | "asmaa" | "voice" | "company_facts" | "times" | "labels";
type WorkflowCloseReason = "no_reply" | "not_interested" | "outside_area" | "not_a_lead" | "spam" | "dealt_with";

/** The four editable stages in Appointment workflows › Flow. */
export const FLOW_STAGE_IDS = ["maybe", "cold", "warm", "booked"] as const;
export type FlowStageId = (typeof FLOW_STAGE_IDS)[number];

export const FLOW_ACTORS = ["you", "asmaa", "auto"] as const;
export type FlowActor = (typeof FLOW_ACTORS)[number];

export const FLOW_NODE_KINDS = ["trigger", "call", "text", "wait", "rule", "exit"] as const;
export type FlowNodeKind = (typeof FLOW_NODE_KINDS)[number];

export const FLOW_WAIT_MODES = ["minutes", "hours", "days", "next_day", "next_weekday", "customer_named"] as const;
export type FlowWaitMode = (typeof FLOW_WAIT_MODES)[number];

export const FlowPositionSchema = z.object({
  x: z.number(),
  y: z.number(),
});

export const FlowWaitConfigSchema = z.object({
  mode: z.enum(FLOW_WAIT_MODES),
  value: z.number().int().min(0).max(3650).optional(),
  weekdayHour: z.number().int().min(6).max(20).optional(),
  respectQuietHours: z.boolean().default(true),
});
export type FlowWaitConfig = z.infer<typeof FlowWaitConfigSchema>;

export const FlowPathOptionSchema = z.object({
  id: z.string().min(1).max(64),
  label: z.string().min(1).max(80),
  description: z.string().max(240).optional(),
  allowCustomerTime: z.boolean().optional(),
});
export type FlowPathOption = z.infer<typeof FlowPathOptionSchema>;

export const FlowMessageExampleSchema = z.object({
  id: z.string().min(1).max(64),
  /** When this example applies (e.g. "Missed call · first time"). */
  scenario: z.string().min(1).max(140),
  /** Recommended message wording for Asmaa to adapt from (not word-for-word). */
  text: z.string().min(1).max(600),
});
export type FlowMessageExample = z.infer<typeof FlowMessageExampleSchema>;

export const FlowNodeConfigSchema = z.object({
  /** Human-readable timing / trigger note shown in the inspector. */
  when: z.string().max(160).optional(),
  /** For `call` nodes: target response SLA in minutes. */
  slaMinutes: z.number().int().min(1).max(1440).optional(),
  /** For `text` or `rule` nodes run by Asmaa: linked Playbook prompt. */
  promptKey: z
    .enum(["sort", "first_text", "maybe_reply", "lead_replies", "follow_up", "after_call"])
    .optional(),
  /** For `text` nodes: whether Asmaa sends automatically without approval. */
  autoSend: z.boolean().optional(),
  /** For `text` nodes: example messages Asmaa uses as a soft guide (not strict copy-paste). */
  examples: z.array(FlowMessageExampleSchema).max(8).optional(),
  /** For `wait` nodes: deterministic wait calculation. */
  wait: FlowWaitConfigSchema.optional(),
  /** For `rule` nodes: whether paths are evaluated deterministically or chosen by Asmaa AI. */
  ruleMode: z.enum(["deterministic", "ai_router"]).optional(),
  /** Outgoing branches controlled by this rule or call node. */
  paths: z.array(FlowPathOptionSchema).optional(),
  /** For `exit` nodes: destination stage or close reason. */
  exitKind: z.enum(["stage", "close"]).optional(),
  targetStage: z.enum(["maybe", "cold", "warm", "booked", "proposal_sent", "job_won", "closed"]).optional(),
  closeReason: z.enum(["no_reply", "not_interested", "outside_area", "not_a_lead", "spam", "dealt_with"]).optional(),
  /** Optional short note shown inside the inspector. */
  note: z.string().max(300).optional(),
});
export type FlowNodeConfig = z.infer<typeof FlowNodeConfigSchema>;

export const FlowNodeSchema = z.object({
  id: z.string().min(1).max(64),
  kind: z.enum(FLOW_NODE_KINDS),
  label: z.string().min(1).max(100),
  actor: z.enum(FLOW_ACTORS),
  position: FlowPositionSchema,
  config: FlowNodeConfigSchema.default({}),
});
export type FlowNode = z.infer<typeof FlowNodeSchema>;

export const FlowEdgeSchema = z.object({
  id: z.string().min(1).max(96),
  source: z.string().min(1).max(64),
  target: z.string().min(1).max(64),
  /** Optional path id when leaving a rule or call node. */
  pathId: z.string().max(64).optional(),
  label: z.string().max(64).optional(),
});
export type FlowEdge = z.infer<typeof FlowEdgeSchema>;

export const FlowStageRuleSchema = z.object({
  id: z.string().min(1).max(64),
  when: z.string().min(1).max(160),
  then: z.string().min(1).max(160),
  trigger: z
    .enum([
      "any_reply",
      "estimate_booked",
      "quiet_hours",
      "ai_off",
      "old_message",
      "form_submitted",
      "proposal_or_job",
      "no_ai_timing",
      "default_follow_up",
      "custom",
    ])
    .default("custom"),
  targetStage: z.enum(["maybe", "cold", "warm", "booked", "proposal_sent", "job_won", "closed"]).optional(),
  targetNodeId: z.string().max(64).optional(),
  enabled: z.boolean().default(true),
});
export type FlowStageRule = z.infer<typeof FlowStageRuleSchema>;

export const FlowStageDefinitionSchema = z.object({
  id: z.enum(FLOW_STAGE_IDS),
  objective: z.string().min(1).max(180),
  stageRules: z.array(FlowStageRuleSchema),
  nodes: z.array(FlowNodeSchema).min(1),
  edges: z.array(FlowEdgeSchema),
});
export type FlowStageDefinition = z.infer<typeof FlowStageDefinitionSchema>;

export const WorkflowFlowGraphSchema = z.object({
  schemaVersion: z.literal(1),
  stages: z.object({
    maybe: FlowStageDefinitionSchema,
    cold: FlowStageDefinitionSchema,
    warm: FlowStageDefinitionSchema,
    booked: FlowStageDefinitionSchema,
  }),
});
export type WorkflowFlowGraph = z.infer<typeof WorkflowFlowGraphSchema>;

export type WorkflowFlowVersionSummary = {
  version: number;
  note: string | null;
  at: string;
  by: string | null;
};

export type WorkflowFlowRecord = {
  version: number;
  note: string | null;
  at: string | null;
  by: string | null;
  graph: WorkflowFlowGraph;
  versions: WorkflowFlowVersionSummary[];
};

export const ACTOR_LABEL: Record<FlowActor, string> = {
  you: "You",
  asmaa: "AI",
  auto: "Auto",
};

export const NODE_KIND_LABEL: Record<FlowNodeKind, string> = {
  trigger: "Entry",
  call: "Call",
  text: "Text / Prompt",
  wait: "Wait",
  rule: "Rule (If → Then)",
  exit: "Move / Close",
};

export const STAGE_DISPLAY: Record<FlowStageId, { name: string; dot: string }> = {
  maybe: { name: "Maybe lead", dot: "#6a3fd0" },
  cold: { name: "Cold leads", dot: "#1f56d6" },
  warm: { name: "Warm leads", dot: "#b4540b" },
  booked: { name: "Booked", dot: "#8a6200" },
};

/** Default 4-stage flow matching ServiceFlow's live behavior and absorbing all Playbook rules. */
export const DEFAULT_WORKFLOW_FLOW: WorkflowFlowGraph = {
  schemaVersion: 1,
  stages: {
    maybe: {
      id: "maybe",
      objective: "Sort real leads from non-leads without creating duplicate deals",
      stageRules: [
        {
          id: "maybe_ai_off",
          when: "Team number or AI-off list",
          then: "Communication panel only — no card, Asmaa never reads",
          trigger: "ai_off",
          enabled: true,
        },
        {
          id: "maybe_form_joins",
          when: "They submit a website form",
          then: "Attach deal & move to Warm leads",
          trigger: "form_submitted",
          targetStage: "warm",
          enabled: true,
        },
        {
          id: "maybe_old",
          when: "Message older than 2 days (import)",
          then: "Ignore",
          trigger: "old_message",
          enabled: true,
        },
        {
          id: "maybe_outbound_voicemail",
          when: "Outbound call hits voicemail or Asmaa waits without texting",
          then: "Keep on Wait 1 day → Daily follow-up loop instead of stopping",
          trigger: "custom",
          enabled: true,
        },
        {
          id: "maybe_default_fu",
          when: "Manual text with no next Wait",
          then: "Wait 1 day → Daily follow-up (never leave a Maybe lead stranded)",
          trigger: "default_follow_up",
          targetNodeId: "maybe_wait_daily",
          enabled: true,
        },
      ],
      nodes: [
        {
          id: "maybe_entry",
          kind: "trigger",
          label: "Unknown text, call, voicemail, or email",
          actor: "auto",
          position: { x: 320, y: 20 },
          config: { when: "Waits 1 quiet minute after their last message so Asmaa reads the full thought" },
        },
        {
          id: "maybe_sort",
          kind: "rule",
          label: "Sort message",
          actor: "asmaa",
          position: { x: 350, y: 125 },
          config: {
            when: "On arrival and on every reply while still a Maybe lead",
            ruleMode: "ai_router",
            promptKey: "sort",
            paths: [
              { id: "confirmed_deal", label: "Lead (has deal)", description: "Real lead with an existing deal" },
              { id: "confirmed_no_deal", label: "Lead (no deal)", description: "Real lead — needs you to create deal" },
              { id: "not_a_lead", label: "Not a lead / Spam", description: "Only when clearly spam, wrong number, supplier, or applicant" },
              { id: "unclear", label: "Not sure yet", description: "Default when ambiguous — ask how we can help" },
            ],
          },
        },
        {
          id: "maybe_exit_warm",
          kind: "exit",
          label: "Move to Warm leads",
          actor: "auto",
          position: { x: 110, y: 500 },
          config: { exitKind: "stage", targetStage: "warm" },
        },
        {
          id: "maybe_reply_lead",
          kind: "text",
          label: "Reply to maybe lead",
          actor: "asmaa",
          position: { x: 210, y: 270 },
          config: {
            when: "After Sort confirms it's a lead (no deal yet)",
            promptKey: "maybe_reply",
            autoSend: false,
            note: "Warmly connects and only asks for name & street address with context once they're actively engaged. If we only caught them briefly (e.g. in a meeting or left a voicemail), offers an easy text or callback instead of pushing for an address.",
            examples: [
              {
                id: "m_lead_missing",
                scenario: "Actively texted about painting · missing name & address",
                text: "Heyy! This is Asmaa from Acme Services, we'd love to help with that! If you'd like us to come by for a free estimate, could I grab your name and street address? 🙂",
              },
              {
                id: "m_lead_addr",
                scenario: "Already gave name & chatted · missing street address",
                text: "Heyy Sarah! This is Asmaa from Acme Services, we'd love to come by for a free estimate! Would you be able to share your street address so we can look at times near you? 🙂",
              },
              {
                id: "m_lead_busy_call",
                scenario: "Caught them busy on a call / left voicemail · no address yet",
                text: "Heyy! This is Asmaa from Acme Services, sorry we missed each other on the phone! If texting is easier, would you like to set up a free estimate for your painting project, or let me know a good time to call? 🙂",
              },
            ],
          },
        },
        {
          id: "maybe_confirm_deal",
          kind: "call",
          label: "Create lead on card",
          actor: "you",
          position: { x: 210, y: 385 },
          config: {
            when: "Once they share their name & project details",
            note: "Click Create lead on the card to create the deal and move them to Warm leads so Asmaa can offer estimate times.",
          },
        },
        {
          id: "maybe_exit_closed",
          kind: "exit",
          label: "Close: Not a lead",
          actor: "auto",
          position: { x: 470, y: 270 },
          config: { exitKind: "close", closeReason: "not_a_lead" },
        },
        {
          id: "maybe_reply_unclear",
          kind: "text",
          label: "Clarifying text",
          actor: "asmaa",
          position: { x: 700, y: 270 },
          config: {
            when: "When Sort is not sure if they want a quote",
            promptKey: "maybe_reply",
            autoSend: false,
            note: "Sends one warm intro asking how we can help; any reply loops back to Sort message. Never sends 'sorry we missed your call' twice in a row.",
            examples: [
              {
                id: "m_unclear_missed",
                scenario: "Missed call with no voicemail (first time)",
                text: "Heyy! This is Asmaa from Acme Services, sorry we missed your call! How can I help you today? 🙂",
              },
              {
                id: "m_unclear_text",
                scenario: "Short or vague text ('Hi', 'Are you open?')",
                text: "Heyy! This is Asmaa from Acme Services 🙂 How can we help you today?",
              },
            ],
          },
        },
        {
          id: "maybe_wait_daily",
          kind: "wait",
          label: "Wait 1 day",
          actor: "auto",
          position: { x: 700, y: 385 },
          config: {
            when: "Daily loop until they reply, snooze, or you close the lead",
            wait: { mode: "days", value: 1, respectQuietHours: true },
          },
        },
        {
          id: "maybe_fu_daily",
          kind: "text",
          label: "Daily follow-up",
          actor: "asmaa",
          position: { x: 700, y: 495 },
          config: {
            when: "Unlimited daily check-in until they reply or you close the lead",
            promptKey: "follow_up",
            autoSend: false,
            note: "Repeats daily until they reply (which loops back to Sort message), you snooze, or you close the card.",
            examples: [
              {
                id: "m_daily_fu",
                scenario: "No reply to clarifying text",
                text: "Heyy! Just checking back in — did you need a hand with a painting project? Happy to help whenever works 🙂",
              },
            ],
          },
        },
      ],
      edges: [
        { id: "e_m1", source: "maybe_entry", target: "maybe_sort" },
        { id: "e_m2", source: "maybe_sort", target: "maybe_exit_warm", pathId: "confirmed_deal", label: "Lead (has deal)" },
        { id: "e_m3", source: "maybe_sort", target: "maybe_reply_lead", pathId: "confirmed_no_deal", label: "Lead (no deal)" },
        { id: "e_m4", source: "maybe_reply_lead", target: "maybe_confirm_deal", pathId: "replied", label: "They share details" },
        { id: "e_m4b", source: "maybe_reply_lead", target: "maybe_wait_daily", pathId: "no_reply", label: "No reply" },
        { id: "e_m9", source: "maybe_confirm_deal", target: "maybe_exit_warm", label: "Deal created" },
        { id: "e_m6", source: "maybe_sort", target: "maybe_exit_closed", pathId: "not_a_lead", label: "Not a lead" },
        { id: "e_m5", source: "maybe_sort", target: "maybe_reply_unclear", pathId: "unclear", label: "Not sure yet" },
        { id: "e_m8", source: "maybe_reply_unclear", target: "maybe_wait_daily", pathId: "no_reply", label: "No reply" },
        { id: "e_m7", source: "maybe_reply_unclear", target: "maybe_sort", pathId: "replied", label: "They reply" },
        { id: "e_m10", source: "maybe_wait_daily", target: "maybe_fu_daily" },
        { id: "e_m11", source: "maybe_fu_daily", target: "maybe_wait_daily", label: "Repeat daily" },
      ],
    },

    cold: {
      id: "cold",
      objective: "Get any reply by text and move them to Warm leads",
      stageRules: [
        {
          id: "cold_any_reply",
          when: "Any reply at any step",
          then: "Cancel wait & move to Warm leads",
          trigger: "any_reply",
          targetStage: "warm",
          enabled: true,
        },
        {
          id: "cold_quiet_hours",
          when: "Outside operating hours (6 PM–8 AM)",
          then: "Snap follow-ups to 8:00 AM next morning",
          trigger: "quiet_hours",
          enabled: true,
        },
        {
          id: "cold_booked",
          when: "Estimate booked on calendar",
          then: "Move to Booked",
          trigger: "estimate_booked",
          targetStage: "booked",
          enabled: true,
        },
        {
          id: "cold_default_fu",
          when: "Manual text with no next Wait",
          then: "Wait 1 day (8 AM–6 PM) → Next follow-up",
          trigger: "default_follow_up",
          targetNodeId: "cold_wait_3",
          enabled: true,
        },
      ],
      nodes: [
        {
          id: "cold_entry",
          kind: "trigger",
          label: "New Cold Lead",
          actor: "auto",
          position: { x: 320, y: 20 },
          config: { when: "Website form, ad lead, or manual deal" },
        },
        {
          id: "cold_arrival_window",
          kind: "rule",
          label: "Operating hours (8 AM–6 PM)",
          actor: "auto",
          position: { x: 320, y: 120 },
          config: {
            when: "Checks local time when lead arrives",
            ruleMode: "deterministic",
            paths: [
              { id: "in_hours", label: "8 AM–6 PM", description: "Send first text right away" },
              { id: "after_hours", label: "After hours (6 PM–8 AM)", description: "Wait until 8:00 AM next morning" },
            ],
          },
        },
        {
          id: "cold_wait_ah_am",
          kind: "wait",
          label: "Wait until 8:00 a.m.",
          actor: "auto",
          position: { x: 80, y: 240 },
          config: {
            when: "Lead arrived outside 8 AM–6 PM",
            wait: { mode: "next_day", weekdayHour: 8, respectQuietHours: true },
          },
        },
        {
          id: "cold_text_1",
          kind: "text",
          label: "First text",
          actor: "asmaa",
          position: { x: 320, y: 350 },
          config: {
            when: "Right away during 8 AM–6 PM (or 8:00 AM next morning)",
            promptKey: "first_text",
            autoSend: true,
            note: "Thanks the lead by first name and offers the closest open day for a free estimate (or asks warmly for their street address if missing).",
            examples: [
              {
                id: "c1_addr",
                scenario: "Has address · new lead",
                text: "Heyy Sarah! This is Asmaa from Acme Services, thanks so much for reaching out! Would {{t1:day}} work for a free estimate? 🙂",
              },
              {
                id: "c1_details",
                scenario: "Already described project + has address",
                text: "Heyy Sarah! This is Asmaa from Acme Services, thanks for reaching out about your kitchen and hallway! Would {{t1:day}} work for a free estimate? 🙂",
              },
              {
                id: "c1_no_addr",
                scenario: "Form has no street address yet",
                text: "Heyy Sarah! This is Asmaa from Acme Services, thanks so much for reaching out! I'd love to come by for a free estimate, would you be able to share your street address? 🙂",
              },
            ],
          },
        },
        {
          id: "cold_wait_1",
          kind: "wait",
          label: "Wait 3 hours",
          actor: "auto",
          position: { x: 320, y: 460 },
          config: {
            when: "Same day (snaps to tomorrow 8:00 AM if past 6:00 PM)",
            wait: { mode: "hours", value: 3, respectQuietHours: true },
          },
        },
        {
          id: "cold_text_2",
          kind: "text",
          label: "Day 1 follow-up",
          actor: "asmaa",
          position: { x: 320, y: 570 },
          config: {
            when: "Second text on Day 1 (3 hours later within 8 AM–6 PM)",
            promptKey: "follow_up",
            autoSend: true,
            note: "Light second check-in on Day 1.",
            examples: [
              {
                id: "c2_day1",
                scenario: "2nd text on Day 1",
                text: "Heyy Sarah! Just bumping this in case today got busy — would {{t1:day}} work for a quick free estimate? 🙂",
              },
            ],
          },
        },
        {
          id: "cold_wait_2",
          kind: "wait",
          label: "Next morning · 8:00 a.m.",
          actor: "auto",
          position: { x: 320, y: 680 },
          config: {
            when: "After Day 1 texts",
            wait: { mode: "next_day", weekdayHour: 8, respectQuietHours: true },
          },
        },
        {
          id: "cold_text_3",
          kind: "text",
          label: "Day 2 follow-up",
          actor: "asmaa",
          position: { x: 320, y: 790 },
          config: {
            when: "Day 2 text (1 of 4 daily follow-ups)",
            promptKey: "follow_up",
            autoSend: true,
            examples: [
              {
                id: "c3_day2",
                scenario: "Day 2 check-in",
                text: "Heyy Sarah! Just following up from yesterday — would {{t1:day}} work to swing by for a free estimate? 🙂",
              },
            ],
          },
        },
        {
          id: "cold_wait_3",
          kind: "wait",
          label: "Wait 1 day",
          actor: "auto",
          position: { x: 320, y: 900 },
          config: {
            when: "1 day later within 8 AM–6 PM (snaps to 8:00 AM if sent near close)",
            wait: { mode: "days", value: 1, respectQuietHours: true },
          },
        },
        {
          id: "cold_text_4",
          kind: "text",
          label: "Day 3 follow-up",
          actor: "asmaa",
          position: { x: 320, y: 1010 },
          config: {
            when: "Day 3 text (2 of 4 daily follow-ups)",
            promptKey: "follow_up",
            autoSend: true,
            examples: [
              {
                id: "c4_day3",
                scenario: "Day 3 check-in",
                text: "Heyy Sarah! Still happy to work around your schedule for a free estimate — just let me know what day looks best 🙂",
              },
            ],
          },
        },
        {
          id: "cold_wait_4",
          kind: "wait",
          label: "Wait 1 day",
          actor: "auto",
          position: { x: 320, y: 1120 },
          config: {
            when: "1 day later within 8 AM–6 PM",
            wait: { mode: "days", value: 1, respectQuietHours: true },
          },
        },
        {
          id: "cold_text_5",
          kind: "text",
          label: "Day 4 follow-up",
          actor: "asmaa",
          position: { x: 320, y: 1230 },
          config: {
            when: "Day 4 text (3 of 4 daily follow-ups)",
            promptKey: "follow_up",
            autoSend: true,
            examples: [
              {
                id: "c5_day4",
                scenario: "Day 4 check-in",
                text: "Heyy Sarah! Checking in quickly on your painting project — happy to pop by whenever is easiest for you 🙂",
              },
            ],
          },
        },
        {
          id: "cold_wait_5",
          kind: "wait",
          label: "Wait 1 day",
          actor: "auto",
          position: { x: 320, y: 1340 },
          config: {
            when: "1 day later within 8 AM–6 PM",
            wait: { mode: "days", value: 1, respectQuietHours: true },
          },
        },
        {
          id: "cold_text_6",
          kind: "text",
          label: "Day 5 follow-up",
          actor: "asmaa",
          position: { x: 320, y: 1450 },
          config: {
            when: "Day 5 text (4 of 4 daily follow-ups)",
            promptKey: "follow_up",
            autoSend: true,
            examples: [
              {
                id: "c6_day5",
                scenario: "Day 5 check-in",
                text: "Heyy Sarah! Just wanted to check in again — let me know if you'd still like a free estimate this week 🙂",
              },
            ],
          },
        },
        {
          id: "cold_wait_close",
          kind: "wait",
          label: "Wait 1 day",
          actor: "auto",
          position: { x: 320, y: 1560 },
          config: {
            when: "Final 1-day wait before suggesting close",
            wait: { mode: "days", value: 1, respectQuietHours: true },
          },
        },
        {
          id: "cold_suggest_close",
          kind: "text",
          label: "Suggest closing",
          actor: "asmaa",
          position: { x: 320, y: 1670 },
          config: {
            when: "No reply after Day 1 + 4 daily texts — lights up card for one-click close approval",
            promptKey: "follow_up",
            autoSend: false,
            note: "Suggests closing the lead (never auto-closes silently). If you choose to text again instead of closing, it waits 1 day and asks again.",
          },
        },
      ],
      edges: [
        { id: "e_c0", source: "cold_entry", target: "cold_arrival_window" },
        { id: "e_c_in", source: "cold_arrival_window", target: "cold_text_1", pathId: "in_hours", label: "8 AM–6 PM" },
        { id: "e_c_ah", source: "cold_arrival_window", target: "cold_wait_ah_am", pathId: "after_hours", label: "After hours" },
        { id: "e_c_ah_t1", source: "cold_wait_ah_am", target: "cold_text_1" },
        { id: "e_c1", source: "cold_text_1", target: "cold_wait_1" },
        { id: "e_c2", source: "cold_wait_1", target: "cold_text_2" },
        { id: "e_c3", source: "cold_text_2", target: "cold_wait_2" },
        { id: "e_c4", source: "cold_wait_2", target: "cold_text_3" },
        { id: "e_c5", source: "cold_text_3", target: "cold_wait_3" },
        { id: "e_c6", source: "cold_wait_3", target: "cold_text_4" },
        { id: "e_c7", source: "cold_text_4", target: "cold_wait_4" },
        { id: "e_c8", source: "cold_wait_4", target: "cold_text_5" },
        { id: "e_c9", source: "cold_text_5", target: "cold_wait_5" },
        { id: "e_c10", source: "cold_wait_5", target: "cold_text_6" },
        { id: "e_c11", source: "cold_text_6", target: "cold_wait_close" },
        { id: "e_c12", source: "cold_wait_close", target: "cold_suggest_close" },
        { id: "e_c13", source: "cold_suggest_close", target: "cold_wait_close", label: "If kept open" },
      ],
    },

    warm: {
      id: "warm",
      objective: "Get an estimate booked",
      stageRules: [
        {
          id: "warm_no_ai_timing",
          when: "AI picks a path",
          then: "Flow controls waits — AI never invents timing unless customer names a date",
          trigger: "no_ai_timing",
          enabled: true,
        },
        {
          id: "warm_booked",
          when: "Estimate booked (ServiceFlow or DripJobs)",
          then: "Move to Booked",
          trigger: "estimate_booked",
          targetStage: "booked",
          enabled: true,
        },
        {
          id: "warm_quiet_hours",
          when: "Outside operating hours (6 PM–8 AM)",
          then: "Snap follow-ups to 8:00 AM next morning",
          trigger: "quiet_hours",
          enabled: true,
        },
        {
          id: "warm_default_fu",
          when: "Manual text with no next Wait",
          then: "Wait 1 day → Daily follow-up (never leave a Warm lead stranded)",
          trigger: "default_follow_up",
          targetNodeId: "warm_wait_daily",
          enabled: true,
        },
      ],
      nodes: [
        {
          id: "warm_entry",
          kind: "trigger",
          label: "Lead replies",
          actor: "auto",
          position: { x: 640, y: 20 },
          config: { when: "Waits 1 quiet minute after their last message; also triggered after an answered call" },
        },
        {
          id: "warm_router",
          kind: "rule",
          label: "Classify reply & pick path",
          actor: "asmaa",
          position: { x: 600, y: 125 },
          config: {
            when: "Every inbound reply in Warm leads",
            ruleMode: "ai_router",
            promptKey: "lead_replies",
            paths: [
              { id: "agreed_time", label: "Agreed to a time", description: "Customer confirmed an exact estimate slot", allowCustomerTime: true },
              { id: "open_day", label: "Open to a day", description: "Customer named a day or general availability" },
              { id: "address_missing", label: "Address missing", description: "Need service address before offering times" },
              { id: "asked_question", label: "Asked a question", description: "Answer using Company facts" },
              { id: "will_send_photos", label: "Will send photos", description: "Customer said they'll text photos" },
              { id: "reach_out_later", label: "Reach out later", description: "Customer asked to follow up on a future date", allowCustomerTime: true },
              { id: "needs_person", label: "Needs a person", description: "Escalate to manager / salesperson" },
              { id: "not_interested", label: "Not interested", description: "Customer declined or went elsewhere" },
            ],
          },
        },
        {
          id: "warm_book",
          kind: "exit",
          label: "Book estimate → Booked",
          actor: "auto",
          position: { x: 0, y: 290 },
          config: { exitKind: "stage", targetStage: "booked", when: "Books the confirmed calendar slot" },
        },
        {
          id: "warm_offer_times",
          kind: "text",
          label: "Offer 2 times",
          actor: "asmaa",
          position: { x: 200, y: 290 },
          config: {
            when: "When customer is open to a day",
            promptKey: "lead_replies",
            autoSend: false,
            examples: [
              {
                id: "w_offer_one",
                scenario: "They said a day works · confirm exact time + street",
                text: "Perfect! How about {{t1:time}} at 1246 Kitchener Ave? 🙂",
              },
              {
                id: "w_offer_two",
                scenario: "They asked for options",
                text: "Would {{t1}} or {{t2}} work for you for a free estimate? 🙂",
              },
            ],
          },
        },
        {
          id: "warm_wait_day",
          kind: "wait",
          label: "Wait 24 hours",
          actor: "auto",
          position: { x: 200, y: 405 },
          config: { wait: { mode: "hours", value: 24, respectQuietHours: true } },
        },
        {
          id: "warm_nudge_day",
          kind: "text",
          label: "Time follow-up",
          actor: "asmaa",
          position: { x: 200, y: 515 },
          config: {
            when: "If no reply after 24h",
            promptKey: "follow_up",
            autoSend: false,
            examples: [
              {
                id: "w_nudge_time",
                scenario: "No reply after offering a day/time",
                text: "Heyy Sarah! Just wanted to check back in, would you have some availability on {{t1:day}} for a free estimate? 🙂",
              },
            ],
          },
        },
        {
          id: "warm_ask_address",
          kind: "text",
          label: "Ask for address",
          actor: "asmaa",
          position: { x: 440, y: 290 },
          config: {
            when: "Before checking drive times",
            promptKey: "lead_replies",
            autoSend: true,
            examples: [
              {
                id: "w_addr",
                scenario: "We don't have their street address yet",
                text: "We'd love to come by for a free estimate! Could you share the street address of the place you'd like painted? 🙂",
              },
            ],
          },
        },
        {
          id: "warm_wait_addr",
          kind: "wait",
          label: "Wait 24 hours",
          actor: "auto",
          position: { x: 440, y: 405 },
          config: { wait: { mode: "hours", value: 24, respectQuietHours: true } },
        },
        {
          id: "warm_nudge_addr",
          kind: "text",
          label: "Address follow-up",
          actor: "asmaa",
          position: { x: 440, y: 515 },
          config: {
            when: "If address hasn't arrived after 24h",
            promptKey: "follow_up",
            autoSend: false,
            examples: [
              {
                id: "w_nudge_addr",
                scenario: "No reply after asking for street address",
                text: "Heyy Sarah! Just wanted to check back in, we'd love to come by for a free estimate whenever works! Would you be able to share your street address so we can check times near you? 🙂",
              },
            ],
          },
        },
        {
          id: "warm_answer_q",
          kind: "text",
          label: "Answer from facts",
          actor: "asmaa",
          position: { x: 680, y: 290 },
          config: {
            when: "Uses Playbook › Company facts",
            promptKey: "lead_replies",
            autoSend: false,
            examples: [
              {
                id: "w_price",
                scenario: "Asked how much it costs / rough estimate",
                text: "Every job is a little different, so we give you an exact price after a free estimate! Would you have some availability on {{t1:day}}? 🙂",
              },
            ],
          },
        },
        {
          id: "warm_wait_q",
          kind: "wait",
          label: "Wait 24 hours",
          actor: "auto",
          position: { x: 680, y: 405 },
          config: { wait: { mode: "hours", value: 24, respectQuietHours: true } },
        },
        {
          id: "warm_nudge_q",
          kind: "text",
          label: "Question follow-up",
          actor: "asmaa",
          position: { x: 680, y: 515 },
          config: {
            when: "If no reply 24h after answering their question",
            promptKey: "follow_up",
            autoSend: false,
            examples: [
              {
                id: "w_nudge_q",
                scenario: "No reply after answering a question",
                text: "Heyy Sarah! Just checking back in to see if you had any other questions or wanted to grab a quick free estimate on {{t1:day}} 🙂",
              },
            ],
          },
        },
        {
          id: "warm_wait_photos",
          kind: "wait",
          label: "Wait 48 hours",
          actor: "auto",
          position: { x: 920, y: 290 },
          config: { wait: { mode: "hours", value: 48, respectQuietHours: true } },
        },
        {
          id: "warm_photo_nudge",
          kind: "text",
          label: "Photo nudge",
          actor: "asmaa",
          position: { x: 920, y: 405 },
          config: {
            when: "If photos haven't arrived",
            promptKey: "follow_up",
            autoSend: false,
            examples: [
              {
                id: "w_photo",
                scenario: "They said they'd send photos",
                text: "Heyy Mark! Just wanted to check in on those photos whenever you get a chance 🙂",
              },
            ],
          },
        },
        {
          id: "warm_snooze",
          kind: "wait",
          label: "Snooze to customer date",
          actor: "auto",
          position: { x: 1160, y: 290 },
          config: {
            when: "Uses the exact date/time the customer asked for",
            wait: { mode: "customer_named", respectQuietHours: true },
          },
        },
        {
          id: "warm_snooze_checkin",
          kind: "text",
          label: "Check-in text",
          actor: "asmaa",
          position: { x: 1160, y: 405 },
          config: {
            when: "When the customer's requested date arrives",
            promptKey: "follow_up",
            autoSend: false,
            examples: [
              {
                id: "w_snooze_checkin",
                scenario: "Checking back in on the date they named",
                text: "Heyy Sarah! Just checking back in like we talked about — would {{t1:day}} work to swing by for a free estimate? 🙂",
              },
            ],
          },
        },
        {
          id: "warm_wait_daily",
          kind: "wait",
          label: "Wait 1 day",
          actor: "auto",
          position: { x: 680, y: 650 },
          config: {
            when: "Daily follow-up loop until they reply, book, snooze, or you close the lead",
            wait: { mode: "days", value: 1, respectQuietHours: true },
          },
        },
        {
          id: "warm_fu_daily",
          kind: "text",
          label: "Daily follow-up",
          actor: "asmaa",
          position: { x: 680, y: 765 },
          config: {
            when: "Unlimited daily check-in until they reply or you close the lead",
            promptKey: "follow_up",
            autoSend: false,
            note: "Repeats daily with no auto-close — pauses if snoozed, stops when they reply, book, or you manually close.",
            examples: [
              {
                id: "w_fu_daily",
                scenario: "Daily warm follow-up after no reply",
                text: "Heyy Sarah! Just checking back in — still happy to swing by for a quick free estimate whenever works best for you 🙂",
              },
            ],
          },
        },
        {
          id: "warm_handoff",
          kind: "call",
          label: "Notify & assign to you",
          actor: "you",
          position: { x: 1400, y: 290 },
          config: { when: "Flags card for human follow-up; Asmaa pauses" },
        },
        {
          id: "warm_close_lost",
          kind: "exit",
          label: "Close: Not interested",
          actor: "auto",
          position: { x: 1620, y: 290 },
          config: { exitKind: "close", closeReason: "not_interested" },
        },
      ],
      edges: [
        { id: "e_w0", source: "warm_entry", target: "warm_router" },
        { id: "e_w1", source: "warm_router", target: "warm_book", pathId: "agreed_time", label: "Agreed to a time" },
        { id: "e_w2", source: "warm_router", target: "warm_offer_times", pathId: "open_day", label: "Open to a day" },
        { id: "e_w2b", source: "warm_offer_times", target: "warm_wait_day" },
        { id: "e_w2c", source: "warm_wait_day", target: "warm_nudge_day" },
        { id: "e_w2d", source: "warm_nudge_day", target: "warm_wait_daily" },
        { id: "e_w3", source: "warm_router", target: "warm_ask_address", pathId: "address_missing", label: "Address missing" },
        { id: "e_w3b", source: "warm_ask_address", target: "warm_wait_addr" },
        { id: "e_w3c", source: "warm_wait_addr", target: "warm_nudge_addr" },
        { id: "e_w3d", source: "warm_nudge_addr", target: "warm_wait_daily" },
        { id: "e_w4", source: "warm_router", target: "warm_answer_q", pathId: "asked_question", label: "Asked a question" },
        { id: "e_w4b", source: "warm_answer_q", target: "warm_wait_q" },
        { id: "e_w4c", source: "warm_wait_q", target: "warm_nudge_q" },
        { id: "e_w4d", source: "warm_nudge_q", target: "warm_wait_daily" },
        { id: "e_w5", source: "warm_router", target: "warm_wait_photos", pathId: "will_send_photos", label: "Will send photos" },
        { id: "e_w5b", source: "warm_wait_photos", target: "warm_photo_nudge" },
        { id: "e_w5c", source: "warm_photo_nudge", target: "warm_wait_daily" },
        { id: "e_w6", source: "warm_router", target: "warm_snooze", pathId: "reach_out_later", label: "Reach out later" },
        { id: "e_w6b", source: "warm_snooze", target: "warm_snooze_checkin" },
        { id: "e_w6c", source: "warm_snooze_checkin", target: "warm_wait_daily" },
        { id: "e_w_daily", source: "warm_wait_daily", target: "warm_fu_daily" },
        { id: "e_w_daily_loop", source: "warm_fu_daily", target: "warm_wait_daily", label: "Repeat daily" },
        { id: "e_w7", source: "warm_router", target: "warm_handoff", pathId: "needs_person", label: "Needs a person" },
        { id: "e_w8", source: "warm_router", target: "warm_close_lost", pathId: "not_interested", label: "Not interested" },
      ],
    },

    booked: {
      id: "booked",
      objective: "Confirm the estimate visit and hand off to Sales",
      stageRules: [
        {
          id: "booked_sales_move",
          when: "Proposal sent or Job won in Sales",
          then: "Move card automatically (Proposal sent / Job won)",
          trigger: "proposal_or_job",
          targetStage: "proposal_sent",
          enabled: true,
        },
        {
          id: "booked_new_msg",
          when: "Booked customer texts about a new project",
          then: "Keep in Communication panel; Asmaa sorts if it's a separate job",
          trigger: "custom",
          enabled: true,
        },
      ],
      nodes: [
        {
          id: "booked_entry",
          kind: "trigger",
          label: "Estimate booked",
          actor: "auto",
          position: { x: 260, y: 20 },
          config: { when: "ServiceFlow booking or DripJobs calendar event" },
        },
        {
          id: "booked_confirm",
          kind: "text",
          label: "Confirmation text",
          actor: "asmaa",
          position: { x: 260, y: 130 },
          config: {
            when: "Immediately when estimate is confirmed",
            promptKey: "lead_replies",
            autoSend: true,
            examples: [
              {
                id: "b_confirm",
                scenario: "Estimate booked on the calendar",
                text: "Awesome, you're all set for {{t1}}! See you then 🙂",
              },
            ],
          },
        },
        {
          id: "booked_wait_visit",
          kind: "wait",
          label: "Wait until day before visit",
          actor: "auto",
          position: { x: 260, y: 250 },
          config: { wait: { mode: "days", value: 1, respectQuietHours: true } },
        },
        {
          id: "booked_visit",
          kind: "call",
          label: "On-site estimate visit",
          actor: "you",
          position: { x: 260, y: 370 },
          config: { when: "Salesperson completes visit and sends proposal" },
        },
        {
          id: "booked_exit_proposal",
          kind: "exit",
          label: "Move to Proposal sent",
          actor: "auto",
          position: { x: 260, y: 490 },
          config: { exitKind: "stage", targetStage: "proposal_sent" },
        },
      ],
      edges: [
        { id: "e_b1", source: "booked_entry", target: "booked_confirm" },
        { id: "e_b2", source: "booked_confirm", target: "booked_wait_visit" },
        { id: "e_b3", source: "booked_wait_visit", target: "booked_visit" },
        { id: "e_b4", source: "booked_visit", target: "booked_exit_proposal" },
      ],
    },
  },
};

/** Clean top-to-bottom + side-by-side layout for a stage (used by Auto-arrange). */
export function autoLayoutStage(stage: FlowStageDefinition): FlowStageDefinition {
  const byId = new Map(stage.nodes.map((node) => [node.id, node]));
  const incoming = new Map<string, number>();
  const children = new Map<string, string[]>();
  for (const node of stage.nodes) {
    incoming.set(node.id, 0);
    children.set(node.id, []);
  }
  for (const edge of stage.edges) {
    if (!byId.has(edge.source) || !byId.has(edge.target)) continue;
    incoming.set(edge.target, (incoming.get(edge.target) ?? 0) + 1);
    children.get(edge.source)!.push(edge.target);
  }

  // Detect cycle back-edges via DFS from trigger / root nodes so loops
  // (e.g. Maybe lead: Clarifying text -> Sort message) don't push targets down.
  const roots = stage.nodes
    .filter((node) => node.kind === "trigger" || (incoming.get(node.id) ?? 0) === 0)
    .map((node) => node.id);
  if (!roots.length && stage.nodes.length) roots.push(stage.nodes[0].id);

  const visited = new Set<string>();
  const onStack = new Set<string>();
  const backEdges = new Set<string>();
  const dfs = (id: string) => {
    visited.add(id);
    onStack.add(id);
    for (const next of children.get(id) ?? []) {
      if (onStack.has(next)) {
        backEdges.add(`${id}->${next}`);
      } else if (!visited.has(next)) {
        dfs(next);
      }
    }
    onStack.delete(id);
  };
  for (const root of roots) {
    if (!visited.has(root)) dfs(root);
  }
  for (const node of stage.nodes) {
    if (!visited.has(node.id)) dfs(node.id);
  }

  // BFS depth layering over DAG edges only
  const depth = new Map<string, number>();
  const queue: string[] = [];
  for (const root of roots) {
    depth.set(root, 0);
    queue.push(root);
  }
  while (queue.length) {
    const id = queue.shift()!;
    const d = depth.get(id) ?? 0;
    for (const next of children.get(id) ?? []) {
      if (backEdges.has(`${id}->${next}`)) continue;
      const prev = depth.get(next);
      if (prev === undefined || d + 1 > prev) {
        if (d + 1 <= stage.nodes.length) {
          depth.set(next, d + 1);
          queue.push(next);
        }
      }
    }
  }
  for (const node of stage.nodes) {
    if (!depth.has(node.id)) depth.set(node.id, 0);
  }

  const layers = new Map<number, FlowNode[]>();
  for (const node of stage.nodes) {
    const d = depth.get(node.id) ?? 0;
    layers.set(d, [...(layers.get(d) ?? []), node]);
  }

  const COL_GAP = 240;
  const ROW_GAP = 128;
  const maxCols = Math.max(1, ...[...layers.values()].map((list) => list.length));
  const totalWidth = (maxCols - 1) * COL_GAP;

  const nextPos = new Map<string, { x: number; y: number }>();
  for (const [layerIdx, nodes] of [...layers.entries()].sort((a, b) => a[0] - b[0])) {
    const layerWidth = (nodes.length - 1) * COL_GAP;
    const startX = Math.round((totalWidth - layerWidth) / 2) + 40;
    nodes.forEach((node, idx) => {
      nextPos.set(node.id, { x: startX + idx * COL_GAP, y: 24 + layerIdx * ROW_GAP });
    });
  }

  return {
    ...stage,
    nodes: stage.nodes.map((node) => ({
      ...node,
      position: nextPos.get(node.id) ?? node.position,
    })),
  };
}

/** Extract prompt auto-send steps & Cold max-texts count from the flow graph. */
export function deriveFlowExecutionSettings(graph: WorkflowFlowGraph): {
  autoSteps: WorkflowStep[];
  coldTextCount: number;
  promptStageMap: Partial<Record<WorkflowPromptKey, FlowStageId[]>>;
} {
  const autoSet = new Set<WorkflowStep>();
  const promptStageMap: Partial<Record<WorkflowPromptKey, FlowStageId[]>> = {};

  for (const stageId of FLOW_STAGE_IDS) {
    for (const node of graph.stages[stageId].nodes) {
      const key = node.config.promptKey;
      if (key) {
        const list = promptStageMap[key] ?? [];
        if (!list.includes(stageId)) list.push(stageId);
        promptStageMap[key] = list;
        if (node.kind === "text" && node.config.autoSend) autoSet.add(key);
      }
    }
  }

  // Max texts along any single path in Cold leads (avoids double-counting mutually exclusive branches).
  const coldStage = graph.stages.cold;
  const coldById = new Map(coldStage.nodes.map((node) => [node.id, node]));
  const coldNext = new Map<string, string[]>();
  for (const edge of coldStage.edges) {
    if (!coldById.has(edge.source) || !coldById.has(edge.target)) continue;
    coldNext.set(edge.source, [...(coldNext.get(edge.source) ?? []), edge.target]);
  }
  const maxTextsFrom = (id: string, seen: Set<string>): number => {
    if (seen.has(id)) return 0;
    const node = coldById.get(id);
    if (!node) return 0;
    const nextSeen = new Set(seen);
    nextSeen.add(id);
    const self = node.kind === "text" ? 1 : 0;
    const children = coldNext.get(id) ?? [];
    const childMax = children.length ? Math.max(...children.map((child) => maxTextsFrom(child, nextSeen))) : 0;
    return self + childMax;
  };
  const coldRoot = coldStage.nodes.find((node) => node.kind === "trigger") ?? coldStage.nodes[0];
  const coldTextCount = Math.max(1, coldRoot ? maxTextsFrom(coldRoot.id, new Set()) : 1);

  return {
    autoSteps: [...autoSet],
    coldTextCount,
    promptStageMap,
  };
}

/** Human-readable wait label for canvas badges & inspector. */
export function formatWaitSummary(wait?: FlowWaitConfig): string {
  if (!wait) return "Wait";
  if (wait.mode === "customer_named") return "Until customer's date";
  if (wait.mode === "next_day" || wait.mode === "next_weekday") {
    const hour = wait.weekdayHour ?? 9;
    const suffix = hour >= 12 ? "PM" : "AM";
    const h12 = hour % 12 === 0 ? 12 : hour % 12;
    return `${wait.mode === "next_day" ? "Next day" : "Next weekday"} ${h12}:00 ${suffix}`;
  }
  const n = wait.value ?? 1;
  if (wait.mode === "minutes") return `${n} min`;
  if (wait.mode === "hours") return n === 1 ? "1 hour" : `${n} hours`;
  return n === 1 ? "1 day" : `${n} days`;
}

/** Helper type export for downstream callers. */
export type FlowExitTarget = {
  kind: "stage";
  stage: WorkflowStage;
} | {
  kind: "close";
  reason: WorkflowCloseReason;
};

/** Built-in starter examples by node id or linked prompt so existing saved flows still show clear examples. */
export function defaultExamplesForNode(node: FlowNode): FlowMessageExample[] {
  if (node.kind !== "text") return [];
  for (const stageId of FLOW_STAGE_IDS) {
    const exact = DEFAULT_WORKFLOW_FLOW.stages[stageId].nodes.find((n) => n.id === node.id);
    if (exact?.config.examples?.length) return exact.config.examples;
  }
  const key = node.config.promptKey;
  if (!key) return [];
  for (const stageId of FLOW_STAGE_IDS) {
    const byPrompt = DEFAULT_WORKFLOW_FLOW.stages[stageId].nodes.find(
      (n) => n.kind === "text" && n.config.promptKey === key && n.config.examples?.length,
    );
    if (byPrompt?.config.examples?.length) return byPrompt.config.examples;
  }
  return [];
}

/** Resolved example messages for a node: custom saved examples if set, else built-in starters. */
export function examplesForNode(node: FlowNode): FlowMessageExample[] {
  if (node.config.examples !== undefined) return node.config.examples;
  return defaultExamplesForNode(node);
}
