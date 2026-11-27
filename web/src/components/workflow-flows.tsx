"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState, useTransition } from "react";
import { getWorkflowPromptVersions, getWorkflowStepRecent, saveWorkflowPrompt } from "@/lib/actions/workflows";
import { fmtDateTime, fmtRelativeTime } from "@/lib/format";
import { FLOW_STEPS, flowStep } from "@/lib/workflow-flows";
import {
  WORKFLOW_PROMPT_NAMES,
  type WorkflowPrompt,
  type WorkflowPromptKey,
  type WorkflowSharedPrompt,
  type WorkflowStep,
  type WorkflowStepRecent,
} from "@/lib/workflow-types";
import { Button, Spinner, Textarea, cn } from "./ui";
import { ReadDetail } from "./workflow-trail";

// Appointment workflows › Prompts: flat list of prompts on the left, editor on
// the right. Process, timing, and rules live in the Flow tab; this page is
// strictly Asmaa's tone, wording, and shared company facts.

const STEP_KEYS: WorkflowStep[] = ["first_text", "follow_up", "lead_replies", "sort", "maybe_reply", "after_call"];
const SHARED_KEYS: WorkflowSharedPrompt[] = ["asmaa", "voice", "company_facts", "times", "labels"];

const SHARED_ABOUT: Record<WorkflowSharedPrompt, string> = {
  asmaa: "Who she is and what she's for. First in every read.",
  voice: "How her texts sound.",
  company_facts: "What she may say about the company.",
  times: "How she offers and books estimate times.",
  labels: "How she uses labels.",
};

const ALL_KEYS: WorkflowPromptKey[] = [...STEP_KEYS, ...SHARED_KEYS];
const isShared = (key: WorkflowPromptKey): key is WorkflowSharedPrompt => (SHARED_KEYS as string[]).includes(key);
const sharedUsers = (key: WorkflowSharedPrompt) => FLOW_STEPS.filter((step) => key === "asmaa" || step.shared.includes(key));

export function WorkflowFlows({
  prompts,
  initialPrompt,
}: {
  prompts: Partial<Record<WorkflowPromptKey, WorkflowPrompt>>;
  /** Deep-link from Flow › Open in Prompts. */
  initialPrompt?: string;
}) {
  const [selected, setSelected] = useState<WorkflowPromptKey>(() =>
    initialPrompt && (ALL_KEYS as string[]).includes(initialPrompt) ? (initialPrompt as WorkflowPromptKey) : "first_text",
  );

  const navItem = (active: boolean) =>
    cn(
      "flex w-full items-center gap-2 rounded-md px-2.5 py-1.5 text-left text-[13px] outline-none hover:bg-[var(--color-hover)] focus-visible:shadow-[var(--focus-ring)]",
      active ? "bg-[var(--color-hover)] font-medium text-[var(--color-heading)]" : "text-[var(--color-text)]",
    );
  const groupLabel = "hidden px-2.5 pb-1 pt-4 text-[11px] font-semibold uppercase tracking-wide text-[var(--color-faint)] first:pt-1 md:block";

  const stepInfo = !isShared(selected) ? flowStep(selected) : null;
  const about = isShared(selected) ? SHARED_ABOUT[selected] : (stepInfo?.purpose ?? "");

  return (
    <div className="flex min-h-0 flex-1 flex-col md:flex-row">
      {/* Left: straight flat list of prompts */}
      <nav
        aria-label="Prompts"
        className="flex shrink-0 gap-1 overflow-x-auto border-b border-[var(--color-border)] bg-[var(--color-surface)] p-3 md:w-64 md:flex-col md:overflow-y-auto md:border-b-0 md:border-r"
      >
        <p className={groupLabel}>Step prompts</p>
        {STEP_KEYS.map((key) => {
          const item = prompts[key];
          return (
            <button key={key} type="button" className={navItem(selected === key)} onClick={() => setSelected(key)}>
              <span className="min-w-0 flex-1 truncate whitespace-nowrap">{WORKFLOW_PROMPT_NAMES[key]}</span>
              {item ? <span className="shrink-0 text-[11px] tabular-nums text-[var(--color-faint)]">v{item.version}</span> : null}
            </button>
          );
        })}

        <p className={groupLabel}>Shared</p>
        {SHARED_KEYS.map((key) => {
          const item = prompts[key];
          return (
            <button key={key} type="button" className={navItem(selected === key)} onClick={() => setSelected(key)}>
              <span className="min-w-0 flex-1 truncate whitespace-nowrap">{WORKFLOW_PROMPT_NAMES[key]}</span>
              {item ? <span className="shrink-0 text-[11px] tabular-nums text-[var(--color-faint)]">v{item.version}</span> : null}
            </button>
          );
        })}
      </nav>

      {/* Right: selected prompt editor */}
      <div className="min-h-0 min-w-0 flex-1 overflow-y-auto px-[var(--gutter)] py-6">
        <div className="mx-auto flex max-w-[820px] flex-col gap-5">
          <header className="flex flex-col gap-1">
            <div className="flex flex-wrap items-center gap-2">
              <h2 className="text-lg font-semibold text-[var(--color-heading)]">{WORKFLOW_PROMPT_NAMES[selected]}</h2>
              <Link href="/workflows?tab=flow" className="ml-auto text-xs font-medium text-[var(--color-brand)] hover:underline">
                View in Flow →
              </Link>
            </div>
            {about ? <p className="text-[13px] leading-5 text-[var(--color-muted)]">{about}</p> : null}
          </header>

          <PromptEditor key={selected} promptKey={selected} prompt={prompts[selected] ?? null} />

          {/* Context links: shared prompts pulled in, or steps that include this shared prompt */}
          {isShared(selected) ? (
            <div className="flex flex-wrap items-center gap-1.5 border-t border-[var(--color-border)] pt-4 text-xs text-[var(--color-muted)]">
              <span>Included in:</span>
              {sharedUsers(selected).map((step) => (
                <button
                  key={step.id}
                  type="button"
                  onClick={() => setSelected(step.id)}
                  className="rounded-full border border-[var(--color-border)] px-2.5 py-0.5 text-[var(--color-heading)] hover:bg-[var(--color-hover)]"
                >
                  {WORKFLOW_PROMPT_NAMES[step.id]}
                </button>
              ))}
            </div>
          ) : stepInfo ? (
            <div className="flex flex-col gap-4 border-t border-[var(--color-border)] pt-4">
              <div className="flex flex-wrap items-center gap-1.5 text-xs text-[var(--color-muted)]">
                <span>Also reads:</span>
                {(["asmaa", ...stepInfo.shared.filter((k) => k !== "asmaa")] as WorkflowSharedPrompt[]).map((key) => (
                  <button
                    key={key}
                    type="button"
                    onClick={() => setSelected(key)}
                    className="rounded-full border border-[var(--color-border)] px-2.5 py-0.5 text-[var(--color-heading)] hover:bg-[var(--color-hover)]"
                  >
                    {WORKFLOW_PROMPT_NAMES[key]}
                  </button>
                ))}
              </div>

              <details className="group">
                <summary className="cursor-pointer select-none text-xs font-medium text-[var(--color-muted)] hover:text-[var(--color-heading)]">
                  Recent reads for this prompt
                </summary>
                <div className="mt-3">
                  <Recent key={selected} step={selected} />
                </div>
              </details>
            </div>
          ) : null}
        </div>
      </div>
    </div>
  );
}

/** One prompt, edited in place. Every save is a new version; old ones can be put back. */
function PromptEditor({ promptKey, prompt }: { promptKey: WorkflowPromptKey; prompt: WorkflowPrompt | null }) {
  const router = useRouter();
  const [saved, setSaved] = useState(prompt);
  const [body, setBody] = useState(prompt?.body ?? "");
  const [versions, setVersions] = useState<WorkflowPrompt[] | null>(null);
  const [message, setMessage] = useState("");
  const [pending, startTransition] = useTransition();
  const dirty = body.trim() !== (saved?.body ?? "").trim();

  function save() {
    setMessage("");
    startTransition(async () => {
      const result = await saveWorkflowPrompt(promptKey, body);
      if (!result.ok) {
        setMessage(result.error ?? "Couldn't save.");
        return;
      }
      setSaved({ version: result.version ?? (saved?.version ?? 0) + 1, body: body.trim(), at: new Date().toISOString(), by: "You" });
      setVersions(null);
      setMessage(`Saved as version ${result.version}.`);
      router.refresh();
    });
  }

  return (
    <div className="flex flex-col gap-2">
      <div className="flex items-center gap-2 text-xs text-[var(--color-muted)]">
        {saved ? (
          <span>
            Version {saved.version} · {fmtRelativeTime(saved.at)}
            {saved.by ? ` by ${saved.by}` : ""}
          </span>
        ) : (
          <span className="text-[var(--tag-yellow-text)]">No prompt yet.</span>
        )}
        <button
          type="button"
          className="ml-auto font-medium text-[var(--color-brand-strong)] underline-offset-2 hover:underline"
          onClick={() => {
            if (versions) setVersions(null);
            else getWorkflowPromptVersions(promptKey).then(setVersions, () => setVersions([]));
          }}
        >
          {versions ? "Hide versions" : "Versions"}
        </button>
      </div>
      {versions ? (
        <ul className="flex max-h-40 flex-col divide-y divide-[var(--color-border)] overflow-y-auto rounded-lg border border-[var(--color-border)] text-xs">
          {versions.map((version) => (
            <li key={version.version} className="flex items-center gap-2 px-2.5 py-1.5">
              <span className="font-medium text-[var(--color-heading)]">v{version.version}</span>
              <span className="text-[var(--color-muted)]">
                {fmtDateTime(version.at)}
                {version.by ? ` · ${version.by}` : ""}
              </span>
              <button type="button" className="ml-auto font-medium text-[var(--color-brand-strong)] hover:underline" onClick={() => setBody(version.body)}>
                Put back
              </button>
            </li>
          ))}
          {!versions.length ? <li className="px-2.5 py-1.5 text-[var(--color-muted)]">No versions yet.</li> : null}
        </ul>
      ) : null}
      <Textarea
        aria-label={`${WORKFLOW_PROMPT_NAMES[promptKey]} prompt`}
        value={body}
        onChange={(event) => setBody(event.target.value)}
        rows={20}
        className="font-mono text-[12px] leading-[18px]"
      />
      <div className="flex items-center gap-2">
        {message ? <p className="min-w-0 flex-1 text-xs text-[var(--color-muted)]">{message}</p> : <span className="flex-1" />}
        {dirty ? (
          <Button type="button" variant="ghost" size="sm" onClick={() => setBody(saved?.body ?? "")} disabled={pending}>
            Undo changes
          </Button>
        ) : null}
        <Button type="button" size="sm" onClick={save} disabled={!dirty || !body.trim() || pending}>
          {pending ? <Spinner className="h-3 w-3" /> : null}
          Save as new version
        </Button>
      </div>
    </div>
  );
}

/** The last cards through a step, one line each; clicking opens Asmaa's read. */
function Recent({ step }: { step: WorkflowStep }) {
  const [items, setItems] = useState<WorkflowStepRecent[] | null>(null);
  const [open, setOpen] = useState<string | null>(null);
  const [shown, setShown] = useState(15);

  useEffect(() => {
    let cancelled = false;
    getWorkflowStepRecent(step).then(
      (found) => !cancelled && setItems(found.slice(0, 50)),
      () => !cancelled && setItems([]),
    );
    return () => {
      cancelled = true;
    };
  }, [step]);

  if (!items) {
    return (
      <p className="flex items-center gap-2 text-xs text-[var(--color-muted)]">
        <Spinner className="h-3 w-3" /> Loading…
      </p>
    );
  }
  if (!items.length) return <p className="text-xs text-[var(--color-muted)]">None yet.</p>;

  return (
    <div className="flex flex-col gap-2">
      <ul className="flex flex-col divide-y divide-[var(--color-border)] border-y border-[var(--color-border)]">
        {items.slice(0, shown).map((item) => (
          <li key={item.id} className="text-[13px] leading-5">
            <div className="flex items-baseline gap-3 py-2">
              <button
                type="button"
                disabled={!item.hasDetail}
                aria-expanded={open === item.id}
                onClick={() => setOpen(open === item.id ? null : item.id)}
                className="flex min-w-0 flex-1 items-baseline gap-3 text-left outline-none enabled:hover:text-[var(--color-heading)] focus-visible:shadow-[var(--focus-ring)]"
              >
                <span className="w-32 shrink-0 truncate font-medium text-[var(--color-heading)]">{item.name ?? "Unknown"}</span>
                <span className={cn("min-w-0 flex-1 text-[var(--color-muted)]", open === item.id ? "" : "truncate")}>{item.summary}</span>
              </button>
              <span className="shrink-0 text-[11px] tabular-nums text-[var(--color-faint)]">{fmtRelativeTime(item.at)}</span>
              {item.cardId ? (
                <Link href={`/workflows?card=${item.cardId}`} className="shrink-0 text-xs font-medium text-[var(--color-brand-strong)] hover:underline">
                  Card
                </Link>
              ) : (
                <span className="shrink-0 text-xs text-[var(--color-faint)]">Panel</span>
              )}
            </div>
            {open === item.id ? (
              <div className="pb-3">
                <ReadDetail id={item.id} />
              </div>
            ) : null}
          </li>
        ))}
      </ul>
      {items.length > shown ? (
        <button type="button" onClick={() => setShown(shown + 15)} className="self-start text-xs font-medium text-[var(--color-brand-strong)] underline-offset-2 hover:underline">
          Show more
        </button>
      ) : null}
    </div>
  );
}
