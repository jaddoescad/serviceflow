/**
 * Lightweight REST client for Google Gemini API (`generativelanguage.googleapis.com/v1beta`).
 *
 * Powers:
 * - Structured JSON drafting (`callGeminiJson`) for Asmaa SMS / email suggestions & manager chat.
 * - Multi-turn tool-calling (`runGeminiToolLoop`) for the Estimate Calculator assistant.
 *
 * Decision / classification calls live in `workflow-decisions.ts` (`gemini-decision-1`).
 */

const GEMINI_API_BASE = "https://generativelanguage.googleapis.com/v1beta";

export const DEFAULT_GEMINI_MODEL = "gemini-3.5-flash-lite";
export const DEFAULT_GEMINI_FALLBACK_MODEL = "gemini-4-hydrogen";

export function geminiThinkingLevel(useModel: string): "MINIMAL" | "LOW" | "MEDIUM" | "HIGH" {
  const raw = process.env.GEMINI_THINKING_LEVEL?.trim().toUpperCase();
  if (raw === "MINIMAL" || raw === "LOW" || raw === "MEDIUM" || raw === "HIGH") {
    // Only Flash-Lite models support MINIMAL; clamp to LOW on Hydrogen/Flash.
    if (raw === "MINIMAL" && !/flash-lite/i.test(useModel)) return "LOW";
    return raw;
  }
  return "LOW";
}

export function hasGeminiKey(): boolean {
  return Boolean(process.env.GEMINI_API_KEY?.trim());
}

export function geminiModel(): string {
  return process.env.GEMINI_MODEL?.trim() || DEFAULT_GEMINI_MODEL;
}

export function geminiFallbackModel(primary: string): string | null {
  const configured = process.env.GEMINI_FALLBACK_MODEL?.trim();
  if (configured && configured !== primary) return configured;
  return primary === DEFAULT_GEMINI_MODEL ? DEFAULT_GEMINI_FALLBACK_MODEL : null;
}

const isRetryableGeminiError = (status: number, message: string) =>
  status === 429 ||
  status === 500 ||
  status === 502 ||
  status === 503 ||
  status === 504 ||
  /overloaded|unavailable|try again|rate limit|quota|resource exhausted/i.test(message);

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

type GeminiPart = {
  text?: string;
  thought?: boolean;
  thoughtSignature?: string;
  functionCall?: {
    id?: string;
    name: string;
    args?: Record<string, unknown>;
  };
  functionResponse?: {
    id?: string;
    name: string;
    response: Record<string, unknown>;
  };
  [key: string]: unknown;
};

type GeminiContent = {
  role: "user" | "model";
  parts: GeminiPart[];
};

type GeminiGenerateResponse = {
  candidates?: Array<{
    content?: { role?: string; parts?: GeminiPart[] };
    finishReason?: string;
  }>;
  usageMetadata?: {
    promptTokenCount?: number;
    candidatesTokenCount?: number;
    totalTokenCount?: number;
  };
  error?: { code?: number; message?: string; status?: string };
};

export type GeminiAttemptLog = {
  model: string;
  thinkingLevel: string;
  ms: number;
  status?: number;
  error?: string;
};

export type GeminiJsonResult<T> = {
  data: T;
  model: string;
  latencyMs: number;
  inputTokens: number | null;
  outputTokens: number | null;
  attempts?: GeminiAttemptLog[];
};

/**
 * Strip fields that Gemini's JSON schema validator rejects (`$schema`, `additionalProperties` if unsupported)
 * while keeping full structural constraints intact.
 */
export function normalizeGeminiSchema(schema: unknown): unknown {
  if (Array.isArray(schema)) return schema.map(normalizeGeminiSchema);
  if (!schema || typeof schema !== "object") return schema;
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(schema as Record<string, unknown>)) {
    if (key === "$schema") continue;
    out[key] = normalizeGeminiSchema(value);
  }
  return out;
}

function extractTextFromParts(parts: GeminiPart[] | undefined): string {
  if (!parts?.length) return "";
  return parts
    .filter((part) => !part.thought && typeof part.text === "string")
    .map((part) => part.text ?? "")
    .join("")
    .trim();
}

function parseJsonPayload<T>(rawText: string): T {
  const trimmed = rawText.trim();
  const unfenced = trimmed.startsWith("```")
    ? trimmed.replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "").trim()
    : trimmed;
  return JSON.parse(unfenced) as T;
}

/**
 * Call Gemini `generateContent` with a strict JSON Schema response.
 */
export async function callGeminiJson<T>(options: {
  system: string;
  input: unknown;
  schema: object;
  model?: string;
  fallbackModel?: string | null;
  temperature?: number;
  fetchImpl?: typeof fetch;
}): Promise<GeminiJsonResult<T>> {
  const key = process.env.GEMINI_API_KEY?.trim();
  if (!key) throw new Error("The AI isn't set up yet (GEMINI_API_KEY).");

  const primary = options.model ?? geminiModel();
  const fallback = options.fallbackModel !== undefined ? options.fallbackModel : geminiFallbackModel(primary);
  const attempts: { useModel: string; delayMs: number }[] = [
    { useModel: primary, delayMs: 0 },
    ...(fallback ? [{ useModel: fallback, delayMs: 0 }] : [{ useModel: primary, delayMs: 500 }]),
  ];
  const fetchFn = options.fetchImpl ?? fetch;
  const userText = typeof options.input === "string" ? options.input : JSON.stringify(options.input);
  const cleanSchema = normalizeGeminiSchema(options.schema);

  let lastError = "Gemini failed.";
  const startedAt = Date.now();
  const attemptLogs: GeminiAttemptLog[] = [];

  for (const attempt of attempts) {
    if (attempt.delayMs) await sleep(attempt.delayMs);
    const attemptStart = Date.now();
    const level = geminiThinkingLevel(attempt.useModel);
    let response: Response;
    try {
      response = await fetchFn(
        `${GEMINI_API_BASE}/models/${encodeURIComponent(attempt.useModel)}:generateContent`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": key,
          },
          body: JSON.stringify({
            systemInstruction: { parts: [{ text: options.system }] },
            contents: [{ role: "user", parts: [{ text: userText }] }],
            generationConfig: {
              responseMimeType: "application/json",
              responseJsonSchema: cleanSchema,
              thinkingConfig: { thinkingLevel: level },
              ...(options.temperature !== undefined ? { temperature: options.temperature } : {}),
            },
          }),
          signal: AbortSignal.timeout(25_000),
          cache: "no-store",
        },
      );
    } catch (reason) {
      lastError = reason instanceof Error ? reason.message : "Gemini request failed.";
      attemptLogs.push({ model: attempt.useModel, thinkingLevel: level, ms: Date.now() - attemptStart, error: lastError });
      continue;
    }

    const json = (await response.json().catch(() => null)) as GeminiGenerateResponse | null;
    if (!response.ok) {
      lastError = json?.error?.message ?? `Gemini failed (${response.status}).`;
      attemptLogs.push({ model: attempt.useModel, thinkingLevel: level, ms: Date.now() - attemptStart, status: response.status, error: lastError });
      if (isRetryableGeminiError(response.status, lastError)) continue;
      throw new Error(lastError);
    }

    const content = extractTextFromParts(json?.candidates?.[0]?.content?.parts);
    if (!content) {
      lastError = "Gemini returned no answer.";
      attemptLogs.push({ model: attempt.useModel, thinkingLevel: level, ms: Date.now() - attemptStart, status: response.status, error: lastError });
      continue;
    }

    try {
      const data = parseJsonPayload<T>(content);
      attemptLogs.push({ model: attempt.useModel, thinkingLevel: level, ms: Date.now() - attemptStart, status: response.status });
      return {
        data,
        model: attempt.useModel,
        latencyMs: Date.now() - startedAt,
        inputTokens: json?.usageMetadata?.promptTokenCount ?? null,
        outputTokens: json?.usageMetadata?.candidatesTokenCount ?? null,
        attempts: attemptLogs,
      };
    } catch (reason) {
      lastError = reason instanceof Error ? `Gemini returned invalid JSON: ${reason.message}` : "Gemini returned invalid JSON.";
      attemptLogs.push({ model: attempt.useModel, thinkingLevel: level, ms: Date.now() - attemptStart, status: response.status, error: lastError });
      continue;
    }
  }

  throw new Error(lastError);
}

export type GeminiToolDef = {
  name: string;
  description: string;
  parametersJsonSchema: Record<string, unknown>;
  execute: (args: Record<string, unknown>) => Promise<string> | string;
};

export type GeminiToolLoopResult = {
  text: string;
  model: string;
  turns: number;
  maxTurnsExceeded: boolean;
  inputTokens: number;
  outputTokens: number;
};

/**
 * Multi-turn function-calling loop on Gemini `generateContent`.
 * Preserves full model parts (including `thoughtSignature`) between turns.
 */
export async function runGeminiToolLoop(options: {
  system: string;
  history: Array<{ role: "user" | "assistant"; content: string }>;
  tools: GeminiToolDef[];
  maxTurns?: number;
  model?: string;
  fallbackModel?: string | null;
  onToolCall?: (name: string, args: Record<string, unknown>) => void;
  fetchImpl?: typeof fetch;
}): Promise<GeminiToolLoopResult> {
  const key = process.env.GEMINI_API_KEY?.trim();
  if (!key) throw new Error("GEMINI_API_KEY is not set.");

  const primary = options.model ?? geminiModel();
  const fallback = options.fallbackModel !== undefined ? options.fallbackModel : geminiFallbackModel(primary);
  const maxTurns = options.maxTurns ?? 8;
  const fetchFn = options.fetchImpl ?? fetch;

  const toolMap = new Map(options.tools.map((t) => [t.name, t]));
  const functionDeclarations = options.tools.map((t) => ({
    name: t.name,
    description: t.description,
    parametersJsonSchema: normalizeGeminiSchema(t.parametersJsonSchema),
  }));

  const contents: GeminiContent[] = options.history.map((m) => ({
    role: m.role === "assistant" ? "model" : "user",
    parts: [{ text: m.content }],
  }));

  let activeModel = primary;
  let totalInputTokens = 0;
  let totalOutputTokens = 0;

  for (let turn = 1; turn <= maxTurns; turn += 1) {
    const modelsToTry = turn === 1 && fallback ? [activeModel, fallback] : [activeModel];
    let json: GeminiGenerateResponse | null = null;
    let lastError = "Gemini tool request failed.";

    for (const candidateModel of modelsToTry) {
      let response: Response;
      try {
        response = await fetchFn(
          `${GEMINI_API_BASE}/models/${encodeURIComponent(candidateModel)}:generateContent`,
          {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "x-goog-api-key": key,
            },
            body: JSON.stringify({
              systemInstruction: { parts: [{ text: options.system }] },
              contents,
              tools: [{ functionDeclarations }],
              generationConfig: {
                thinkingConfig: { thinkingLevel: geminiThinkingLevel(candidateModel) },
              },
            }),
            signal: AbortSignal.timeout(20_000),
            cache: "no-store",
          },
        );
      } catch (reason) {
        lastError = reason instanceof Error ? reason.message : "Gemini request failed.";
        continue;
      }

      const parsed = (await response.json().catch(() => null)) as GeminiGenerateResponse | null;
      if (!response.ok) {
        lastError = parsed?.error?.message ?? `Gemini failed (${response.status}).`;
        if (isRetryableGeminiError(response.status, lastError)) continue;
        throw new Error(lastError);
      }
      activeModel = candidateModel;
      json = parsed;
      break;
    }

    if (!json) throw new Error(lastError);

    totalInputTokens += json.usageMetadata?.promptTokenCount ?? 0;
    totalOutputTokens += json.usageMetadata?.candidatesTokenCount ?? 0;

    const modelParts = json.candidates?.[0]?.content?.parts ?? [];
    const calls = modelParts.filter((p) => Boolean(p.functionCall?.name));

    if (calls.length === 0) {
      const text = extractTextFromParts(modelParts) || "Done.";
      return {
        text,
        model: activeModel,
        turns: turn,
        maxTurnsExceeded: false,
        inputTokens: totalInputTokens,
        outputTokens: totalOutputTokens,
      };
    }

    // Preserve exact model parts (including any thoughtSignature) for multi-turn continuity.
    contents.push({ role: "model", parts: modelParts });

    const responseParts: GeminiPart[] = [];
    for (const part of calls) {
      const fc = part.functionCall!;
      const args = (fc.args && typeof fc.args === "object" ? fc.args : {}) as Record<string, unknown>;
      options.onToolCall?.(fc.name, args);
      const handler = toolMap.get(fc.name);
      let output: string;
      if (!handler) {
        output = `Unknown tool "${fc.name}".`;
      } else {
        try {
          output = await handler.execute(args);
        } catch (reason) {
          output = reason instanceof Error ? `Tool error: ${reason.message}` : "Tool error.";
        }
      }
      responseParts.push({
        functionResponse: {
          ...(fc.id ? { id: fc.id } : {}),
          name: fc.name,
          response: { result: output },
        },
      });
    }

    contents.push({ role: "user", parts: responseParts });
  }

  return {
    text: "I ran into too many steps trying to finish that request. Nothing was applied — try asking for one change at a time.",
    model: activeModel,
    turns: maxTurns,
    maxTurnsExceeded: true,
    inputTokens: totalInputTokens,
    outputTokens: totalOutputTokens,
  };
}
