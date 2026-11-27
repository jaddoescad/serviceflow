import test from "node:test";
import assert from "node:assert/strict";
import {
  DEFAULT_WORKFLOW_FLOW,
  WorkflowFlowGraphSchema,
  autoLayoutStage,
  deriveFlowExecutionSettings,
} from "../.test-dist/workflow-flow/workflow-flow-schema.js";
import {
  advanceFlow,
  computeWaitUntil,
  describeFlowPosition,
  detectVoicemailCall,
  findDeadEndNodeIds,
  getAiStepConstraints,
  previewTextSentFollowUp,
} from "../.test-dist/workflow-flow/workflow-flow-engine.js";

test("DEFAULT_WORKFLOW_FLOW satisfies Zod schema", () => {
  const parsed = WorkflowFlowGraphSchema.safeParse(DEFAULT_WORKFLOW_FLOW);
  assert.equal(parsed.success, true, parsed.success ? "" : JSON.stringify(parsed.error.issues));
});

test("Cold leads texts-only cadence: 2 texts Day 1 (3h apart), 4 daily texts Days 2-5, then Suggest closing", () => {
  const now = new Date("2026-11-20T14:00:00.000Z"); // Friday 9:00 AM EST (within 8 AM - 6 PM)
  const s1 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, now);
  assert.equal(s1.kind, "run_ai");
  assert.equal(s1.node.id, "cold_text_1");
  assert.equal(s1.promptKey, "first_text");
  assert.equal(s1.autoSend, true);

  // Day 1: Wait 3h -> Day 1 follow-up (Text #2)
  const s2 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s1.node.id }, { kind: "text_sent" }, now);
  assert.equal(s2.kind, "schedule_wait");
  assert.equal(s2.node.id, "cold_wait_1");
  assert.equal(s2.waitUntil, "2026-11-20T17:00:00.000Z"); // Friday 12:00 PM EST

  const s3 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s2.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(s3.kind, "run_ai");
  assert.equal(s3.node.id, "cold_text_2");

  // Day 2: Next morning 8:00 AM -> Day 2 follow-up
  const s4 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s3.node.id }, { kind: "text_sent" }, now);
  assert.equal(s4.kind, "schedule_wait");
  assert.equal(s4.node.id, "cold_wait_2");
  assert.equal(s4.waitUntil, "2026-11-21T13:00:00.000Z"); // Saturday 8:00 AM EST

  const s5 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s4.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(s5.kind, "run_ai");
  assert.equal(s5.node.id, "cold_text_3");

  // Days 3, 4, 5 (3 more daily texts = 4 total after Day 1)
  const w3 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s5.node.id }, { kind: "text_sent" }, now);
  assert.equal(w3.node.id, "cold_wait_3");
  const t4 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: w3.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(t4.node.id, "cold_text_4");

  const w4 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: t4.node.id }, { kind: "text_sent" }, now);
  assert.equal(w4.node.id, "cold_wait_4");
  const t5 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: w4.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(t5.node.id, "cold_text_5");

  const w5 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: t5.node.id }, { kind: "text_sent" }, now);
  assert.equal(w5.node.id, "cold_wait_5");
  const t6 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: w5.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(t6.node.id, "cold_text_6");

  // After Day 5 with no reply -> Suggest closing (autoSend: false, never auto-closes silently)
  const wClose = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: t6.node.id }, { kind: "text_sent" }, now);
  assert.equal(wClose.node.id, "cold_wait_close");
  const suggestClose = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: wClose.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(suggestClose.kind, "run_ai");
  assert.equal(suggestClose.node.id, "cold_suggest_close");
  assert.equal(suggestClose.autoSend, false);
});

test("Cold leads late-afternoon text snaps 3h wait past 6 PM close to tomorrow 8:00 AM", () => {
  const fivePm = new Date("2026-11-20T22:00:00.000Z"); // Friday 5:00 PM EST (within 8 AM - 6 PM)
  const s1 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, fivePm);
  assert.equal(s1.kind, "run_ai");
  assert.equal(s1.node.id, "cold_text_1");

  // 5:00 PM + 3h = 8:00 PM (past 6 PM close) -> snaps to Saturday 8:00 AM EST
  const s2 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s1.node.id }, { kind: "text_sent" }, fivePm);
  assert.equal(s2.kind, "schedule_wait");
  assert.equal(s2.node.id, "cold_wait_1");
  assert.equal(s2.waitUntil, "2026-11-21T13:00:00.000Z"); // Saturday 8:00 AM EST
});

test("Cold leads after-hours arrival (6 PM - 8 AM) waits until 8:00 AM -> First text", () => {
  const night = new Date("2026-11-21T02:30:00.000Z"); // Friday 9:30 PM EST (After hours)
  const s1 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, night);
  assert.equal(s1.kind, "schedule_wait");
  assert.equal(s1.node.id, "cold_wait_ah_am");
  assert.equal(s1.waitUntil, "2026-11-21T13:00:00.000Z"); // Saturday 8:00 AM EST

  // Early AM after-hours (2:00 AM EST, 6h before 8 AM) wakes up same morning at 8:00 AM EST
  const earlyAm = new Date("2026-11-21T07:00:00.000Z"); // Saturday 2:00 AM EST
  const sEarly = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: null }, { kind: "enter_stage" }, earlyAm);
  assert.equal(sEarly.kind, "schedule_wait");
  assert.equal(sEarly.waitUntil, "2026-11-21T13:00:00.000Z"); // Saturday 8:00 AM EST

  // Next morning 8 AM -> First text
  const s2 = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "cold", nodeId: s1.node.id }, { kind: "wait_elapsed" }, night);
  assert.equal(s2.kind, "run_ai");
  assert.equal(s2.node.id, "cold_text_1");
});

test("Maybe lead loops back to Sort message on reply and autoLayoutStage handles cycles", () => {
  const clarified = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "maybe", nodeId: "maybe_sort" },
    { kind: "ai_path_selected", pathId: "unclear" },
  );
  assert.equal(clarified.kind, "run_ai");
  assert.equal(clarified.node.id, "maybe_reply_unclear");

  // When they reply after Clarifying text, it loops back to Sort message
  const looped = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "maybe", nodeId: "maybe_reply_unclear" },
    { kind: "inbound_reply" },
  );
  assert.equal(looped.kind, "run_ai");
  assert.equal(looped.node.id, "maybe_sort");

  // autoLayoutStage keeps Sort message above Clarifying text despite the loop edge
  const arranged = autoLayoutStage(DEFAULT_WORKFLOW_FLOW.stages.maybe);
  const sortNode = arranged.nodes.find((n) => n.id === "maybe_sort");
  const unclearNode = arranged.nodes.find((n) => n.id === "maybe_reply_unclear");
  assert.ok(sortNode && unclearNode);
  assert.ok(sortNode.position.y < unclearNode.position.y);
});

test("Cold leads interrupt: any reply at any wait cancels wait and moves to Warm leads", () => {
  const res = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "cold", nodeId: "cold_wait_1" },
    { kind: "inbound_reply" },
  );
  assert.equal(res.kind, "move_stage");
  assert.equal(res.targetStage, "warm");
});

test("Warm leads AI router enforces configured paths and customer-named timing", () => {
  const now = new Date("2026-11-19T15:00:00.000Z");

  // Agreed to a time -> Booked
  const booked = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "warm", nodeId: "warm_router" },
    { kind: "ai_path_selected", pathId: "agreed_time" },
    now,
  );
  assert.equal(booked.kind, "move_stage");
  assert.equal(booked.targetStage, "booked");

  // Will send photos -> Wait 48h -> Photo nudge
  const waitPhotos = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "warm", nodeId: "warm_router" },
    { kind: "ai_path_selected", pathId: "will_send_photos" },
    now,
  );
  assert.equal(waitPhotos.kind, "schedule_wait");
  assert.equal(waitPhotos.waitUntil, "2026-11-21T15:00:00.000Z");

  // Reach out later honors customer-named date
  const customerDate = "2026-12-01T14:00:00.000Z";
  const snooze = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "warm", nodeId: "warm_router" },
    { kind: "ai_path_selected", pathId: "reach_out_later", customerNamedIso: customerDate },
    now,
  );
  assert.equal(snooze.kind, "schedule_wait");
  assert.equal(snooze.waitUntil, customerDate);

  // Disallowed path is rejected
  const invalid = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "warm", nodeId: "warm_router" },
    { kind: "ai_path_selected", pathId: "invented_by_ai" },
    now,
  );
  assert.equal(invalid.kind, "noop");
});

test("Warm leads follow-up sequences loop daily until closed or snoozed, and stop if no edge exists", () => {
  const now = new Date("2026-11-19T15:00:00.000Z");

  // Address missing -> Ask for address -> Wait 24h -> Address follow-up -> Wait 1d -> Daily follow-up -> repeats daily
  const askAddr = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "warm", nodeId: "warm_router" },
    { kind: "ai_path_selected", pathId: "address_missing" },
    now,
  );
  assert.equal(askAddr.kind, "run_ai");
  assert.equal(askAddr.node.id, "warm_ask_address");

  const waitAddr = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: askAddr.node.id }, { kind: "text_sent" }, now);
  assert.equal(waitAddr.kind, "schedule_wait");
  assert.equal(waitAddr.node.id, "warm_wait_addr");

  const nudgeAddr = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: waitAddr.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(nudgeAddr.kind, "run_ai");
  assert.equal(nudgeAddr.node.id, "warm_nudge_addr");

  const waitDaily = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: nudgeAddr.node.id }, { kind: "text_sent" }, now);
  assert.equal(waitDaily.kind, "schedule_wait");
  assert.equal(waitDaily.node.id, "warm_wait_daily");

  const dailyFu = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: waitDaily.node.id }, { kind: "wait_elapsed" }, now);
  assert.equal(dailyFu.kind, "run_ai");
  assert.equal(dailyFu.node.id, "warm_fu_daily");

  const loopAgain = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: dailyFu.node.id }, { kind: "text_sent" }, now);
  assert.equal(loopAgain.kind, "schedule_wait");
  assert.equal(loopAgain.node.id, "warm_wait_daily");

  // Snooze to customer date -> Check-in text when date arrives
  const checkin = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: "warm_snooze" }, { kind: "wait_elapsed" }, now);
  assert.equal(checkin.kind, "run_ai");
  assert.equal(checkin.node.id, "warm_snooze_checkin");

  // Needs a person has NO outgoing edge -> noop (nothing happens under the hood)
  const handoffStop = advanceFlow(DEFAULT_WORKFLOW_FLOW, { stage: "warm", nodeId: "warm_handoff" }, { kind: "text_sent" }, now);
  assert.equal(handoffStop.kind, "noop");
});

test("deriveFlowExecutionSettings & getAiStepConstraints stay in sync with graph", () => {
  const derived = deriveFlowExecutionSettings(DEFAULT_WORKFLOW_FLOW);
  assert.equal(derived.coldTextCount, 7);
  assert.ok(derived.autoSteps.includes("first_text"));
  assert.ok(derived.autoSteps.includes("follow_up"));

  const warmConstraints = getAiStepConstraints(DEFAULT_WORKFLOW_FLOW, "warm", "lead_replies");
  assert.equal(warmConstraints.allowedPaths.length, 8);
  assert.equal(warmConstraints.aiNeverSetsTiming, true);

  // Re-reading a card sitting on a wait node walks FORWARD (cold_wait_3 -> cold_text_4), never backwards
  const forwardFromWait = getAiStepConstraints(DEFAULT_WORKFLOW_FLOW, "cold", "follow_up", "cold_wait_3");
  assert.equal(forwardFromWait.nodeId, "cold_text_4");

  const arranged = autoLayoutStage(DEFAULT_WORKFLOW_FLOW.stages.warm);
  assert.equal(arranged.nodes.length, DEFAULT_WORKFLOW_FLOW.stages.warm.nodes.length);
  assert.equal(arranged.edges.length, DEFAULT_WORKFLOW_FLOW.stages.warm.edges.length);

  // computeWaitUntil respects operating hours (8 AM - 6 PM): 7:00 AM + 24h -> tomorrow 8:00 AM EST
  const next = computeWaitUntil({ mode: "hours", value: 24, respectQuietHours: true }, new Date("2026-11-19T14:00:00.000Z"));
  assert.equal(next, "2026-11-20T14:00:00.000Z"); // 9:00 AM EST -> tomorrow 9:00 AM EST
});

test("detectVoicemailCall catches carrier voicemail, personal voicemail, and call screeners without flagging real calls", () => {
  // Carrier voicemail (Simone Jess real transcript)
  assert.equal(
    detectVoicemailCall(
      "Them: Has been forwarded to voice mail.\nThem: The person you're trying to reach is not available.\nThem: At the tone, please record your message.\nUs: Hey there.\nUs: This is Asma from Acme Services.",
    ),
    true,
  );
  // Google Call Screen (no real conversation after screening)
  assert.equal(
    detectVoicemailCall(
      "Them: Hi.\nThem: If you record your name and reason for calling, I'll see if this person is available.\nUs: This is Asma from Acme Services.\nThem: Thanks.",
    ),
    true,
  );
  // Personal voicemail greeting
  assert.equal(
    detectVoicemailCall(
      "Them: Hi. It's Jan. I can't take the call right now. So please leave your name and number.\nUs: Hey Jan, calling from Acme Services.",
    ),
    true,
  );
  // French voicemail
  assert.equal(
    detectVoicemailCall("Them: Vous avez joint la boîte vocale. Laissez un message après le bip.\nUs: Bonjour."),
    true,
  );
  // Real human conversation (Anne)
  assert.equal(
    detectVoicemailCall(
      "Them: Hello?\nUs: Hi, Anne. This is Asma from Acme Services. Do you have a minute?\nThem: Yes. I do.\nUs: Perfect, I wanted to check in on your project.",
    ),
    false,
  );
  // Real human conversation (Kim)
  assert.equal(
    detectVoicemailCall(
      "Them: Hello?\nUs: Hi, Kim. This is Asma from Acme Services.\nThem: Hi, how are you?\nUs: Very good, thanks!",
    ),
    false,
  );
});

test("Flow safeguards: maybe_reply_lead loops on no reply, null cursor falls back to stage daily wait, and dead ends are flagged", () => {
  const now = new Date("2026-11-24T17:00:00.000Z");

  // 1. maybe_reply_lead no longer dead-ends on text_sent: schedules maybe_wait_daily
  const afterMaybeLeadText = advanceFlow(
    DEFAULT_WORKFLOW_FLOW,
    { stage: "maybe", nodeId: "maybe_reply_lead" },
    { kind: "text_sent" },
    now,
  );
  assert.equal(afterMaybeLeadText.kind, "schedule_wait");
  assert.equal(afterMaybeLeadText.node.id, "maybe_wait_daily");

  // 2. Legacy card with null flowNodeId still schedules the stage's visible default follow-up wait
  for (const [stage, expectedWaitId] of [
    ["maybe", "maybe_wait_daily"],
    ["cold", "cold_wait_3"],
    ["warm", "warm_wait_daily"],
  ]) {
    const fallback = advanceFlow(
      DEFAULT_WORKFLOW_FLOW,
      { stage, nodeId: null },
      { kind: "text_sent" },
      now,
    );
    assert.equal(fallback.kind, "schedule_wait");
    assert.equal(fallback.node.id, expectedWaitId);
  }

  // 3. Default flow has zero dead-end automated nodes across all 4 stages
  for (const stageId of ["maybe", "cold", "warm", "booked"]) {
    const dead = findDeadEndNodeIds(DEFAULT_WORKFLOW_FLOW.stages[stageId]);
    assert.equal(dead.size, 0, `Expected 0 dead ends in ${stageId}, got ${[...dead].join(", ")}`);
  }

  // Removing outgoing edges from a text node triggers the dead-end indicator
  const brokenStage = {
    ...DEFAULT_WORKFLOW_FLOW.stages.maybe,
    edges: DEFAULT_WORKFLOW_FLOW.stages.maybe.edges.filter((e) => e.source !== "maybe_reply_lead"),
  };
  const deadAfterBreak = findDeadEndNodeIds(brokenStage);
  assert.equal(deadAfterBreak.has("maybe_reply_lead"), true);
});

test("Maybe lead Clarifying text enters Wait 1 day -> Daily follow-up loop even if replied edge is listed first", () => {
  const now = new Date("2026-11-24T15:00:00.000Z");
  // Simulate an older saved graph where e_m7 ("replied") precedes e_m8 ("no_reply")
  const legacyOrderFlow = structuredClone(DEFAULT_WORKFLOW_FLOW);
  legacyOrderFlow.stages.maybe.edges = [
    ...legacyOrderFlow.stages.maybe.edges.filter((e) => e.id !== "e_m7" && e.id !== "e_m8"),
    { id: "e_m7", source: "maybe_reply_unclear", target: "maybe_sort", pathId: "replied", label: "They reply" },
    { id: "e_m8", source: "maybe_reply_unclear", target: "maybe_wait_daily", pathId: "no_reply", label: "No reply" },
  ];

  const afterClarify = advanceFlow(
    legacyOrderFlow,
    { stage: "maybe", nodeId: "maybe_reply_unclear" },
    { kind: "text_sent" },
    now,
  );
  assert.equal(afterClarify.kind, "schedule_wait");
  assert.equal(afterClarify.node.id, "maybe_wait_daily");
  assert.equal(afterClarify.waitUntil, "2026-11-25T15:00:00.000Z");

  const dailyFu = advanceFlow(
    legacyOrderFlow,
    { stage: "maybe", nodeId: afterClarify.node.id },
    { kind: "wait_elapsed" },
    now,
  );
  assert.equal(dailyFu.kind, "run_ai");
  assert.equal(dailyFu.node.id, "maybe_fu_daily");
  assert.equal(dailyFu.promptKey, "follow_up");

  const loopAgain = advanceFlow(
    legacyOrderFlow,
    { stage: "maybe", nodeId: dailyFu.node.id },
    { kind: "text_sent" },
    now,
  );
  assert.equal(loopAgain.kind, "schedule_wait");
  assert.equal(loopAgain.node.id, "maybe_wait_daily");

  // describeFlowPosition exposes in-flow vs off-flow clearly
  assert.deepEqual(describeFlowPosition(legacyOrderFlow, "maybe", "maybe_reply_unclear"), {
    inFlow: true,
    nodeLabel: "Clarifying text",
    nodeKind: "text",
    nextLabel: "Wait 1 day",
  });
  assert.deepEqual(describeFlowPosition(legacyOrderFlow, "maybe", "maybe_wait_daily"), {
    inFlow: true,
    nodeLabel: "Wait 1 day",
    nodeKind: "wait",
    nextLabel: "Daily follow-up",
  });
  assert.deepEqual(describeFlowPosition(legacyOrderFlow, "maybe", null), {
    inFlow: false,
    nodeLabel: null,
    nodeKind: null,
    nextLabel: null,
  });
});

test("Operating hours (8 AM - 6 PM) snaps late sends to tomorrow 8 AM, never schedules 30m later, and previews cleanly", () => {
  // Sending at 8:28 AM EST with next_day @ 8 AM schedules TOMORROW 8:00 AM, never today
  const earlyMorningSend = new Date("2026-11-25T13:28:00.000Z");
  const nextFrom828 = computeWaitUntil(
    { mode: "next_day", weekdayHour: 8, respectQuietHours: true },
    earlyMorningSend,
    null,
    "America/Toronto",
  );
  assert.equal(nextFrom828, "2026-11-26T13:00:00.000Z");

  // Sending at 5:00 PM EST with 1-day wait snaps to TOMORROW 8:00 AM (not 5:00 PM)
  const fivePm = new Date("2026-11-25T22:00:00.000Z");
  assert.equal(
    computeWaitUntil({ mode: "days", value: 1, respectQuietHours: true }, fivePm, null, "America/Toronto"),
    "2026-11-26T13:00:00.000Z",
  );

  // Sending at 5:00 PM EST with 3h Day-1 wait snaps past 6 PM close to TOMORROW 8:00 AM
  assert.equal(
    computeWaitUntil({ mode: "hours", value: 3, respectQuietHours: true }, fivePm, null, "America/Toronto"),
    "2026-11-26T13:00:00.000Z",
  );

  // Overnight at 2:00 AM EST (6h before 8 AM) wakes up same morning at 8:00 AM
  const twoAm = new Date("2026-11-25T07:00:00.000Z");
  assert.equal(
    computeWaitUntil({ mode: "next_day", weekdayHour: 8, respectQuietHours: true }, twoAm, null, "America/Toronto"),
    "2026-11-25T13:00:00.000Z",
  );

  // Pre-send preview on cold_text_2 at 8:28 AM shows tomorrow 8 AM and Day 2 follow-up
  const preview = previewTextSentFollowUp(
    DEFAULT_WORKFLOW_FLOW,
    "cold",
    "cold_text_2",
    earlyMorningSend,
    "America/Toronto",
  );
  assert.equal(preview.waitUntil, "2026-11-26T13:00:00.000Z");
  assert.equal(preview.nextStepLabel, "Day 2 follow-up");

  // Pre-send preview on cold_text_1 at 9:00 AM shows 3h wait and Day 1 follow-up
  const nineAm = new Date("2026-11-25T14:00:00.000Z");
  const firstTextPreview = previewTextSentFollowUp(
    DEFAULT_WORKFLOW_FLOW,
    "cold",
    "cold_text_1",
    nineAm,
    "America/Toronto",
  );
  assert.equal(firstTextPreview.waitUntil, "2026-11-25T17:00:00.000Z");
  assert.equal(firstTextPreview.nextStepLabel, "Day 1 follow-up");
});
