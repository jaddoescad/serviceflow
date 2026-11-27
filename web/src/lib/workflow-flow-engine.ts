import {
  examplesForNode,
  type FlowMessageExample,
  type FlowNode,
  type FlowPathOption,
  type FlowStageDefinition,
  type FlowStageId,
  type FlowWaitConfig,
  type WorkflowFlowGraph,
} from "./workflow-flow-schema";

type WorkflowStage = "maybe" | "cold" | "warm" | "booked" | "proposal_sent" | "job_won" | "closed";
type WorkflowStep = "sort" | "first_text" | "maybe_reply" | "lead_replies" | "follow_up" | "after_call";
type WorkflowCloseReason = "no_reply" | "not_interested" | "outside_area" | "not_a_lead" | "spam" | "dealt_with";

/**
 * Pure deterministic execution engine for Appointment workflows › Flow.
 *
 * The Flow graph is the source of truth for step order, waits, retries,
 * actor ownership, and allowed AI routing paths. Asmaa AI only writes wording
 * and picks one of the configured paths on an `ai_router` node; she never
 * invents waits unless the selected path explicitly sets `allowCustomerTime`.
 */

export type FlowCardCursor = {
  stage: FlowStageId;
  nodeId: string | null;
};

export type FlowEvent =
  | { kind: "enter_stage" }
  | { kind: "inbound_reply" }
  | { kind: "estimate_booked" }
  | { kind: "form_submitted" }
  | { kind: "call_outcome"; outcome: "answered" | "no_answer" }
  | { kind: "text_sent" }
  | { kind: "wait_elapsed" }
  | { kind: "ai_path_selected"; pathId: string; customerNamedIso?: string | null };

export type FlowNextAction =
  | { kind: "wait_manual"; node: FlowNode; slaMinutes?: number }
  | {
      kind: "run_ai";
      node: FlowNode;
      promptKey: WorkflowStep;
      autoSend: boolean;
      allowedPaths: FlowPathOption[];
    }
  | { kind: "schedule_wait"; node: FlowNode; waitUntil: string }
  | { kind: "move_stage"; targetStage: WorkflowStage; reason: string; nodeId?: string }
  | { kind: "close_card"; closeReason: WorkflowCloseReason; reason: string; nodeId?: string }
  | { kind: "noop"; reason: string };

/** Checks stage-wide interrupt rules (e.g., Cold: Any reply → Warm leads). */
export function evaluateStageInterrupt(
  stage: FlowStageDefinition,
  event: FlowEvent,
): FlowNextAction | null {
  for (const rule of stage.stageRules) {
    if (!rule.enabled) continue;
    if (event.kind === "inbound_reply" && rule.trigger === "any_reply" && rule.targetStage) {
      return {
        kind: "move_stage",
        targetStage: rule.targetStage,
        reason: `${rule.when} → ${rule.then}`,
      };
    }
    if (event.kind === "estimate_booked" && rule.trigger === "estimate_booked" && rule.targetStage) {
      return {
        kind: "move_stage",
        targetStage: rule.targetStage,
        reason: `${rule.when} → ${rule.then}`,
      };
    }
    if (event.kind === "form_submitted" && rule.trigger === "form_submitted" && rule.targetStage) {
      return {
        kind: "move_stage",
        targetStage: rule.targetStage,
        reason: `${rule.when} → ${rule.then}`,
      };
    }
  }
  return null;
}

const DEFAULT_TIMEZONE = "America/Toronto";

function zonedParts(date: Date, timeZone: string): { year: number; month: number; day: number; hour: number; minute: number } {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(date);
  const get = (type: string) => Number(parts.find((p) => p.type === type)?.value ?? 0);
  return {
    year: get("year"),
    month: get("month"),
    day: get("day"),
    hour: get("hour") % 24,
    minute: get("minute"),
  };
}

/** Converts a local wall clock time in `timeZone` to an exact UTC Date. */
function zonedWallToDate(year: number, month: number, day: number, hour: number, minute: number, timeZone: string): Date {
  const guess = Date.UTC(year, month - 1, day, hour, minute, 0, 0);
  const actual = zonedParts(new Date(guess), timeZone);
  const actualAsUtc = Date.UTC(actual.year, actual.month - 1, actual.day, actual.hour, actual.minute, 0, 0);
  return new Date(guess + (guess - actualAsUtc));
}

const OPERATING_OPEN_HOUR = 8;
const OPERATING_CLOSE_HOUR = 18;

function arrivalBucket(now: Date, timeZone: string): "in_hours" | "after_hours" {
  const { hour } = zonedParts(now, timeZone);
  if (hour >= OPERATING_OPEN_HOUR && hour < OPERATING_CLOSE_HOUR) return "in_hours";
  return "after_hours";
}

function legacyArrivalBucket(now: Date, timeZone: string): "morning" | "afternoon" | "after_hours" {
  const { hour } = zonedParts(now, timeZone);
  if (hour >= OPERATING_OPEN_HOUR && hour < 12) return "morning";
  if (hour >= 12 && hour < OPERATING_CLOSE_HOUR) return "afternoon";
  return "after_hours";
}

/**
 * Snaps a candidate timestamp into operating hours (8:00 a.m. – 6:00 p.m. local).
 * Anything landing at/after 6:00 p.m. rolls cleanly to tomorrow at 8:00 a.m.
 */
function snapToOperatingHours(candidate: Date, now: Date, timeZone: string, minGapMinutes = 60): Date {
  const local = zonedParts(candidate, timeZone);
  if (local.hour >= OPERATING_OPEN_HOUR && local.hour < OPERATING_CLOSE_HOUR) {
    return candidate;
  }
  const dayOffset = local.hour >= OPERATING_CLOSE_HOUR ? 1 : 0;
  const target = new Date(Date.UTC(local.year, local.month - 1, local.day + dayOffset));
  let snapped = zonedWallToDate(
    target.getUTCFullYear(),
    target.getUTCMonth() + 1,
    target.getUTCDate(),
    OPERATING_OPEN_HOUR,
    0,
    timeZone,
  );
  if ((snapped.getTime() - now.getTime()) / 60_000 < minGapMinutes) {
    const nextDay = new Date(Date.UTC(local.year, local.month - 1, local.day + dayOffset + 1));
    snapped = zonedWallToDate(
      nextDay.getUTCFullYear(),
      nextDay.getUTCMonth() + 1,
      nextDay.getUTCDate(),
      OPERATING_OPEN_HOUR,
      0,
      timeZone,
    );
  }
  return snapped;
}

/**
 * Computes a deterministic ISO timestamp for a `wait` node, strictly respecting
 * Operating Hours (8:00 a.m. – 6:00 p.m. local) when `respectQuietHours` is enabled.
 */
export function computeWaitUntil(
  wait: FlowWaitConfig,
  now: Date,
  customerNamedIso?: string | null,
  timeZone: string = DEFAULT_TIMEZONE,
): string {
  if (wait.mode === "customer_named") {
    if (customerNamedIso) {
      const parsed = new Date(customerNamedIso);
      if (!Number.isNaN(parsed.getTime()) && parsed.getTime() > now.getTime()) {
        return parsed.toISOString();
      }
    }
    // Fallback if no valid customer date was captured: 3 days within operating hours
    const fallback = new Date(now.getTime() + 3 * 24 * 60 * 60 * 1000);
    return snapToOperatingHours(fallback, now, timeZone, 240).toISOString();
  }

  if (wait.mode === "next_day") {
    const targetHour = wait.weekdayHour ?? OPERATING_OPEN_HOUR;
    const local = zonedParts(now, timeZone);
    // Only wake up at targetHour *today* during overnight after-hours (at least 4 hours before targetHour,
    // e.g. 2:00 AM -> 8:00 AM). Sending near/after open always schedules *tomorrow* morning.
    const minutesUntilTodayTarget = (targetHour - local.hour) * 60 - local.minute;
    const dayOffset = local.hour < targetHour && minutesUntilTodayTarget >= 240 ? 0 : 1;
    const target = new Date(Date.UTC(local.year, local.month - 1, local.day + dayOffset));
    return zonedWallToDate(
      target.getUTCFullYear(),
      target.getUTCMonth() + 1,
      target.getUTCDate(),
      targetHour,
      0,
      timeZone,
    ).toISOString();
  }

  if (wait.mode === "next_weekday") {
    const target = new Date(now.getTime());
    target.setUTCDate(target.getUTCDate() + 1);
    while (target.getUTCDay() === 0 || target.getUTCDay() === 6) {
      target.setUTCDate(target.getUTCDate() + 1);
    }
    target.setUTCHours(wait.weekdayHour ?? OPERATING_OPEN_HOUR, 0, 0, 0);
    return target.toISOString();
  }

  const amount = Math.max(0, wait.value ?? 1);
  const ms =
    wait.mode === "minutes"
      ? amount * 60 * 1000
      : wait.mode === "hours"
        ? amount * 60 * 60 * 1000
        : amount * 24 * 60 * 60 * 1000;

  const rawCandidate = new Date(now.getTime() + ms);
  if (wait.respectQuietHours === false || wait.mode === "minutes") {
    return rawCandidate.toISOString();
  }

  // For daily nudges sent near or after closing (5:00 PM+), schedule the target day at 8:00 AM
  // instead of late afternoon/evening (e.g. texting at 5:00 PM -> tomorrow 8:00 AM).
  if (wait.mode === "days") {
    const localNow = zonedParts(now, timeZone);
    if (localNow.hour >= OPERATING_CLOSE_HOUR - 1) {
      const target = new Date(Date.UTC(localNow.year, localNow.month - 1, localNow.day + amount));
      return zonedWallToDate(
        target.getUTCFullYear(),
        target.getUTCMonth() + 1,
        target.getUTCDate(),
        OPERATING_OPEN_HOUR,
        0,
        timeZone,
      ).toISOString();
    }
    return snapToOperatingHours(rawCandidate, now, timeZone, 240).toISOString();
  }

  // Hours wait (e.g. 3 hours on Day 1): snap past 6:00 PM -> tomorrow 8:00 AM.
  return snapToOperatingHours(rawCandidate, now, timeZone, 60).toISOString();
}

function findEntryNode(stage: FlowStageDefinition): FlowNode | null {
  return stage.nodes.find((n) => n.kind === "trigger") ?? stage.nodes[0] ?? null;
}

function nextNodeFrom(
  stage: FlowStageDefinition,
  sourceId: string,
  pathId?: string,
): FlowNode | null {
  const edges = stage.edges.filter((e) => e.source === sourceId);
  const edge = pathId
    ? edges.find((e) => e.pathId === pathId) ?? edges.find((e) => e.label?.toLowerCase() === pathId.toLowerCase())
    : edges[0];
  if (!edge) return null;
  return stage.nodes.find((n) => n.id === edge.target) ?? null;
}

/**
 * Outgoing step after sending a text (or waiting without texting):
 * prefer an explicit `no_reply` edge and never take an inbound `replied` loop edge.
 */
function nextNodeForTextSent(
  stage: FlowStageDefinition,
  sourceId: string,
): FlowNode | null {
  const edges = stage.edges.filter((e) => e.source === sourceId);
  const edge =
    edges.find((e) => e.pathId === "no_reply") ??
    edges.find((e) => e.pathId !== "replied");
  if (!edge) return null;
  return stage.nodes.find((n) => n.id === edge.target) ?? null;
}

/**
 * Resolves the stage's visible "default_follow_up" safety-net Wait node so a
 * manual or off-branch text never leaves an open card stranded without a timer.
 */
export function findDefaultFollowUpNode(stage: FlowStageDefinition): FlowNode | null {
  const rule = stage.stageRules.find((r) => r.enabled && r.trigger === "default_follow_up");
  if (!rule) return null;
  if (rule.targetNodeId) {
    const exact = stage.nodes.find((n) => n.id === rule.targetNodeId);
    if (exact) return exact;
  }
  return stage.nodes.find((n) => n.kind === "wait" && /daily/i.test(n.id)) ?? null;
}

/**
 * Identifies automated nodes (`text`, `rule`, `wait`) in a stage that have no
 * outgoing edges (dead ends where cards would stall without a next step).
 */
export function findDeadEndNodeIds(stage: FlowStageDefinition): Set<string> {
  const sources = new Set(stage.edges.map((e) => e.source));
  const dead = new Set<string>();
  for (const node of stage.nodes) {
    if (node.kind === "text" || node.kind === "rule" || node.kind === "wait") {
      if (!sources.has(node.id)) dead.add(node.id);
    }
  }
  return dead;
}

function actionForNode(
  stage: FlowStageDefinition,
  node: FlowNode,
  now: Date,
  customerNamedIso?: string | null,
  timeZone: string = DEFAULT_TIMEZONE,
): FlowNextAction {
  // Deterministic time-of-day router (e.g. Operating hours 8 AM–6 PM vs After hours).
  if (node.kind === "rule" && node.config.ruleMode === "deterministic" && node.config.paths?.length) {
    const bucket = arrivalBucket(now, timeZone);
    const matched =
      nextNodeFrom(stage, node.id, bucket) ??
      nextNodeFrom(stage, node.id, legacyArrivalBucket(now, timeZone));
    if (matched) return actionForNode(stage, matched, now, customerNamedIso, timeZone);
  }

  if (node.kind === "exit") {
    if (node.config.exitKind === "close") {
      return {
        kind: "close_card",
        closeReason: node.config.closeReason ?? "no_reply",
        reason: node.label,
        nodeId: node.id,
      };
    }
    return {
      kind: "move_stage",
      targetStage: node.config.targetStage ?? "warm",
      reason: node.label,
      nodeId: node.id,
    };
  }

  if (node.kind === "wait") {
    const waitConfig: FlowWaitConfig = node.config.wait ?? {
      mode: "days",
      value: 1,
      respectQuietHours: true,
    };
    return {
      kind: "schedule_wait",
      node,
      waitUntil: computeWaitUntil(waitConfig, now, customerNamedIso, timeZone),
    };
  }

  if (node.kind === "call" || node.actor === "you") {
    return {
      kind: "wait_manual",
      node,
      slaMinutes: node.config.slaMinutes,
    };
  }

  if (node.actor === "asmaa") {
    return {
      kind: "run_ai",
      node,
      promptKey: node.config.promptKey ?? "lead_replies",
      autoSend: Boolean(node.config.autoSend),
      allowedPaths: node.config.paths ?? [],
    };
  }

  return { kind: "noop", reason: `Reached ${node.label}` };
}

/**
 * Advances a card along the active Flow graph given an event.
 */
export function advanceFlow(
  graph: WorkflowFlowGraph,
  cursor: FlowCardCursor,
  event: FlowEvent,
  now: Date = new Date(),
  timeZone: string = DEFAULT_TIMEZONE,
): FlowNextAction {
  const stage = graph.stages[cursor.stage];
  if (!stage) return { kind: "noop", reason: "Unknown stage" };

  // 1. Stage-wide interrupts take priority (e.g., Cold: Any reply → Warm leads).
  const interrupt = evaluateStageInterrupt(stage, event);
  if (interrupt) return interrupt;

  // 2. Entering a stage starts at its trigger node and advances to the first step.
  if (event.kind === "enter_stage" || !cursor.nodeId) {
    // If a manual text was sent on an older card with no cursor yet, route directly
    // to the stage's visible default follow-up wait instead of starting over at entry.
    if (event.kind === "text_sent") {
      const fallbackWait = findDefaultFollowUpNode(stage);
      if (fallbackWait) return actionForNode(stage, fallbackWait, now, null, timeZone);
    }
    const entry = findEntryNode(stage);
    if (!entry) return { kind: "noop", reason: "Stage has no entry node" };
    const first = entry.kind === "trigger" ? nextNodeFrom(stage, entry.id) : entry;
    if (!first) return { kind: "noop", reason: "Entry node has no outgoing step" };
    return actionForNode(stage, first, now, null, timeZone);
  }

  const current = stage.nodes.find((n) => n.id === cursor.nodeId);
  if (!current) return { kind: "noop", reason: "Current node not found in flow version" };

  // 3. Branching events from Call or Rule/AI router nodes.
  if (event.kind === "call_outcome") {
    const target = nextNodeFrom(stage, current.id, event.outcome);
    if (!target) return { kind: "noop", reason: `No branch for call outcome: ${event.outcome}` };
    return actionForNode(stage, target, now, null, timeZone);
  }

  if (event.kind === "ai_path_selected") {
    // Enforce that the AI only picks from the node's configured paths.
    const allowed = current.config.paths ?? [];
    if (allowed.length > 0 && !allowed.some((p) => p.id === event.pathId)) {
      return { kind: "noop", reason: `Path "${event.pathId}" is not allowed on node ${current.id}` };
    }
    const chosen = allowed.find((p) => p.id === event.pathId);
    const target = nextNodeFrom(stage, current.id, event.pathId);
    if (!target) return { kind: "noop", reason: `No connected step for path: ${event.pathId}` };
    // Only pass customer-named time if this path explicitly permits it.
    const safeCustomerTime = chosen?.allowCustomerTime ? event.customerNamedIso : null;
    return actionForNode(stage, target, now, safeCustomerTime, timeZone);
  }

  // 4. Linear advancement after a text is sent or a wait completes.
  if (event.kind === "text_sent" || event.kind === "wait_elapsed") {
    const target =
      event.kind === "text_sent"
        ? (nextNodeForTextSent(stage, current.id) ?? (current.kind !== "call" ? findDefaultFollowUpNode(stage) : null))
        : nextNodeFrom(stage, current.id);
    if (!target) return { kind: "noop", reason: `End of path after ${current.label}` };
    return actionForNode(stage, target, now, null, timeZone);
  }

  // 5. Inbound reply in Warm/Maybe starts from the stage's entry trigger (e.g., Warm router).
  if (event.kind === "inbound_reply") {
    const entry = findEntryNode(stage);
    const first = entry?.kind === "trigger" ? nextNodeFrom(stage, entry.id) : entry;
    if (!first) return { kind: "noop", reason: "No reply handler in stage" };
    return actionForNode(stage, first, now, null, timeZone);
  }

  return { kind: "noop", reason: `Unhandled event ${event.kind}` };
}

const VOICEMAIL_PATTERN =
  /\b(voice\s*mail|voice\s+messaging|record\s+your\s+message|leave\s+(?:a|your)\s+(?:message|name|number)|after\s+the\s+(?:tone|beep)|at\s+the\s+(?:tone|beep)|cannot\s+be\s+reached|not\s+available|can'?t\s+take\s+(?:the|your)\s+call|unable\s+to\s+take\s+(?:the|your)\s+call|forwarded\s+to|record\s+your\s+name\s+and\s+reason|see\s+if\s+this\s+person\s+is\s+available|mailbox\s+is\s+full|hang\s+up\s+or\s+press|modify\s+it\s+by\s+pressing\s+pound|bo[iî]te\s+vocale|laissez\s+un\s+message|apr[eè]s\s+le\s+bip|n'est\s+pas\s+disponible)\b/i;

const CALL_SCREENER_PATTERN =
  /\b(record\s+your\s+name\s+and\s+reason|see\s+if\s+this\s+person\s+is\s+available|google\s+assistant|screening\s+(?:this|your)\s+call)\b/i;

/**
 * Deterministic check for whether an outbound call transcript hit voicemail or
 * an automated call screener instead of reaching a real person.
 */
export function detectVoicemailCall(
  transcript: string | null | undefined,
  summary?: string[] | string | null,
): boolean {
  const raw = (transcript ?? "").trim();
  const sumText = (Array.isArray(summary) ? summary.join(" ") : typeof summary === "string" ? summary : "").trim();
  if (!raw) {
    return /\b(left\s+(?:a\s+)?voicemail|went\s+to\s+voicemail|voicemail\s+box)\b/i.test(sumText);
  }

  const lines = raw
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean);
  const turns = lines.map((line) => {
    if (/^them:/i.test(line)) return { who: "them" as const, text: line.replace(/^them:\s*/i, "") };
    if (/^us:/i.test(line)) return { who: "us" as const, text: line.replace(/^us:\s*/i, "") };
    return { who: "other" as const, text: line };
  });

  const themText = turns
    .filter((t) => t.who === "them" || t.who === "other")
    .map((t) => t.text)
    .join(" ");

  const firstUsIdx = turns.findIndex((t) => t.who === "us");
  const themAfterUs = firstUsIdx >= 0 ? turns.slice(firstUsIdx + 1).filter((t) => t.who === "them") : [];
  // Count real back-and-forth exchanges after Us starts speaking (Us -> Them -> Us).
  let exchangesAfterUs = 0;
  if (firstUsIdx >= 0) {
    let sawThemAfterUs = false;
    for (let i = firstUsIdx + 1; i < turns.length; i += 1) {
      if (turns[i].who === "them") sawThemAfterUs = true;
      else if (turns[i].who === "us" && sawThemAfterUs) {
        exchangesAfterUs += 1;
        sawThemAfterUs = false;
      }
    }
  }

  // Carrier / personal voicemail phrase with no real back-and-forth conversation.
  if (VOICEMAIL_PATTERN.test(themText) && exchangesAfterUs === 0) return true;
  // Automated call screener that never connected into a multi-turn human conversation.
  if (CALL_SCREENER_PATTERN.test(themText) && exchangesAfterUs < 2) return true;
  // One-way call: Us left a message and Them never spoke back at all after Us started.
  if (firstUsIdx >= 0 && themAfterUs.length === 0) return true;
  // Only Them spoke (carrier message, Us hung up before leaving a voicemail).
  if (firstUsIdx === -1 && turns.some((t) => t.who === "them")) return true;

  return false;
}

/**
 * Returns the Flow constraints for an AI step in a given stage so `decide()`
 * in `actions/workflows.ts` enforces the Flow's allowed paths, timing lock, and auto-send.
 */
export function getAiStepConstraints(
  graph: WorkflowFlowGraph,
  stageId: WorkflowStage,
  step: WorkflowStep,
  nodeId?: string | null,
): {
  nodeId: string | null;
  objective: string | null;
  allowedPaths: FlowPathOption[];
  examples: FlowMessageExample[];
  autoSend: boolean;
  aiNeverSetsTiming: boolean;
} {
  if (stageId !== "maybe" && stageId !== "cold" && stageId !== "warm" && stageId !== "booked") {
    return { nodeId: null, objective: null, allowedPaths: [], examples: [], autoSend: false, aiNeverSetsTiming: true };
  }
  const stage = graph.stages[stageId];
  const exactNode = nodeId ? stage.nodes.find((n) => n.id === nodeId && n.actor === "asmaa") ?? null : null;
  // If the card is sitting on a non-Asmaa node (e.g. a wait node like cold_wait_3),
  // walk FORWARD along its outgoing edge instead of rewinding backwards to the first text node.
  let forwardAsmaaNode: FlowNode | null = null;
  if (!exactNode && nodeId) {
    let cur = stage.nodes.find((n) => n.id === nodeId) ?? null;
    for (let hops = 0; hops < 4 && cur; hops += 1) {
      const next = nextNodeForTextSent(stage, cur.id);
      if (!next) break;
      if (next.actor === "asmaa") {
        forwardAsmaaNode = next;
        break;
      }
      cur = next;
    }
  }
  const matching = exactNode
    ? [exactNode]
    : forwardAsmaaNode
      ? [forwardAsmaaNode]
      : stage.nodes.filter((n) => n.actor === "asmaa" && n.config.promptKey === step);
  const node = exactNode ?? forwardAsmaaNode ?? matching[0] ?? stage.nodes.find((n) => n.actor === "asmaa" && n.kind === "rule");
  const seen = new Set<string>();
  const examples: FlowMessageExample[] = [];
  for (const candidate of matching) {
    if (candidate.kind !== "text") continue;
    for (const ex of examplesForNode(candidate)) {
      const key = `${ex.scenario.trim().toLowerCase()}|${ex.text.trim().toLowerCase()}`;
      if (seen.has(key)) continue;
      seen.add(key);
      examples.push(ex);
    }
  }

  return {
    nodeId: node?.id ?? null,
    objective: stage.objective,
    allowedPaths: node?.config.paths ?? [],
    examples,
    autoSend: Boolean(node?.config.autoSend),
    aiNeverSetsTiming: true,
  };
}

/**
 * Resolves a card's current Flow node and immediate next step for display in the UI.
 */
export function describeFlowPosition(
  graph: WorkflowFlowGraph,
  stageId: WorkflowStage,
  nodeId: string | null | undefined,
): {
  inFlow: boolean;
  nodeLabel: string | null;
  nodeKind: FlowNode["kind"] | null;
  nextLabel: string | null;
} {
  if (stageId !== "maybe" && stageId !== "cold" && stageId !== "warm" && stageId !== "booked") {
    return { inFlow: false, nodeLabel: null, nodeKind: null, nextLabel: null };
  }
  const stage = graph.stages[stageId];
  const node = nodeId ? stage.nodes.find((n) => n.id === nodeId) ?? null : null;
  if (!node) {
    return { inFlow: false, nodeLabel: null, nodeKind: null, nextLabel: null };
  }
  const next =
    node.kind === "text"
      ? nextNodeForTextSent(stage, node.id)
      : node.kind === "wait"
        ? nextNodeFrom(stage, node.id)
        : null;
  return {
    inFlow: true,
    nodeLabel: node.label,
    nodeKind: node.kind,
    nextLabel: next?.label ?? null,
  };
}

/**
 * Preview what follow-up wait timestamp and subsequent step will be scheduled
 * immediately when the manager sends the current draft text.
 */
export function previewTextSentFollowUp(
  graph: WorkflowFlowGraph,
  stageId: WorkflowStage,
  nodeId: string | null | undefined,
  now: Date = new Date(),
  timeZone: string = DEFAULT_TIMEZONE,
): { waitUntil: string | null; waitLabel: string | null; nextStepLabel: string | null } {
  if (stageId !== "maybe" && stageId !== "cold" && stageId !== "warm" && stageId !== "booked") {
    return { waitUntil: null, waitLabel: null, nextStepLabel: null };
  }
  const action = advanceFlow(
    graph,
    { stage: stageId, nodeId: nodeId ?? null },
    { kind: "text_sent" },
    now,
    timeZone,
  );
  if (action.kind !== "schedule_wait") {
    return { waitUntil: null, waitLabel: null, nextStepLabel: null };
  }
  const afterWait = describeFlowPosition(graph, stageId, action.node.id);
  return {
    waitUntil: action.waitUntil,
    waitLabel: action.node.label,
    nextStepLabel: afterWait.nextLabel,
  };
}
