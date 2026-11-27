import assert from "node:assert/strict";
import test from "node:test";
import { DEFAULT_WORKFLOW_FLOW } from "../.test-dist/workflow-reducer/workflow-flow-schema.js";
import { reduceWorkflowEvent } from "../.test-dist/workflow-reducer/workflow-reducer.js";

const NOW = new Date("2026-11-24T17:00:00.000Z"); // Tue 12:00 PM EST

function makeCard(overrides = {}) {
  return {
    id: "card-1",
    stage: "cold",
    flowNodeId: null,
    followUpAt: null,
    snoozed: false,
    snoozedUntil: null,
    waitingOnThem: false,
    hasLead: true,
    timezone: "America/Toronto",
    createdAt: "2026-11-24T14:30:00.000Z", // 9:30 AM EST (morning)
    ...overrides,
  };
}

test("lead_created routes Cold lead by operating hours (8 AM-6 PM vs after-hours)", () => {
  const inHours = reduceWorkflowEvent(
    makeCard(),
    { type: "lead_created", arrivedAt: "2026-11-24T14:30:00.000Z" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(inHours.flowNodeId, "cold_text_1");
  assert.equal(inHours.invariantState, "human_or_ai_action");

  const afterHours = reduceWorkflowEvent(
    makeCard(),
    { type: "lead_created", arrivedAt: "2026-11-25T03:00:00.000Z" }, // 10 PM EST
    DEFAULT_WORKFLOW_FLOW,
    null,
    new Date("2026-11-25T03:00:00.000Z"),
  );
  assert.equal(afterHours.flowNodeId, "cold_wait_ah_am");
  assert.ok(afterHours.followUpAt);
  assert.equal(afterHours.invariantState, "scheduled_wait");
});

test("call_notes_ready keeps voicemail in Cold and moves confirmed human to Warm", () => {
  const vm = reduceWorkflowEvent(
    makeCard({ stage: "cold", flowNodeId: "cold_call_1" }),
    { type: "call_notes_ready", reachedHuman: false },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(vm.moveTo, null);
  assert.equal(vm.flowNodeId, "cold_text_1");
  assert.equal(vm.nextRead, "first_text");
  assert.equal(vm.needsWriterDraft, true);

  const human = reduceWorkflowEvent(
    makeCard({ stage: "cold", flowNodeId: "cold_call_1" }),
    { type: "call_notes_ready", reachedHuman: true },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(human.moveTo, "warm");
  assert.equal(human.nextRead, "after_call");
  assert.equal(human.clearFollowUp, true);
});

test("manual_send clears snooze and enforces No Dead Card invariant even on null cursor or maybe_reply_lead", () => {
  const legacyCold = reduceWorkflowEvent(
    makeCard({ stage: "cold", flowNodeId: null, snoozed: true, snoozedUntil: "2026-11-25T14:00:00.000Z" }),
    { type: "manual_send" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(legacyCold.clearSnooze, true);
  assert.equal(legacyCold.flowNodeId, "cold_wait_3");
  assert.ok(legacyCold.followUpAt);
  assert.equal(legacyCold.invariantState, "scheduled_wait");

  const maybeLead = reduceWorkflowEvent(
    makeCard({ stage: "maybe", flowNodeId: "maybe_reply_lead" }),
    { type: "manual_send", nodeId: "maybe_reply_lead" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(maybeLead.flowNodeId, "maybe_wait_daily");
  assert.ok(maybeLead.followUpAt);
  assert.equal(maybeLead.invariantState, "scheduled_wait");
});

test("snooze pauses wait_elapsed and snooze_elapsed respects active waiting_on_them / future follow_up_at", () => {
  const paused = reduceWorkflowEvent(
    makeCard({ stage: "warm", flowNodeId: "warm_wait_day", snoozed: true, snoozedUntil: "2026-11-26T14:00:00.000Z" }),
    { type: "wait_elapsed" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(paused.invariantState, "snoozed");
  assert.equal(paused.nextRead, undefined);

  // Just sent a message with a future follow-up: expired snooze must NOT draft prematurely!
  const guarded = reduceWorkflowEvent(
    makeCard({
      stage: "maybe",
      waitingOnThem: true,
      followUpAt: "2026-11-25T15:00:00.000Z",
      snoozedUntil: "2026-11-24T14:00:00.000Z",
    }),
    { type: "snooze_elapsed" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(guarded.clearSnooze, true);
  assert.equal(guarded.needsWriterDraft, false);
  assert.equal(guarded.nextRead, "");

  // Truly due snooze reminder with no active wait -> drafts follow-up!
  const due = reduceWorkflowEvent(
    makeCard({
      stage: "warm",
      waitingOnThem: false,
      followUpAt: null,
      snoozedUntil: "2026-11-24T14:00:00.000Z",
    }),
    { type: "snooze_elapsed" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(due.clearSnooze, true);
  assert.equal(due.nextRead, "follow_up");
  assert.equal(due.needsWriterDraft, true);
});

test("inbound_message on Cold cancels wait & snooze and moves to Warm leads", () => {
  const reply = reduceWorkflowEvent(
    makeCard({ stage: "cold", flowNodeId: "cold_wait_1", followUpAt: "2026-11-24T20:00:00.000Z", snoozed: true }),
    { type: "inbound_message", channel: "sms" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(reply.moveTo, "warm");
  assert.equal(reply.clearFollowUp, true);
  assert.equal(reply.clearSnooze, true);
  assert.equal(reply.nextRead, "lead_replies");
});

test("booking and deal_changed transitions move cards cleanly to terminal stages", () => {
  const booked = reduceWorkflowEvent(
    makeCard({ stage: "warm", flowNodeId: "warm_wait_day" }),
    { type: "appointment_booked", source: "calendar", label: "Thu Nov 26 at 12:15 PM" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(booked.moveTo, "booked");
  assert.equal(booked.flowNodeId, null);
  assert.equal(booked.clearFollowUp, true);
  assert.equal(booked.invariantState, "terminal");

  const wonFromClosed = reduceWorkflowEvent(
    makeCard({ stage: "closed" }),
    { type: "deal_changed", dealState: "job_won" },
    DEFAULT_WORKFLOW_FLOW,
    null,
    NOW,
  );
  assert.equal(wonFromClosed.moveTo, "job_won");
  assert.equal(wonFromClosed.reopen, true);
});
