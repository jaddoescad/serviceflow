"use client";

import { useEffect, useState } from "react";
import { getWorkflowTrailDetail } from "@/lib/actions/workflows";
import { fmtDateTime } from "@/lib/format";
import { checkText, stepTitle } from "@/lib/workflow-flows";
import {
  WORKFLOW_PROMPT_NAMES,
  stageOf,
  type WorkflowCardLabel,
  type WorkflowLabelDef,
  type WorkflowPromptKey,
  type WorkflowReadDetail,
  type WorkflowTrailDetail,
  type WorkflowTrailLine,
} from "@/lib/workflow-types";
import { Spinner, Tag, cn } from "./ui";

/** A card's labels as tags, in the company's order; reasons show on hover. */
export function LabelTags({
  labels,
  defs,
  max,
  className,
}: {
  labels: WorkflowCardLabel[];
  defs: WorkflowLabelDef[];
  max?: number;
  className?: string;
}) {
  if (!labels.length) return null;
  const order = new Map(defs.map((def, index) => [def.key, index]));
  const sorted = [...labels].sort((a, b) => (order.get(a.key) ?? 999) - (order.get(b.key) ?? 999));
  const shown = max ? sorted.slice(0, max) : sorted;
  return (
    <span className={cn("flex flex-wrap items-center gap-1", className)}>
      {shown.map((label) => {
        const def = defs.find((item) => item.key === label.key);
        return (
          <Tag key={label.key} tone={def?.color ?? "gray"} className={label.reason ? "cursor-help" : undefined}>
            <span title={label.reason ?? def?.when}>{def?.name ?? label.key.replace(/_/g, " ")}</span>
          </Tag>
        );
      })}
      {max && sorted.length > max ? <span className="text-[11px] text-[var(--color-faint)]">+{sorted.length - max}</span> : null}
    </span>
  );
}

const ACTOR: Record<WorkflowTrailLine["actor"], { name: string; dot: string }> = {
  rule: { name: "Rule", dot: "var(--tag-gray-text)" },
  asmaa: { name: "Asmaa", dot: "var(--color-brand)" },
  manager: { name: "You", dot: "var(--tag-green-text)" },
};

const SIGNALS: Record<string, string> = {
  form_lead: "Lead came in",
  text_in: "They texted",
  email_in: "They emailed",
  call_in: "They called (picked up)",
  missed_call: "Missed call",
  voicemail: "Voicemail",
  text_out: "We texted from Quo",
  email_out: "We emailed from Gmail",
  call_out: "We called from Quo",
  call_out_answered: "We called; they picked up",
  call_notes: "Call notes came in",
  follow_up_time: "Follow-up time",
  booked: "Estimate booked",
  manager: "You",
};

function LabelChanges({ line, defs }: { line: WorkflowTrailLine; defs: WorkflowLabelDef[] }) {
  const name = (key: string) => defs.find((def) => def.key === key)?.name ?? key.replace(/_/g, " ");
  if (!line.added.length && !line.removed.length) return null;
  return (
    <span className="flex flex-wrap gap-1">
      {line.added.map((key) => (
        <span key={`+${key}`} className="rounded bg-[var(--tag-green-bg)] px-1 text-[11px] text-[var(--tag-green-text)]">
          + {name(key)}
        </span>
      ))}
      {line.removed.map((key) => (
        <span key={`-${key}`} className="rounded bg-[var(--color-surface-2)] px-1 text-[11px] text-[var(--color-muted)] line-through">
          {name(key)}
        </span>
      ))}
    </span>
  );
}

/** Normalize legacy snooze trail wording to reminder wording for display. */
export function fmtTrailSummary(summary: string | null | undefined, check?: string | null): string {
  const text = summary ?? check ?? "";
  if (text.startsWith("Snoozed: remind ")) return `Reminder set · ${text.slice("Snoozed: remind ".length)}`;
  if (text === "Snoozed until they message") return "Paused until they message";
  if (text === "Woke it from snooze") return "Cleared reminder";
  return text;
}

/**
 * The card's flow: every signal, rule, read and action in order, as recorded.
 * A line with Asmaa's read opens her prompt versions, what she was given and
 * her answer.
 */
export function WorkflowTrail({ cardId, trail, defs }: { cardId: string; trail: WorkflowTrailLine[]; defs: WorkflowLabelDef[] }) {
  const [open, setOpen] = useState<string | null>(null);
  if (!trail.length) return <p className="text-[13px] text-[var(--color-muted)]">Nothing recorded yet.</p>;
  return (
    <div className="flex flex-col gap-3" data-card={cardId}>
      <div className="flex items-center justify-between">
        <p className="text-xs text-[var(--color-muted)]">Every signal, rule, read and action on this card, oldest first.</p>
      </div>
      <ol className="relative flex flex-col">
        {trail.map((line, index) => {
          const check = checkText(line.step, line.check);
          const actor = line.actor === "manager" && !line.by ? { name: "System", dot: ACTOR.rule.dot } : (ACTOR[line.actor] ?? ACTOR.rule);
          return (
            <li key={line.id} className="relative flex gap-3 pb-3">
              {index < trail.length - 1 ? <span aria-hidden="true" className="absolute left-[5px] top-4 h-full w-px bg-[var(--color-border)]" /> : null}
              <span aria-hidden="true" className="relative mt-1.5 h-[11px] w-[11px] shrink-0 rounded-full border-2 border-[var(--color-surface)]" style={{ background: actor.dot }} />
              <div className="min-w-0 flex-1">
                <div className="flex flex-wrap items-baseline gap-x-2 text-[11.5px] text-[var(--color-faint)]">
                  <span className="tabular-nums">{fmtDateTime(line.at)}</span>
                  <span>{line.actor === "manager" ? (line.by ?? "System") : actor.name}</span>
                  <span>· {stepTitle(line.step)}</span>
                  {line.signal && SIGNALS[line.signal] ? <span>· {SIGNALS[line.signal]}</span> : null}
                </div>
                <p className="text-[13px] leading-5 text-[var(--color-heading)]">{fmtTrailSummary(line.summary, line.check)}</p>
                {check && line.step !== "history" ? <p className="text-xs text-[var(--color-muted)]">Check: {check}</p> : null}
                <div className="mt-1 flex flex-wrap items-center gap-1.5">
                  {line.to ? (
                    <span className="flex items-center gap-1 text-[11px] text-[var(--color-muted)]">
                      {line.from ? <Tag tone={stageOf(line.from).tone}>{stageOf(line.from).name}</Tag> : null}
                      {line.from ? "→" : "Into"}
                      <Tag tone={stageOf(line.to).tone}>{stageOf(line.to).name}</Tag>
                    </span>
                  ) : null}
                  <LabelChanges line={line} defs={defs} />
                  {line.hasDetail ? (
                    <button
                      type="button"
                      onClick={() => setOpen(open === line.id ? null : line.id)}
                      className="text-[11.5px] font-medium text-[var(--color-brand-strong)] underline-offset-2 hover:underline"
                    >
                      {open === line.id ? "Hide her read" : "See her read"}
                    </button>
                  ) : null}
                </div>
                {open === line.id ? <ReadDetail id={line.id} /> : null}
              </div>
            </li>
          );
        })}
      </ol>
    </div>
  );
}

/** Asmaa's read behind a trail line: prompt versions, what she was given, her answer. */
export function ReadDetail({ id }: { id: string }) {
  const [state, setState] = useState<{ loading: boolean; detail: WorkflowTrailDetail | null; error: string }>({ loading: true, detail: null, error: "" });
  useEffect(() => {
    let cancelled = false;
    getWorkflowTrailDetail(id).then(
      (detail) => !cancelled && setState({ loading: false, detail, error: detail ? "" : "It's gone (reads are kept 90 days)." }),
      () => !cancelled && setState({ loading: false, detail: null, error: "It couldn't load." }),
    );
    return () => {
      cancelled = true;
    };
  }, [id]);
  if (state.loading) {
    return (
      <p className="mt-2 flex items-center gap-2 text-xs text-[var(--color-muted)]">
        <Spinner className="h-3 w-3" /> Loading her read…
      </p>
    );
  }
  if (!state.detail?.detail) return <p className="mt-2 text-xs text-[var(--color-muted)]">{state.error || "Only the one-line record is kept for this."}</p>;
  const read = state.detail.detail as WorkflowReadDetail;
  const decisionAnswers = read.decision?.answers ? Object.entries(read.decision.answers) : [];
  return (
    <div className="mt-2 flex flex-col gap-2 rounded-lg border border-[var(--color-border)] bg-[var(--color-surface-2)] p-2.5">
      {read.prompts?.length ? (
        <div className="flex flex-wrap items-center gap-1 text-[11.5px] text-[var(--color-muted)]">
          Prompts:
          {read.prompts.map((prompt) => (
            <span key={prompt.key} className="rounded border border-[var(--color-border)] bg-[var(--color-surface)] px-1.5">
              {WORKFLOW_PROMPT_NAMES[prompt.key as WorkflowPromptKey] ?? prompt.key} v{prompt.version}
            </span>
          ))}
          {read.model ? <span className="ml-1">· {read.model}</span> : null}
        </div>
      ) : null}
      {read.decision ? (
        <div className="flex flex-col gap-1.5 rounded-md border border-[var(--color-border)] bg-[var(--color-surface)] p-2 text-[11.5px]">
          <div className="flex flex-wrap items-center gap-1.5 text-[var(--color-muted)]">
            <span className="font-semibold text-[var(--color-heading)]">{read.decision.model ?? "gemini-decision-1"}</span>
            {typeof read.decision.latencyMs === "number" ? <span>· {read.decision.latencyMs} ms</span> : null}
            {typeof read.decision.inputTokens === "number" ? <span>· {read.decision.inputTokens} in / 0 out</span> : null}
          </div>
          {read.decision.lowConfidenceReason ? (
            <p className="text-[11px] font-medium text-[var(--tag-yellow-text)]">{read.decision.lowConfidenceReason}</p>
          ) : null}
          {decisionAnswers.length ? (
            <div className="flex flex-wrap gap-1">
              {decisionAnswers.map(([key, ans]) => {
                const pct =
                  ans.type === "noul" && typeof ans.probability === "number"
                    ? `${Math.round(ans.probability * 100)}%`
                    : typeof ans.confidence === "number"
                      ? `${Math.round(ans.confidence * 100)}%`
                      : null;
                const val =
                  ans.type === "noul"
                    ? ans.value
                      ? "yes"
                      : "no"
                    : ans.type === "score"
                      ? String(ans.score ?? "")
                      : String(ans.value ?? "");
                return (
                  <span key={key} className="rounded bg-[var(--color-surface-2)] px-1.5 py-0.5 text-[11px] text-[var(--color-text)]">
                    <span className="text-[var(--color-muted)]">{key.replace(/^label__/, "label:")}:</span> {val}
                    {pct ? <span className="text-[var(--color-muted)]"> ({pct})</span> : null}
                  </span>
                );
              })}
            </div>
          ) : null}
        </div>
      ) : null}
      <JsonBlock title="Her answer" value={read.answer} open />
      <JsonBlock title="What she was given" value={read.input} />
    </div>
  );
}

function JsonBlock({ title, value, open = false }: { title: string; value: unknown; open?: boolean }) {
  return (
    <details open={open} className="group">
      <summary className="cursor-pointer text-[11.5px] font-semibold text-[var(--color-text)]">{title}</summary>
      <pre className="mt-1 max-h-80 overflow-auto whitespace-pre-wrap break-words rounded-md bg-[var(--color-surface)] p-2 text-[11px] leading-4 text-[var(--color-text)]">
        {JSON.stringify(value, null, 2)}
      </pre>
    </details>
  );
}
