/**
 * Single pure deterministic state reducer for Appointment workflows (`workflow_cards`).
 *
 * Every lifecycle event (new lead, inbound message, outbound call/text, manual send,
 * timer elapsed, snooze expired, booking, deal move, or Gemini Decisions API result)
 * flows through `reduceWorkflowEvent` so all rules live in ONE readable, unit-tested place.
 *
 * Hard invariant ("No Dead Cards"):
 * Every open card (`maybe`, `cold`, `warm`) exits every transition in one of:
 *   1. Waiting on a Flow Wait timer (`followUpAt` + `flowNodeId` set),
 *   2. Paused by an explicit human Snooze (`snoozedUntil`),
 *   3. Queued for human or AI action (`nextRead` or `needs_attention`), or
 *   4. Moved to a terminal stage (`booked`, `proposal_sent`, `job_won`, `closed`).
 */

import {
  advanceFlow,
  findDefaultFollowUpNode,
  computeWaitUntil,
  type FlowNextAction,
} from "./workflow-flow-engine";
import type { FlowStageId, WorkflowFlowGraph } from "./workflow-flow-schema";
import type { CardDecisionResult } from "./workflow-decisions";

export type ReducerStage = "maybe" | "cold" | "warm" | "booked" | "proposal_sent" | "job_won" | "closed";
export type ReducerReadStep = "sort" | "first_text" | "maybe_reply" | "lead_replies" | "follow_up" | "after_call" | "flow_wait" | "flow_call_no_answer" | "flow_text_sent";

export type ReducerCardState = {
  id: string;
  stage: ReducerStage;
  flowNodeId: string | null;
  followUpAt: string | null;
  snoozed: boolean;
  snoozedUntil: string | null;
  waitingOnThem: boolean;
  hasLead: boolean;
  timezone: string;
  createdAt: string;
};

export type WorkflowEventInput =
  | { type: "lead_created"; arrivedAt?: string }
  | { type: "inbound_message"; channel: "sms" | "email" | "call"; at?: string }
  | { type: "outbound_message"; channel: "sms" | "email" | "call"; answered?: boolean; at?: string }
  | { type: "call_notes_ready"; reachedHuman: boolean }
  | { type: "manual_send"; nodeId?: string | null }
  | { type: "wait_elapsed" }
  | { type: "snooze_elapsed" }
  | { type: "appointment_booked"; source: "serviceflow" | "calendar"; label?: string }
  | { type: "deal_changed"; dealState: "proposal_sent" | "job_won" | "lost" };

export type WorkflowTransition = {
  /** Target stage if the card should move (null = keep current stage). */
  moveTo: ReducerStage | null;
  /** Reopen closed card if true (e.g. job_won on a closed card). */
  reopen?: boolean;
  /** Updated Flow node cursor (`undefined` = keep unchanged, `null` = clear). */
  flowNodeId?: string | null;
  /** Scheduled wait timestamp ISO (`undefined` = keep unchanged). */
  followUpAt?: string | null;
  /** Clear `follow_up_at` explicitly. */
  clearFollowUp?: boolean;
  /** Clear `snoozed_at` / `snoozed_until` explicitly. */
  clearSnooze?: boolean;
  /** Queue next read step (`""` clears `read_step`, `undefined` keeps unchanged). */
  nextRead?: ReducerReadStep | "";
  /** Labels to add (key + optional reason). */
  labelsAdd: Array<{ key: string; reason?: string | null }>;
  /** Label keys to remove. */
  labelsRemove: string[];
  /** Human-readable trail summary. */
  summary: string;
  /** Whether a generative writer LLM draft should run after this transition. */
  needsWriterDraft: boolean;
  /** Resulting card health state (for invariant verification). */
  invariantState: "scheduled_wait" | "snoozed" | "human_or_ai_action" | "terminal";
};

const asFlowStage = (stage: ReducerStage): FlowStageId | null =>
  stage === "maybe" || stage === "cold" || stage === "warm" || stage === "booked" ? stage : null;

const isOpenStage = (stage: ReducerStage): boolean =>
  stage === "maybe" || stage === "cold" || stage === "warm";

function resolveColdCallCursor(flow: WorkflowFlowGraph, card: ReducerCardState): string {
  if (card.flowNodeId && flow.stages.cold.nodes.some((n) => n.id === card.flowNodeId && n.kind === "call")) {
    return card.flowNodeId;
  }
  const arrivedAt = new Date(card.createdAt);
  const first = advanceFlow(flow, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, arrivedAt, card.timezone);
  if (first.kind === "wait_manual") return first.node.id;
  if (first.kind === "schedule_wait") {
    const afterWait = advanceFlow(flow, { stage: "cold", nodeId: first.node.id }, { kind: "wait_elapsed" }, arrivedAt, card.timezone);
    if (afterWait.kind === "wait_manual") return afterWait.node.id;
  }
  return "cold_call_1";
}

function transitionFromFlowAction(
  card: ReducerCardState,
  flow: WorkflowFlowGraph,
  action: FlowNextAction,
  now: Date,
  base?: Partial<WorkflowTransition>,
): WorkflowTransition {
  const labelsAdd = [...(base?.labelsAdd ?? [])];
  const labelsRemove = [...(base?.labelsRemove ?? [])];

  if (action.kind === "schedule_wait") {
    labelsAdd.push({ key: "waiting_on_them" });
    labelsRemove.push("follow_up_due");
    return {
      moveTo: null,
      flowNodeId: action.node.id,
      followUpAt: action.waitUntil,
      clearFollowUp: false,
      clearSnooze: base?.clearSnooze,
      nextRead: "",
      labelsAdd,
      labelsRemove,
      summary: base?.summary ?? `Flow wait: ${action.node.label}`,
      needsWriterDraft: false,
      invariantState: "scheduled_wait",
    };
  }

  if (action.kind === "wait_manual") {
    const sla = action.slaMinutes ? ` (within ${action.slaMinutes} min)` : "";
    labelsAdd.push({ key: "needs_attention", reason: `${action.node.label}${sla}` });
    labelsRemove.push("waiting_on_them", "follow_up_due");
    return {
      moveTo: null,
      flowNodeId: action.node.id,
      clearFollowUp: true,
      clearSnooze: base?.clearSnooze,
      nextRead: "",
      labelsAdd,
      labelsRemove,
      summary: base?.summary ?? `Flow step due: ${action.node.label}${sla}`,
      needsWriterDraft: false,
      invariantState: "human_or_ai_action",
    };
  }

  if (action.kind === "run_ai") {
    labelsRemove.push("waiting_on_them");
    return {
      moveTo: null,
      flowNodeId: action.node.id,
      clearFollowUp: true,
      clearSnooze: base?.clearSnooze,
      nextRead: action.promptKey,
      labelsAdd,
      labelsRemove,
      summary: base?.summary ?? `Flow step: ${action.node.label}`,
      needsWriterDraft: true,
      invariantState: "human_or_ai_action",
    };
  }

  if (action.kind === "move_stage") {
    const terminal = !isOpenStage(action.targetStage);
    return {
      moveTo: action.targetStage,
      flowNodeId: terminal ? null : (action.nodeId ?? null),
      clearFollowUp: true,
      clearSnooze: base?.clearSnooze,
      nextRead: terminal ? "" : (action.targetStage === "warm" ? "lead_replies" : ""),
      labelsAdd,
      labelsRemove: [...labelsRemove, "waiting_on_them", "follow_up_due"],
      summary: base?.summary ?? action.reason,
      needsWriterDraft: !terminal && action.targetStage === "warm",
      invariantState: terminal ? "terminal" : "human_or_ai_action",
    };
  }

  if (action.kind === "close_card") {
    labelsAdd.push({ key: `closed_${action.closeReason}` });
    return {
      moveTo: "closed",
      flowNodeId: null,
      clearFollowUp: true,
      clearSnooze: true,
      nextRead: "",
      labelsAdd,
      labelsRemove: [...labelsRemove, "waiting_on_them", "follow_up_due"],
      summary: base?.summary ?? action.reason,
      needsWriterDraft: false,
      invariantState: "terminal",
    };
  }

  // Fallback noop: enforce No Dead Card invariant on open cards if a default wait exists.
  const flowStage = asFlowStage(card.stage);
  if (flowStage && isOpenStage(card.stage) && card.flowNodeId !== "warm_handoff") {
    const fallbackWait = findDefaultFollowUpNode(flow.stages[flowStage]);
    if (fallbackWait) {
      const waitUntil = computeWaitUntil(
        fallbackWait.config.wait ?? { mode: "days", value: 1, respectQuietHours: true },
        now,
        null,
        card.timezone,
      );
      labelsAdd.push({ key: "waiting_on_them" });
      labelsRemove.push("follow_up_due");
      return {
        moveTo: null,
        flowNodeId: fallbackWait.id,
        followUpAt: waitUntil,
        clearFollowUp: false,
        clearSnooze: base?.clearSnooze,
        nextRead: "",
        labelsAdd,
        labelsRemove,
        summary: `Stage safety net: ${fallbackWait.label}`,
        needsWriterDraft: false,
        invariantState: "scheduled_wait",
      };
    }
  }

  return {
    moveTo: null,
    clearFollowUp: true,
    clearSnooze: base?.clearSnooze,
    nextRead: "",
    labelsAdd,
    labelsRemove,
    summary: base?.summary ?? action.reason,
    needsWriterDraft: false,
    invariantState: "human_or_ai_action",
  };
}

/**
 * Pure single-entry workflow state reducer.
 */
export function reduceWorkflowEvent(
  card: ReducerCardState,
  event: WorkflowEventInput,
  flow: WorkflowFlowGraph,
  decision?: CardDecisionResult | null,
  now: Date = new Date(),
): WorkflowTransition {
  // 1. External terminal events (Booking / Sales deal moves)
  if (event.type === "appointment_booked") {
    if (!isOpenStage(card.stage)) {
      return {
        moveTo: null,
        labelsAdd: [],
        labelsRemove: [],
        summary: "Card already past booking stage",
        needsWriterDraft: false,
        invariantState: "terminal",
      };
    }
    return {
      moveTo: "booked",
      flowNodeId: null,
      clearFollowUp: true,
      clearSnooze: true,
      nextRead: "",
      labelsAdd: [],
      labelsRemove: ["waiting_on_them", "follow_up_due", "needs_attention"],
      summary:
        event.source === "calendar"
          ? `${event.label ?? "Estimate"} on calendar: Booked`
          : "Estimate booked in ServiceFlow: Booked",
      needsWriterDraft: false,
      invariantState: "terminal",
    };
  }

  if (event.type === "deal_changed") {
    if (event.dealState === "job_won" && card.stage !== "job_won") {
      return {
        moveTo: "job_won",
        reopen: card.stage === "closed",
        flowNodeId: null,
        clearFollowUp: true,
        clearSnooze: true,
        nextRead: "",
        labelsAdd: [],
        labelsRemove: ["waiting_on_them", "follow_up_due"],
        summary: "Proposal accepted or job created: Job won",
        needsWriterDraft: false,
        invariantState: "terminal",
      };
    }
    if (event.dealState === "proposal_sent" && ["maybe", "cold", "warm", "booked"].includes(card.stage)) {
      return {
        moveTo: "proposal_sent",
        flowNodeId: null,
        clearFollowUp: true,
        clearSnooze: true,
        nextRead: "",
        labelsAdd: [],
        labelsRemove: ["waiting_on_them", "follow_up_due"],
        summary: "Proposal sent in Sales: Proposal sent",
        needsWriterDraft: false,
        invariantState: "terminal",
      };
    }
    if (event.dealState === "lost" && card.stage !== "closed" && card.stage !== "job_won") {
      return {
        moveTo: "closed",
        flowNodeId: null,
        clearFollowUp: true,
        clearSnooze: true,
        nextRead: "",
        labelsAdd: [{ key: "closed_not_interested", reason: "Marked lost in Sales" }],
        labelsRemove: ["waiting_on_them", "follow_up_due"],
        summary: "Deal marked lost in Sales: Closed",
        needsWriterDraft: false,
        invariantState: "terminal",
      };
    }
    return {
      moveTo: null,
      labelsAdd: [],
      labelsRemove: [],
      summary: "Deal state unchanged for workflow",
      needsWriterDraft: false,
      invariantState: isOpenStage(card.stage) ? "human_or_ai_action" : "terminal",
    };
  }

  // Non-open cards ignore normal lead/message/timer events.
  if (!isOpenStage(card.stage)) {
    return {
      moveTo: null,
      labelsAdd: [],
      labelsRemove: [],
      summary: `Card is ${card.stage}: ignored ${event.type}`,
      needsWriterDraft: false,
      invariantState: "terminal",
    };
  }

  const flowStage = asFlowStage(card.stage)!;

  // 2. New Cold lead arrival (routes deterministically by arrival window: morning/afternoon/after-hours)
  if (event.type === "lead_created") {
    const arrivedAt = event.arrivedAt ? new Date(event.arrivedAt) : now;
    const next = advanceFlow(flow, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, arrivedAt, card.timezone);
    return transitionFromFlowAction(card, flow, next, arrivedAt, {
      summary: `New Cold lead entered Flow (${next.kind === "wait_manual" ? next.node.label : next.kind === "schedule_wait" ? next.node.label : "ready"})`,
    });
  }

  // 3. Inbound reply from customer (clears snooze + wait; moves Cold -> Warm per Flow interrupt)
  if (event.type === "inbound_message") {
    if (card.stage === "cold") {
      const next = advanceFlow(flow, { stage: "cold", nodeId: card.flowNodeId }, { kind: "inbound_reply" }, now, card.timezone);
      return transitionFromFlowAction(card, flow, next, now, {
        clearSnooze: true,
        summary: "Customer replied: moved Cold → Warm leads",
      });
    }
    return {
      moveTo: null,
      flowNodeId: null,
      clearFollowUp: true,
      clearSnooze: true,
      nextRead: card.stage === "maybe" ? "sort" : "lead_replies",
      labelsAdd: [],
      labelsRemove: ["waiting_on_them", "follow_up_due"],
      summary: `Inbound ${event.channel} received: queued for ${card.stage === "maybe" ? "sorting" : "reply"}`,
      needsWriterDraft: card.stage !== "maybe",
      invariantState: "human_or_ai_action",
    };
  }

  // 4. Outbound call transcript ready (voicemail stays Cold; real human moves Cold -> Warm)
  if (event.type === "call_notes_ready") {
    if (card.stage === "cold" && event.reachedHuman) {
      return {
        moveTo: "warm",
        flowNodeId: null,
        clearFollowUp: true,
        clearSnooze: true,
        nextRead: "after_call",
        labelsAdd: [],
        labelsRemove: ["waiting_on_them", "follow_up_due"],
        summary: "Real human answered outbound call: moved Cold → Warm leads",
        needsWriterDraft: true,
        invariantState: "human_or_ai_action",
      };
    }
    if (card.stage === "cold" && !event.reachedHuman) {
      // Cold Flow is texts-only; if a custom flow still has call nodes, follow them,
      // otherwise stay cleanly in Cold on the existing text cadence (or first text if none).
      const hasCallNodes = flow.stages.cold.nodes.some((n) => n.kind === "call");
      if (hasCallNodes) {
        const callCursor = resolveColdCallCursor(flow, card);
        const onNoAnswer = advanceFlow(
          flow,
          { stage: "cold", nodeId: callCursor },
          { kind: "call_outcome", outcome: "no_answer" },
          now,
          card.timezone,
        );
        return transitionFromFlowAction(card, flow, onNoAnswer, now, {
          summary: "Call went to voicemail/screener: staying in Cold leads",
        });
      }
      if (card.followUpAt && Date.parse(card.followUpAt) > now.getTime()) {
        return {
          moveTo: null,
          labelsAdd: [{ key: "waiting_on_them" }],
          labelsRemove: [],
          summary: "Call went to voicemail/screener: staying in Cold leads on text cadence",
          needsWriterDraft: false,
          invariantState: "scheduled_wait",
        };
      }
      const nextTextNode = card.flowNodeId && flow.stages.cold.nodes.some((n) => n.id === card.flowNodeId && n.kind === "text")
        ? card.flowNodeId
        : "cold_text_1";
      return {
        moveTo: null,
        flowNodeId: nextTextNode,
        clearFollowUp: true,
        nextRead: nextTextNode === "cold_text_1" ? "first_text" : "follow_up",
        labelsAdd: [],
        labelsRemove: ["waiting_on_them"],
        summary: "Call went to voicemail/screener: staying in Cold leads",
        needsWriterDraft: true,
        invariantState: "human_or_ai_action",
      };
    }
    return {
      moveTo: null,
      clearFollowUp: false,
      nextRead: "after_call",
      labelsAdd: [],
      labelsRemove: [],
      summary: "Call transcript ready: reviewing after-call follow-up",
      needsWriterDraft: true,
      invariantState: "human_or_ai_action",
    };
  }

  // 5. Outbound text or call from Quo (outside board) or manual send from board
  if (event.type === "manual_send" || (event.type === "outbound_message" && event.channel !== "call")) {
    const cursorNodeId = event.type === "manual_send" ? (event.nodeId ?? card.flowNodeId) : card.flowNodeId;
    const next = advanceFlow(
      flow,
      { stage: flowStage, nodeId: cursorNodeId },
      { kind: "text_sent" },
      now,
      card.timezone,
    );
    return transitionFromFlowAction(card, flow, next, now, {
      clearSnooze: true,
      labelsAdd: [{ key: "waiting_on_them" }],
      labelsRemove: ["follow_up_due"],
    });
  }

  if (event.type === "outbound_message" && event.channel === "call") {
    if (event.answered) {
      // Wait for Quo transcript before deciding Cold -> Warm!
      return {
        moveTo: null,
        nextRead: "after_call",
        labelsAdd: [],
        labelsRemove: [],
        summary: "Outbound call ended: waiting for transcript to confirm human vs voicemail",
        needsWriterDraft: false,
        invariantState: "human_or_ai_action",
      };
    }
    if (card.stage === "cold") {
      const callCursor = resolveColdCallCursor(flow, card);
      const next = advanceFlow(
        flow,
        { stage: "cold", nodeId: callCursor },
        { kind: "call_outcome", outcome: "no_answer" },
        now,
        card.timezone,
      );
      return transitionFromFlowAction(card, flow, next, now, {
        summary: "Outbound call unanswered: advancing Cold flow",
      });
    }
    const next = advanceFlow(
      flow,
      { stage: flowStage, nodeId: card.flowNodeId },
      { kind: "text_sent" },
      now,
      card.timezone,
    );
    return transitionFromFlowAction(card, flow, next, now, {
      summary: "Outbound call unanswered: keeping follow-up timer active",
    });
  }

  // 6. Flow wait timer elapsed (ALWAYS paused while snoozed!)
  if (event.type === "wait_elapsed") {
    if (card.snoozed) {
      return {
        moveTo: null,
        labelsAdd: [],
        labelsRemove: [],
        summary: "Flow wait paused while card is snoozed",
        needsWriterDraft: false,
        invariantState: "snoozed",
      };
    }
    const next = advanceFlow(
      flow,
      { stage: flowStage, nodeId: card.flowNodeId },
      { kind: "wait_elapsed" },
      now,
      card.timezone,
    );
    return transitionFromFlowAction(card, flow, next, now);
  }

  // 7. Snooze expired (never drafts prematurely if waiting_on_them or future follow_up_at!)
  if (event.type === "snooze_elapsed") {
    const futureFollowUp = Boolean(card.followUpAt && Date.parse(card.followUpAt) > now.getTime());
    if (card.waitingOnThem || futureFollowUp) {
      return {
        moveTo: null,
        clearSnooze: true,
        nextRead: "",
        labelsAdd: [],
        labelsRemove: [],
        summary: "Snooze cleared: waiting on active follow-up timer",
        needsWriterDraft: false,
        invariantState: "scheduled_wait",
      };
    }
    return {
      moveTo: null,
      clearSnooze: true,
      clearFollowUp: true,
      nextRead: "follow_up",
      labelsAdd: [{ key: "follow_up_due" }],
      labelsRemove: ["waiting_on_them"],
      summary: "Snooze reminder due: drafting follow-up",
      needsWriterDraft: true,
      invariantState: "human_or_ai_action",
    };
  }

  // Unused decision fallback safety
  if (decision && (decision.lowConfidenceReason || decision.needsHuman)) {
    return {
      moveTo: null,
      labelsAdd: [{ key: "needs_attention", reason: decision.lowConfidenceReason ?? "Flagged for human review" }],
      labelsRemove: [],
      summary: decision.lowConfidenceReason ?? "Flagged for human review",
      needsWriterDraft: decision.needsFlexibleReply,
      invariantState: "human_or_ai_action",
    };
  }

  return {
    moveTo: null,
    labelsAdd: [],
    labelsRemove: [],
    summary: "No transition needed",
    needsWriterDraft: false,
    invariantState: "human_or_ai_action",
  };
}
