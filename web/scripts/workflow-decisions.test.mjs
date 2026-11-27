import assert from "node:assert/strict";
import test from "node:test";
import {
  checkDecisionConfidence,
  evaluateCardDecision,
  evaluateSortDecision,
  parseDecisionAnswer,
} from "../.test-dist/workflow-decisions/workflow-decisions.js";
import {
  callGeminiJson,
  runGeminiToolLoop,
} from "../.test-dist/workflow-decisions/gemini.js";

function mockJsonResponse(body, status = 200) {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  };
}

test("parseDecisionAnswer handles Gemini noul, choice/selected_option, and score shapes", () => {
  const noul = parseDecisionAnswer(
    { type: "noul", instructions: "Human?" },
    { type: "noul", noul: 0.04, confidence: 0.96 },
  );
  assert.equal(noul.type, "noul");
  assert.equal(noul.value, false);
  assert.equal(noul.probability, 0.04);

  const choice = parseDecisionAnswer(
    { type: "choice", instructions: "Route", criteria: { a: "A", b: "B" } },
    { type: "choice", selected_option: "b", probabilities: { a: 0.12, b: 0.88 }, confidence: 0.88 },
  );
  assert.equal(choice.type, "choice");
  assert.equal(choice.value, "b");
  assert.equal(choice.confidence, 0.88);
});

test("evaluateSortDecision protects against low-confidence destructive verdicts", async () => {
  process.env.GEMINI_API_KEY = "test-key";
  let seenUrl = "";
  let seenKey = "";
  const res = await evaluateSortDecision({
    context: { conversation: [{ from: "them", text: "Hi" }] },
    mode: "maybe_lead",
    threshold: 0.72,
    fetchImpl: async (url, init) => {
      seenUrl = String(url);
      seenKey = init.headers["x-goog-api-key"];
      return mockJsonResponse({
        answers: {
          verdict: {
            type: "choice",
            choice: "not_a_lead",
            confidence: 0.58,
            probabilities: { not_a_lead: 0.58, unclear: 0.35, lead: 0.07 },
          },
          needs_human: { type: "noul", noul: 0.2, confidence: 0.8 },
        },
        usage: { total_input_tokens: 95, output_tokens: 0 },
      });
    },
  });

  assert.equal(seenUrl, "https://generativelanguage.googleapis.com/v1beta/decisions");
  assert.equal(seenKey, "test-key");
  // Low confidence on not_a_lead must downgrade safely to unclear instead of closing!
  assert.equal(res.verdict, "unclear");
  assert.ok(res.lowConfidenceReason?.includes("58%"));
  assert.equal(res.telemetry.inputTokens, 95);
});

test("evaluateCardDecision obeys Flow Text blocks without asking action, and turns split router probabilities into multi-option drafts", async () => {
  process.env.GEMINI_API_KEY = "test-key";

  // 1. Flow Text block (Cold voicemail after_call): never asks action, always drafts text
  let textStepBody = null;
  const textStepRes = await evaluateCardDecision({
    context: { stage: "cold", conversation: [{ from: "them", text: "Voicemail..." }] },
    step: "after_call",
    stage: "cold",
    isTextStep: true,
    allowedPaths: [],
    settableLabels: [{ key: "urgent", name: "Urgent", when: "Customer needs work this week" }],
    fetchImpl: async (_url, init) => {
      textStepBody = JSON.parse(init.body);
      return mockJsonResponse({
        answers: {
          close_reason: { type: "choice", choice: "none", confidence: 0.99 },
          call_reached_human: { type: "noul", noul: 0.02, confidence: 0.98 },
          thinks_estimate_booked: { type: "noul", noul: 0.01, confidence: 0.99 },
          needs_human: { type: "noul", noul: 0.08, confidence: 0.92 },
          needs_flexible_reply: { type: "noul", noul: 0.1, confidence: 0.9 },
          label__urgent: { type: "noul", noul: 0.88, confidence: 0.88 },
        },
        usageMetadata: { inputTokenCount: 210, outputTokenCount: 0 },
      });
    },
  });

  assert.equal(textStepBody.model, "gemini-decision-1");
  assert.equal(textStepBody.questions.action, undefined);
  assert.ok(textStepBody.questions.call_reached_human);
  assert.equal(textStepRes.action, "text");
  assert.equal(textStepRes.callReachedHuman, false);
  assert.equal(textStepRes.lowConfidenceReason, null);
  assert.equal(textStepRes.holdAutoSend, false);
  assert.deepEqual(textStepRes.labelsToAdd, ["urgent"]);

  // 2. AI Router block with split probabilities (none 65% vs text 34%, asked_question 64% vs open_day 36%):
  // Never blocks with lowConfidenceReason — drafts multi-option texts and holds auto-send for human pick!
  const splitRes = await evaluateCardDecision({
    context: { stage: "warm", conversation: [{ from: "them", text: "Maybe Thursday, how much?" }] },
    step: "lead_replies",
    stage: "warm",
    isTextStep: false,
    allowedPaths: [
      { id: "open_day", label: "Open to a day", description: "Named a day" },
      { id: "asked_question", label: "Asked a question", description: "Asked a question" },
    ],
    settableLabels: [],
    threshold: 0.72,
    fetchImpl: async () =>
      mockJsonResponse({
        answers: {
          action: { type: "choice", choice: "none", confidence: 0.65, probabilities: { none: 0.65, text: 0.34 } },
          close_reason: { type: "choice", choice: "none", confidence: 0.99 },
          flow_path: { type: "choice", choice: "asked_question", confidence: 0.64, probabilities: { asked_question: 0.64, open_day: 0.36 } },
          thinks_estimate_booked: { type: "noul", noul: 0.01, confidence: 0.99 },
          needs_human: { type: "noul", noul: 0.2, confidence: 0.8 },
          needs_flexible_reply: { type: "noul", noul: 0.85, confidence: 0.85 },
        },
        usageMetadata: { inputTokenCount: 220, outputTokenCount: 0 },
      }),
  });

  assert.equal(splitRes.action, "text");
  assert.equal(splitRes.lowConfidenceReason, null);
  assert.equal(splitRes.holdAutoSend, true);
  assert.equal(splitRes.topPaths.length, 2);
  assert.equal(splitRes.topPaths[0].id, "asked_question");
  assert.equal(splitRes.topPaths[1].id, "open_day");
});

test("checkDecisionConfidence passes above threshold and reports runner-up below threshold", () => {
  const ok = checkDecisionConfidence(
    { type: "choice", value: "open_day", confidence: 0.89, probabilities: { open_day: 0.89, asked_question: 0.11 } },
    "flow path",
    0.72,
  );
  assert.equal(ok.confident, true);
  assert.equal(ok.lowConfidenceReason, null);

  const low = checkDecisionConfidence(
    { type: "choice", value: "open_day", confidence: 0.61, probabilities: { open_day: 0.61, asked_question: 0.39 } },
    "flow path",
    0.72,
  );
  assert.equal(low.confident, false);
  assert.ok(low.lowConfidenceReason?.includes("open_day 61% vs asked_question 39%"));
});

test("callGeminiJson parses structured JSON response and records token metadata", async () => {
  process.env.GEMINI_API_KEY = "test-key";
  const result = await callGeminiJson({
    system: "Draft a short reply.",
    input: { msg: "Hi" },
    schema: { type: "object", required: ["message"], properties: { message: { type: "string" } } },
    fetchImpl: async () =>
      mockJsonResponse({
        candidates: [{ content: { role: "model", parts: [{ text: '{"message":"Heyy! Happy to help 🙂"}' }] } }],
        usageMetadata: { promptTokenCount: 50, candidatesTokenCount: 12 },
      }),
  });
  assert.equal(result.data.message, "Heyy! Happy to help 🙂");
  assert.equal(result.inputTokens, 50);
  assert.equal(result.outputTokens, 12);
});

test("runGeminiToolLoop executes tools, preserves thoughtSignature, and returns final text", async () => {
  process.env.GEMINI_API_KEY = "test-key";
  let turn = 0;
  let seenTurn2Body = null;
  const calledTools = [];

  const res = await runGeminiToolLoop({
    system: "You are a calculator assistant.",
    history: [{ role: "user", content: "Add Kitchen 12x14" }],
    tools: [
      {
        name: "add_room",
        description: "Add a room",
        parametersJsonSchema: { type: "object", properties: { name: { type: "string" } }, required: ["name"] },
        execute: async ({ name }) => `Added ${name}. Total $450.`,
      },
    ],
    onToolCall: (name, args) => calledTools.push({ name, args }),
    fetchImpl: async (_url, init) => {
      turn += 1;
      const body = JSON.parse(init.body);
      if (turn === 1) {
        return mockJsonResponse({
          candidates: [
            {
              content: {
                role: "model",
                parts: [
                  {
                    thoughtSignature: "sig_abc_123",
                    functionCall: { id: "fc_1", name: "add_room", args: { name: "Kitchen" } },
                  },
                ],
              },
            },
          ],
          usageMetadata: { promptTokenCount: 100, candidatesTokenCount: 15 },
        });
      }
      seenTurn2Body = body;
      return mockJsonResponse({
        candidates: [
          {
            content: {
              role: "model",
              parts: [{ text: "Added Kitchen — total is $450 pre-HST." }],
            },
          },
        ],
        usageMetadata: { promptTokenCount: 140, candidatesTokenCount: 12 },
      });
    },
  });

  assert.equal(res.maxTurnsExceeded, false);
  assert.equal(res.turns, 2);
  assert.equal(res.text, "Added Kitchen — total is $450 pre-HST.");
  assert.deepEqual(calledTools, [{ name: "add_room", args: { name: "Kitchen" } }]);
  // Ensure thoughtSignature round-tripped back to Gemini on turn 2.
  const modelTurn = seenTurn2Body.contents.find((c) => c.role === "model");
  assert.equal(modelTurn.parts[0].thoughtSignature, "sig_abc_123");
  assert.equal(res.inputTokens, 240);
  assert.equal(res.outputTokens, 27);
});
