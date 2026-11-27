/**
 * Gemini Decisions API client (`POST /v1beta/decisions`, model `gemini-decision-1`).
 *
 * Separates fast, calibrated classification/routing (~150-250ms, 0 output tokens)
 * from generative SMS drafting (`gemini.ts`).
 *
 * Supports:
 * - `noul`: calibrated yes/no probability (0.01 - 0.99)
 * - `choice`: single-select classification over explicit criteria with full probability distribution
 * - `score`: ordered rubric rating
 */

import type { FlowPathOption } from "./workflow-flow-schema";

const GEMINI_DECISIONS_URL = "https://generativelanguage.googleapis.com/v1beta/decisions";

export const DEFAULT_DECISION_MODEL = "gemini-decision-1";

export function decisionModel(): string {
  return process.env.GEMINI_DECISION_MODEL?.trim() || DEFAULT_DECISION_MODEL;
}

export function confidenceThreshold(): number {
  const raw = Number(process.env.DECISION_CONFIDENCE_THRESHOLD);
  if (!Number.isNaN(raw) && raw >= 0.4 && raw <= 0.98) return raw;
  return 0.72;
}

export type DecisionQuestion =
  | {
      type: "noul";
      instructions: string;
      criteria?: { true_description?: string; false_description?: string };
    }
  | {
      type: "choice";
      instructions: string;
      criteria: Record<string, string>;
    }
  | {
      type: "score";
      instructions: string;
      criteria: Record<string, string>;
    };

export type NoulAnswer = {
  type: "noul";
  value: boolean;
  probability: number;
  confidence: number;
};

export type ChoiceAnswer = {
  type: "choice";
  value: string;
  confidence: number;
  probabilities: Record<string, number>;
};

export type ScoreAnswer = {
  type: "score";
  score: number;
  confidence: number;
  probabilities: Record<string, number>;
};

export type DecisionAnswer = NoulAnswer | ChoiceAnswer | ScoreAnswer;

export type DecisionsCallResult = {
  model: string;
  latencyMs: number;
  inputTokens: number | null;
  answers: Record<string, DecisionAnswer>;
};

type RawDecisionAnswer = {
  type?: string;
  noul?: number;
  probability?: number;
  value?: unknown;
  choice?: string;
  selected_option?: string;
  answer?: string;
  score?: number;
  confidence?: number;
  probabilities?: Record<string, number> | Array<{ value: string; probability: number }>;
};

type RawDecisionsResponse = {
  answers?: Record<string, RawDecisionAnswer>;
  usage?: { total_input_tokens?: number; input_tokens?: number; output_tokens?: number };
  usageMetadata?: { inputTokenCount?: number; promptTokenCount?: number; outputTokenCount?: number };
  error?: { code?: number; message?: string; status?: string };
};

const isRetryable = (status: number, msg: string) =>
  status === 429 ||
  status === 500 ||
  status === 502 ||
  status === 503 ||
  status === 504 ||
  /overloaded|unavailable|try again|rate limit|quota/i.test(msg);

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

function normalizeProbabilities(
  raw: RawDecisionAnswer["probabilities"],
): Record<string, number> {
  if (!raw) return {};
  if (Array.isArray(raw)) {
    const map: Record<string, number> = {};
    for (const item of raw) {
      if (item && typeof item.value === "string" && typeof item.probability === "number") {
        map[item.value] = item.probability;
      }
    }
    return map;
  }
  const map: Record<string, number> = {};
  for (const [k, v] of Object.entries(raw)) {
    if (typeof v === "number" && !Number.isNaN(v)) map[k] = v;
  }
  return map;
}

export function parseDecisionAnswer(question: DecisionQuestion, raw: RawDecisionAnswer | undefined): DecisionAnswer | null {
  if (!raw || typeof raw !== "object") return null;

  if (question.type === "noul") {
    const prob =
      typeof raw.noul === "number"
        ? raw.noul
        : typeof raw.probability === "number"
          ? raw.probability
          : typeof raw.value === "boolean"
            ? (raw.value ? 0.9 : 0.1)
            : null;
    if (prob === null || Number.isNaN(prob)) return null;
    const clamped = Math.max(0, Math.min(1, prob));
    const confidence =
      typeof raw.confidence === "number" && !Number.isNaN(raw.confidence)
        ? Math.max(0, Math.min(1, raw.confidence))
        : Math.max(clamped, 1 - clamped);
    return {
      type: "noul",
      value: clamped >= 0.5,
      probability: clamped,
      confidence,
    };
  }

  if (question.type === "choice") {
    const probabilities = normalizeProbabilities(raw.probabilities);
    const keys = Object.keys(question.criteria);
    let selected =
      (typeof raw.choice === "string" && raw.choice) ||
      (typeof raw.selected_option === "string" && raw.selected_option) ||
      (typeof raw.answer === "string" && raw.answer) ||
      (typeof raw.value === "string" && raw.value) ||
      "";
    if (!selected || !keys.includes(selected)) {
      const top = Object.entries(probabilities)
        .filter(([k]) => keys.includes(k))
        .sort((a, b) => b[1] - a[1])[0];
      selected = top?.[0] ?? keys[0] ?? "";
    }
    const topProb = probabilities[selected];
    const confidence =
      typeof raw.confidence === "number" && !Number.isNaN(raw.confidence)
        ? Math.max(0, Math.min(1, raw.confidence))
        : typeof topProb === "number"
          ? Math.max(0, Math.min(1, topProb))
          : 0.5;
    return {
      type: "choice",
      value: selected,
      confidence,
      probabilities,
    };
  }

  // score
  const probabilities = normalizeProbabilities(raw.probabilities);
  const score = typeof raw.score === "number" && !Number.isNaN(raw.score) ? raw.score : 0;
  const confidence =
    typeof raw.confidence === "number" && !Number.isNaN(raw.confidence)
      ? Math.max(0, Math.min(1, raw.confidence))
      : 0.5;
  return {
    type: "score",
    score,
    confidence,
    probabilities,
  };
}

/**
 * Low-level call to `POST https://generativelanguage.googleapis.com/v1beta/decisions`.
 */
export async function callGeminiDecisions(options: {
  input: string | Record<string, unknown>;
  questions: Record<string, DecisionQuestion>;
  model?: string;
  fetchImpl?: typeof fetch;
}): Promise<DecisionsCallResult> {
  const key = process.env.GEMINI_API_KEY?.trim();
  if (!key) throw new Error("GEMINI_API_KEY is not set.");

  const useModel = options.model ?? decisionModel();
  const fetchFn = options.fetchImpl ?? fetch;
  const inputPayload = typeof options.input === "string" ? options.input : JSON.stringify(options.input);
  const startedAt = Date.now();
  let lastError = "Gemini Decisions API failed.";

  for (const delayMs of [0, 500]) {
    if (delayMs) await sleep(delayMs);
    let response: Response;
    try {
      response = await fetchFn(GEMINI_DECISIONS_URL, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": key,
        },
        body: JSON.stringify({
          model: useModel,
          input: inputPayload,
          questions: options.questions,
        }),
        cache: "no-store",
      });
    } catch (reason) {
      lastError = reason instanceof Error ? reason.message : "Decisions API network error.";
      continue;
    }

    const json = (await response.json().catch(() => null)) as RawDecisionsResponse | null;
    if (!response.ok) {
      lastError = json?.error?.message ?? `Decisions API failed (${response.status}).`;
      if (isRetryable(response.status, lastError)) continue;
      throw new Error(lastError);
    }

    const rawAnswers = json?.answers ?? {};
    const answers: Record<string, DecisionAnswer> = {};
    for (const [name, q] of Object.entries(options.questions)) {
      const parsed = parseDecisionAnswer(q, rawAnswers[name]);
      if (parsed) answers[name] = parsed;
    }

    return {
      model: useModel,
      latencyMs: Date.now() - startedAt,
      inputTokens:
        json?.usage?.total_input_tokens ??
        json?.usage?.input_tokens ??
        json?.usageMetadata?.inputTokenCount ??
        json?.usageMetadata?.promptTokenCount ??
        null,
      answers,
    };
  }

  throw new Error(lastError);
}

/**
 * Formats the top-2 options of a `choice` answer for transparent trail logging & UI pills.
 */
export function topChoiceBreakdown(answer: ChoiceAnswer): Array<{ value: string; probability: number }> {
  const entries = Object.entries(answer.probabilities).sort((a, b) => b[1] - a[1]);
  if (entries.length) {
    return entries.slice(0, 2).map(([value, probability]) => ({ value, probability }));
  }
  return [{ value: answer.value, probability: answer.confidence }];
}

export function checkDecisionConfidence(
  answer: ChoiceAnswer | null,
  label: string,
  threshold: number = confidenceThreshold(),
): { confident: boolean; lowConfidenceReason: string | null } {
  if (!answer) return { confident: true, lowConfidenceReason: null };
  if (answer.confidence >= threshold) return { confident: true, lowConfidenceReason: null };
  const top = topChoiceBreakdown(answer);
  const summary = top
    .map((item) => `${item.value} ${Math.round(item.probability * 100)}%`)
    .join(" vs ");
  return {
    confident: false,
    lowConfidenceReason: `Low confidence on ${label} (${Math.round(answer.confidence * 100)}% < ${Math.round(threshold * 100)}%: ${summary})`,
  };
}

export type SortVerdict = "lead" | "new_project" | "unclear" | "existing_work" | "not_a_lead" | "spam";

export type SortDecisionResult = {
  verdict: SortVerdict;
  verdictConfidence: number;
  needsHuman: boolean;
  needsHumanProbability: number;
  lowConfidenceReason: string | null;
  telemetry: DecisionsCallResult;
};

/**
 * Evaluates a Maybe-lead or existing-customer conversation via `gemini-decision-1`.
 */
export async function evaluateSortDecision(options: {
  context: Record<string, unknown>;
  mode: "maybe_lead" | "existing_customer";
  threshold?: number;
  fetchImpl?: typeof fetch;
}): Promise<SortDecisionResult> {
  const questions: Record<string, DecisionQuestion> = {
    verdict: {
      type: "choice",
      instructions:
        options.mode === "existing_customer"
          ? "Classify whether this existing customer is asking about a brand-new painting project or just messaging about their current/past work."
          : "Classify this inbound contact for the company. Default to 'unclear' when short/vague (e.g. missed call with no voicemail, 'Hi', 'Are you open?'). Only choose 'not_a_lead' or 'spam' when clearly not a painting customer.",
      criteria: {
        lead: "A new customer asking for a painting estimate, quote, or service.",
        new_project: "An existing or past customer asking for a new separate painting job or quote.",
        unclear: "Missed call with no voicemail, vague greeting, or not enough info yet to tell if they want a quote.",
        existing_work: "Message about an already-scheduled estimate, active job, crew arrival, invoice, or past work.",
        not_a_lead: "Clearly a supplier, job applicant, subcontractor, wrong number, or unrelated business inquiry.",
        spam: "Robocall, telemarketer, phishing, or automated marketing spam.",
      },
    },
    needs_human: {
      type: "noul",
      instructions: "Does this message contain a complaint, urgent issue, complex request, or ambiguity that a human manager should review?",
    },
  };

  const telemetry = await callGeminiDecisions({
    input: options.context,
    questions,
    fetchImpl: options.fetchImpl,
  });

  const verdictAns = telemetry.answers.verdict?.type === "choice" ? telemetry.answers.verdict : null;
  const needsHumanAns = telemetry.answers.needs_human?.type === "noul" ? telemetry.answers.needs_human : null;

  const rawVerdict = (verdictAns?.value ?? "unclear") as SortVerdict;
  const check = checkDecisionConfidence(verdictAns, "lead sort", options.threshold);
  // If confidence is low on a destructive verdict (not_a_lead / spam), fall back to unclear rather than closing.
  const safeVerdict: SortVerdict =
    !check.confident && (rawVerdict === "not_a_lead" || rawVerdict === "spam")
      ? "unclear"
      : rawVerdict;

  return {
    verdict: safeVerdict,
    verdictConfidence: verdictAns?.confidence ?? 0.5,
    needsHuman: Boolean(needsHumanAns?.value && (needsHumanAns.probability >= 0.7)),
    needsHumanProbability: needsHumanAns?.probability ?? 0,
    lowConfidenceReason: check.lowConfidenceReason,
    telemetry,
  };
}

export type CardDecisionResult = {
  action: "text" | "book" | "close" | "none";
  actionConfidence: number;
  closeReason: "not_interested" | "outside_area" | "not_a_lead" | null;
  flowPathId: string | null;
  flowPathConfidence: number | null;
  /** Top plausible Flow paths so the writer can offer distinct multi-option drafts when split. */
  topPaths: Array<{ id: string; label: string; probability: number }>;
  /** True when probabilities are split so Auto-send holds for human pick instead of blocking drafts. */
  holdAutoSend: boolean;
  callReachedHuman: boolean | null;
  callReachedHumanProbability: number | null;
  thinksEstimateBooked: boolean;
  needsFlexibleReply: boolean;
  needsHuman: boolean;
  labelsToAdd: string[];
  lowConfidenceReason: string | null;
  telemetry: DecisionsCallResult;
};

/**
 * Evaluates routing, call outcome, booking readiness, labels, and off-flow flexibility
 * for a workflow card step in a single `gemini-decision-1` forward pass.
 *
 * On Flow `Text` blocks (`isTextStep = true`), the Flow already decided to draft a text:
 * Gemini never second-guesses `text` vs `none`.
 * On `AI Router` blocks (`isTextStep = false`), split probabilities hold auto-send and pass
 * the top candidate paths to the writer so the manager immediately sees multiple options (`1/3`).
 */
export async function evaluateCardDecision(options: {
  context: Record<string, unknown>;
  step: string;
  stage: string;
  isTextStep?: boolean;
  optedOut?: boolean;
  allowedPaths: FlowPathOption[];
  settableLabels: Array<{ key: string; name: string; when: string }>;
  threshold?: number;
  fetchImpl?: typeof fetch;
}): Promise<CardDecisionResult> {
  const isTextStep = Boolean(options.isTextStep);
  const questions: Record<string, DecisionQuestion> = {
    close_reason: {
      type: "choice",
      instructions: "Only if the customer explicitly declined, went elsewhere, is outside our service area, or is not a painting lead, pick the reason; otherwise choose 'none'.",
      criteria: {
        none: "Do not close — lead is still open.",
        not_interested: "Customer explicitly declined, cancelled, or hired another painter.",
        outside_area: "Property is outside the company's service area.",
        not_a_lead: "Not a painting customer (spam, wrong number, supplier, applicant).",
      },
    },
    thinks_estimate_booked: {
      type: "noul",
      instructions: "Does the customer believe an estimate appointment is already booked/scheduled, even if none appears in appointments_booked?",
    },
    needs_human: {
      type: "noul",
      instructions: "Does this conversation involve a special request, pricing negotiation, complaint, commercial/unusual scope, or tricky situation that a human manager should review?",
    },
    needs_flexible_reply: {
      type: "noul",
      instructions: "Did the customer ask a question or share context where drafting a tailored reply for human review would still be helpful (even if it falls outside standard flow branches)?",
    },
  };

  // Only ask Gemini to choose action (`text` / `book` / `close` / `none`) on AI Router steps
  // (e.g. inbound customer replies or answered Warm calls) — never second-guess Flow Text blocks.
  if (!isTextStep) {
    questions.action = {
      type: "choice",
      instructions: "Choose the single best next action for the company based on the latest message or call.",
      criteria: {
        text: "Draft a helpful text or email reply (including follow-ups, answering questions, asking for address, or offering estimate times).",
        book: "Customer explicitly confirmed one of the offered estimate times and we have their name, contact info, and address.",
        close: "Customer explicitly said they are not interested, went with someone else, are outside our service area, or not a painting lead.",
        none: "Only when they opted out of texts or explicitly confirmed nothing else is needed right now.",
      },
    };
  }

  if (options.allowedPaths.length >= 2) {
    const criteria: Record<string, string> = {};
    for (const p of options.allowedPaths) {
      criteria[p.id] = p.description ? `${p.label}: ${p.description}` : p.label;
    }
    questions.flow_path = {
      type: "choice",
      instructions: `Select the exact workflow branch in stage '${options.stage}' that best matches the latest conversation state.`,
      criteria,
    };
  }

  if (options.step === "after_call") {
    questions.call_reached_human = {
      type: "noul",
      instructions:
        "Did a real human actually answer and have a live back-and-forth conversation on the latest outbound call? Answer false if it went to carrier voicemail, personal voicemail, or an automated call screener.",
      criteria: {
        true_description: "A real person spoke back and forth with our caller.",
        false_description: "Carrier voicemail, personal voicemail greeting, one-way message, or Google/carrier call screener.",
      },
    };
  }

  // Evaluate org-configured AI labels (cap at 12 to keep request compact).
  const candidateLabels = options.settableLabels.slice(0, 12);
  for (const label of candidateLabels) {
    if (!label.key || !label.when?.trim()) continue;
    questions[`label__${label.key}`] = {
      type: "noul",
      instructions: `Should the label "${label.name}" apply right now? Criterion: ${label.when.trim()}`,
    };
  }

  const telemetry = await callGeminiDecisions({
    input: options.context,
    questions,
    fetchImpl: options.fetchImpl,
  });

  const actionAns = telemetry.answers.action?.type === "choice" ? telemetry.answers.action : null;
  const closeAns = telemetry.answers.close_reason?.type === "choice" ? telemetry.answers.close_reason : null;
  const pathAns = telemetry.answers.flow_path?.type === "choice" ? telemetry.answers.flow_path : null;
  const callHumanAns = telemetry.answers.call_reached_human?.type === "noul" ? telemetry.answers.call_reached_human : null;
  const bookedAns = telemetry.answers.thinks_estimate_booked?.type === "noul" ? telemetry.answers.thinks_estimate_booked : null;
  const needsHumanAns = telemetry.answers.needs_human?.type === "noul" ? telemetry.answers.needs_human : null;
  const flexAns = telemetry.answers.needs_flexible_reply?.type === "noul" ? telemetry.answers.needs_flexible_reply : null;

  const threshold = options.threshold ?? confidenceThreshold();
  const labelById = new Map(options.allowedPaths.map((p) => [p.id, p.label]));
  const topPaths = pathAns
    ? Object.entries(pathAns.probabilities)
        .filter(([id, prob]) => labelById.has(id) && prob >= 0.15)
        .sort((a, b) => b[1] - a[1])
        .slice(0, 3)
        .map(([id, probability]) => ({ id, label: labelById.get(id)!, probability }))
    : [];

  const labelsToAdd: string[] = [];
  for (const label of candidateLabels) {
    const ans = telemetry.answers[`label__${label.key}`];
    if (ans?.type === "noul" && ans.probability >= 0.75) {
      labelsToAdd.push(label.key);
    }
  }

  const closeRaw = closeAns?.value ?? "none";
  const closeReason =
    closeRaw === "not_interested" || closeRaw === "outside_area" || closeRaw === "not_a_lead"
      ? closeRaw
      : null;
  const strongClose = Boolean(closeReason && (closeAns?.confidence ?? 0) >= 0.85);

  let action: CardDecisionResult["action"];
  let actionConfidence: number;
  let holdAutoSend = false;

  if (options.optedOut) {
    action = "none";
    actionConfidence = 1;
  } else if (isTextStep) {
    // Flow Text block: draft text unless customer strongly asked to close.
    action = strongClose ? "close" : "text";
    actionConfidence = strongClose ? (closeAns?.confidence ?? 0.9) : 1;
  } else {
    const rawAction = (actionAns?.value ?? "text") as CardDecisionResult["action"];
    const rawConf = actionAns?.confidence ?? 0.5;
    const textProb = actionAns?.probabilities?.text ?? 0;
    // If Gemini is split between `none` and `text`, draft multiple options for human pick
    // rather than blocking with an empty "Low confidence" card.
    if (rawAction === "none" && (rawConf < threshold || textProb >= 0.2)) {
      action = "text";
      actionConfidence = Math.max(textProb, rawConf);
      holdAutoSend = true;
    } else {
      action = rawAction;
      actionConfidence = rawConf;
      if (rawConf < threshold) holdAutoSend = true;
    }
  }

  if (pathAns && pathAns.confidence < threshold) {
    holdAutoSend = true;
  }

  return {
    action,
    actionConfidence,
    closeReason,
    flowPathId: pathAns?.value ?? (options.allowedPaths.length === 1 ? options.allowedPaths[0].id : null),
    flowPathConfidence: pathAns?.confidence ?? null,
    topPaths,
    holdAutoSend,
    callReachedHuman: callHumanAns ? callHumanAns.value : null,
    callReachedHumanProbability: callHumanAns ? callHumanAns.probability : null,
    thinksEstimateBooked: Boolean(bookedAns?.value && bookedAns.probability >= 0.75),
    needsFlexibleReply: Boolean(flexAns?.value && flexAns.probability >= 0.55),
    needsHuman: Boolean(needsHumanAns?.value && needsHumanAns.probability >= 0.78),
    labelsToAdd,
    lowConfidenceReason: null,
    telemetry,
  };
}
