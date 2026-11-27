"use client";

import { EmailCard } from "./email-card";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Fragment, useEffect, useRef, useState, useTransition } from "react";
import {
  approveBooking,
  approveText,
  chatWorkflowAI,
  closeWorkflowCard,
  dismissWorkflowReply,
  draftWorkflowFollowUp,
  getWorkflowDay,
  getWorkflowCard,
  getWorkflowMoreTimes,
  releaseWorkflowHold,
  reopenWorkflowCard,
  restoreWorkflowHold,
  setWorkflowFollowUp,
  snoozeWorkflowCard,
  suggestNext,
  turnWorkflowAiOff,
  undismissWorkflowReply,
  updateWorkflowContact,
  wakeWorkflowCard,
  type WorkflowNewLead,
} from "@/lib/actions/workflows";
import type { DrawnDay } from "@/lib/booking-types";
import { dayKey, fmtDate, fmtDateTime, fmtMoney, fmtRelativeTime, fmtTime } from "@/lib/format";
import {
  FAR_DRIVE_MINUTES,
  TIGHT_DRIVE_MINUTES,
  WORKFLOW_BOARD_STAGES,
  WORKFLOW_KINDS,
  TIME_SLOT,
  stageOf,
  workflowMissing,
  workflowReplyChannel,
  workflowTextTime,
  workflowTimeLabel,
  type WorkflowCardDetail,
  type WorkflowCardLabel,
  type WorkflowCardSummary,
  type WorkflowLabelDef,
  type WorkflowLeadFields,
  type WorkflowMessage,
  type WorkflowPerson,
  type WorkflowReplyChannel,
  type WorkflowPanelItem,
  type WorkflowScoreboard,
  type WorkflowStage,
  type WorkflowSuggestion,
  type WorkflowTime,
  type WorkflowTrailLine,
} from "@/lib/workflow-types";
import { MenuItem, Popover } from "./popover";
import { ArchivedToggle, Dot } from "./pipeline-ui";
import { DayDrawing } from "./suggest-times";
import { fmtHandle } from "@/lib/inbox-format";
import { CreateLeadDialog } from "./create-lead-dialog";
import { Button, Input, Segmented, Spinner, TAG_DOT, Tag, cn } from "./ui";
import { WorkflowPanel } from "./workflow-panel";
import { LabelTags, WorkflowTrail, fmtTrailSummary } from "./workflow-trail";
import { describeFlowPosition, previewTextSentFollowUp } from "@/lib/workflow-flow-engine";
import { DEFAULT_WORKFLOW_FLOW, type WorkflowFlowGraph } from "@/lib/workflow-flow-schema";

const MAX_AUTO = 5;

/** "12 min from …", but never a drive longer than any in the area: that's a wrong address (old suggestions can still carry one). */
const shownNear = (near: string | null | undefined) => {
  const minutes = Number(near?.match(/^(\d+) min/)?.[1]);
  return near && !(minutes > 90) ? near : null;
};

const isImage = (file: { url: string; contentType: string | null }) =>
  Boolean(file.contentType?.startsWith("image/")) || /\.(jpe?g|png|gif|webp|heic)(\?|$)/i.test(file.url);

/** Minutes from the closest visit next to a time; null with nothing next to it. Older suggestions only have the label. */
const driveOf = (time: WorkflowTime): number | null => {
  if (time.drive !== undefined) return time.drive;
  const minutes = Number(time.near?.match(/^(\d+) min/)?.[1]);
  return Number.isFinite(minutes) && minutes > 0 ? minutes : null;
};

/** Green when it keeps the day tight, yellow for a longer drive, red across town. */
const driveTone = (minutes: number | null) =>
  minutes === null
    ? "text-[var(--color-muted)]"
    : minutes <= TIGHT_DRIVE_MINUTES
      ? "text-[var(--color-good)]"
      : minutes <= FAR_DRIVE_MINUTES
        ? "text-[var(--color-warn)]"
        : "text-[var(--color-bad)]";

/** "Today 2:30 p.m.", "Mon 10:00 AM", or "Mon, Dec 1 10:00 AM" more than a week out. */
function fmtFollowUp(iso: string, zone = "America/Toronto") {
  const at = new Date(iso);
  const time = at.toLocaleTimeString("en-CA", { timeZone: zone, hour: "numeric", minute: "2-digit" });
  const today = new Date().toLocaleDateString("en-CA", { timeZone: zone });
  const atDay = at.toLocaleDateString("en-CA", { timeZone: zone });
  if (atDay === today) return `Today ${time}`;
  const far = at.getTime() - Date.now() > 6 * 86_400_000;
  const day = at.toLocaleDateString("en-CA", {
    timeZone: zone,
    ...(far ? { weekday: "short", month: "short", day: "numeric" } : { weekday: "short" }),
  });
  return `${day} ${time}`;
}
/** Wait this long after their last message, so Asmaa reads the whole thought, not half of it. */
const QUIET_MS = 60_000;

const isOpen = (stage: WorkflowStage) => stage === "maybe" || stage === "cold" || stage === "warm";
const readPending = (card: Pick<WorkflowCardSummary, "stage" | "readStep" | "snoozed">) =>
  isOpen(card.stage) && Boolean(card.readStep) && !card.snoozed;
const stillTyping = (card: WorkflowCardSummary, now: number) => now - new Date(card.activityAt).getTime() < QUIET_MS;
const has = (card: { labels: WorkflowCardLabel[] }, key: string) => card.labels.some((label) => label.key === key);

function cameIn(card: Pick<WorkflowCardSummary, "kind" | "source">) {
  return card.kind === "lead" ? card.source?.trim() || "Lead" : WORKFLOW_KINDS[card.kind];
}

/** What needs a click comes first in a column; then what Asmaa is reading; then everything idle by recent activity. */
const URGENCY = ["ready_to_book", "reply_ready", "needs_attention", "follow_up_due"];
function urgency(card: WorkflowCardSummary) {
  const index = URGENCY.findIndex((key) => has(card, key));
  if (index >= 0) return index;
  if (readPending(card)) return URGENCY.length;
  return URGENCY.length + 1;
}

/**
 * The board: the communication panel on the left (every conversation, read
 * or unread), then a card per deal or maybe lead in its column, left to
 * right. Asmaa reads cards in the background and writes at most one
 * recommendation each; nothing is sent or booked until someone approves it in
 * the card.
 */
export function WorkflowBoard({
  cards,
  panel,
  labels,
  flow = DEFAULT_WORKFLOW_FLOW,
  calendarsConnected,
  health = null,
  backgroundDrafting = false,
  initialCard = null,
}: {
  cards: WorkflowCardSummary[];
  panel: WorkflowPanelItem[];
  labels: WorkflowLabelDef[];
  flow?: WorkflowFlowGraph;
  calendarsConnected: number;
  /** Asmaa's health check: shown only when something is stuck. */
  health?: WorkflowScoreboard["health"] | null;
  /** Asmaa reads in the background; the board only shows her reads. */
  backgroundDrafting?: boolean;
  /** A card to open straight away (?card=). */
  initialCard?: string | null;
}) {
  const router = useRouter();
  // New messages, reads and moves land without anyone here: look again every so often.
  useEffect(() => {
    const timer = setInterval(() => {
      if (document.visibilityState === "visible") router.refresh();
    }, 20_000);
    return () => clearInterval(timer);
  }, [router]);
  const [openId, setOpenId] = useState<string | null>(initialCard);
  const [openArchived, setOpenArchived] = useState<Record<string, boolean>>({});
  const [toast, setToast] = useState<{ id: number; message: string; onUndo?: () => Promise<Result> } | null>(null);
  const [undoing, setUndoing] = useState(false);
  const showToast = (next: { message: string; onUndo?: () => Promise<Result> }) => {
    setToast({ id: Date.now(), ...next });
  };
  useEffect(() => {
    if (!toast) return;
    const timer = setTimeout(() => setToast(null), 6500);
    return () => clearTimeout(timer);
  }, [toast]);
  const [thinking, setThinking] = useState<string | null>(null);
  const [failed, setFailed] = useState<Record<string, string>>({});
  const tried = useRef(new Set<string>());
  const running = useRef(false);
  const [now, setNow] = useState(() => Date.now());

  // Cards they're still writing in wait until a minute after their last message.
  useEffect(() => {
    const waits = cards
      .filter((card) => readPending(card) && stillTyping(card, now))
      .map((card) => QUIET_MS - (now - new Date(card.activityAt).getTime()));
    if (!waits.length) return;
    const timer = setTimeout(() => {
      setNow(Date.now());
      router.refresh();
    }, Math.min(...waits) + 1000);
    return () => clearTimeout(timer);
  }, [cards, now, router]);

  // Without the background reader (a local copy), the open board reads due
  // cards itself, one at a time.
  useEffect(() => {
    if (backgroundDrafting || running.current) return;
    const next = cards.find((card) => readPending(card) && !tried.current.has(card.id) && !stillTyping(card, Date.now()));
    if (!next || tried.current.size >= MAX_AUTO) return;
    running.current = true;
    tried.current.add(next.id);
    setThinking(next.id);
    suggestNext(next.id)
      .then((result) => {
        if (!result.ok) setFailed((current) => ({ ...current, [next.id]: result.error ?? "Couldn't read it" }));
      })
      .finally(() => {
        running.current = false;
        setThinking(null);
        router.refresh();
      });
  }, [cards, now, router, backgroundDrafting]);

  const summary = cards.find((card) => card.id === openId) ?? null;
  // Someone wrote or called and we haven't answered: on top, the newest message first.
  const waiting = cards
    .filter((card) => card.unansweredSince)
    .sort((a, b) => b.unansweredSince!.localeCompare(a.unansweredSince!));

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      {health && (health.failed || health.overdue || health.callsWaiting) ? (
        <p className="border-b border-[var(--tag-red-border,var(--color-border))] bg-[var(--tag-red-bg)] px-[var(--gutter)] py-2 text-[13px] text-[var(--tag-red-text)]">
          Asmaa is behind:{" "}
          {[
            health.failed ? `${health.failed} card${health.failed === 1 ? "" : "s"} she couldn't read (red on the board)` : null,
            health.overdue ? `${health.overdue} lead${health.overdue === 1 ? "" : "s"} waiting more than 10 minutes for her` : null,
            health.callsWaiting ? `${health.callsWaiting} call${health.callsWaiting === 1 ? "" : "s"} still without notes from Quo` : null,
          ]
            .filter(Boolean)
            .join(", ")}
          .{" "}
          <Link href="/workflows?tab=flows" className="font-medium underline underline-offset-2">
            See the Playbook
          </Link>
        </p>
      ) : null}
      {waiting.length ? (
        <div
          role="status"
          className="flex flex-wrap items-center gap-x-2 gap-y-1.5 border-b border-[var(--tag-red-border,var(--color-border))] bg-[var(--tag-red-bg)] px-[var(--gutter)] py-2 text-[13px] text-[var(--tag-red-text)]"
        >
          <span className="flex items-center gap-1.5 font-semibold">
            <span className="h-2 w-2 rounded-full bg-[var(--tag-red-text)]" />
            {waiting.length} waiting for a reply
          </span>
          {waiting.map((card) => (
            <button
              key={card.id}
              type="button"
              onClick={() => setOpenId(card.id)}
              className="rounded-full border border-[var(--tag-red-border,var(--color-border))] bg-[var(--color-surface)] px-2.5 py-0.5 text-xs font-medium text-[var(--color-heading)] outline-none hover:border-[var(--tag-red-text)] focus-visible:shadow-[var(--focus-ring)]"
            >
              {card.name} <span className="font-normal text-[var(--tag-red-text)]">· {fmtRelativeTime(card.unansweredSince!)}</span>
            </button>
          ))}
        </div>
      ) : null}
      {calendarsConnected === 0 ? (
        <p className="border-b border-[var(--tag-yellow-border,var(--color-border))] bg-[var(--tag-yellow-bg)] px-[var(--gutter)] py-2 text-[13px] text-[var(--tag-yellow-text)]">
          No salesperson has a connected calendar, so Asmaa can&apos;t offer times.{" "}
          <Link href="/workflows?tab=settings" className="font-medium underline underline-offset-2">
            Set up salespeople
          </Link>
        </p>
      ) : null}
      <div className="min-h-0 flex-1 overflow-x-auto px-3 pb-3 pt-3">
        <div className="flex h-full gap-3">
          {/* The communication panel scrolls with the board, set apart from the columns: it isn't a step. */}
          <WorkflowPanel items={panel} onOpenCard={setOpenId} />
          <div aria-hidden="true" className="mx-1 w-px shrink-0 self-stretch bg-[var(--color-border-strong)]" />
          {WORKFLOW_BOARD_STAGES.map((stage) => {
            const archivedHome = (card: WorkflowCardSummary): "maybe" | "cold" | "warm" | "booked" => {
              if (card.closedFrom === "maybe" || card.closedFrom === "cold" || card.closedFrom === "warm" || card.closedFrom === "booked") {
                return card.closedFrom;
              }
              if (card.closedFrom === "proposal_sent" || card.closedFrom === "job_won") return "booked";
              return card.leadId ? "cold" : "maybe";
            };
            const inStage = cards.filter((card) => card.stage === stage.id);
            if (isOpen(stage.id)) inStage.sort((a, b) => urgency(a) - urgency(b) || b.activityAt.localeCompare(a.activityAt));
            // Waiting for a reply goes on top in every column, the newest message first.
            inStage.sort((a, b) => (a.unansweredSince ? 0 : 1) - (b.unansweredSince ? 0 : 1) || (b.unansweredSince ?? "").localeCompare(a.unansweredSince ?? ""));
            const archivedInStage = cards
              .filter((card) => card.stage === "closed" && archivedHome(card) === stage.id)
              .sort((a, b) => (b.closedAt ?? b.activityAt).localeCompare(a.closedAt ?? a.activityAt));
            const archivedOpen = Boolean(openArchived[stage.id]);
            const unanswered = inStage.filter((card) => card.unansweredSince).length;
            return (
              <section key={stage.id} aria-label={stage.name} className="flex h-full w-[248px] shrink-0 flex-col">
                <header className="flex h-8 items-center gap-2 px-1.5" title={stage.hint}>
                  <Dot color={TAG_DOT[stage.tone]} />
                  <h2 className="min-w-0 truncate text-[13px] font-semibold text-[var(--color-heading)]">{stage.name}</h2>
                  <span className="text-xs tabular-nums text-[var(--color-faint)]">{inStage.length}</span>
                  {unanswered ? (
                    <span title="Waiting for a reply" className="ml-auto rounded-full bg-[var(--tag-red-bg)] px-1.5 text-[11px] font-semibold tabular-nums text-[var(--tag-red-text)]">
                      {unanswered} waiting
                    </span>
                  ) : null}
                </header>
                <div className="flex min-h-0 flex-1 flex-col gap-2 overflow-y-auto rounded-[var(--radius)] bg-[var(--color-surface-2)] p-2 pb-4">
                  {[...inStage.filter((card) => !card.snoozed), ...inStage.filter((card) => card.snoozed)].map((card, index, all) => (
                    <Fragment key={card.id}>
                      {/* Cards with a reminder wait at the bottom, under a line. */}
                      {card.snoozed && !all[index - 1]?.snoozed ? (
                        <div className="mt-1 flex items-center gap-2 px-0.5 text-[11px] text-[var(--color-faint)] after:h-px after:flex-1 after:bg-[var(--color-border-strong)]">
                          Reminders · {all.length - index}
                        </div>
                      ) : null}
                      <BoardCard
                        card={card}
                        labels={labels}
                        thinking={thinking === card.id}
                        typing={readPending(card) && stillTyping(card, now)}
                        failed={failed[card.id]}
                        onOpen={() => setOpenId(card.id)}
                      />
                    </Fragment>
                  ))}
                  {!inStage.length && !archivedInStage.length ? (
                    <p className="py-8 text-center text-[13px] text-[var(--color-faint)]">Nothing here</p>
                  ) : null}
                  {archivedInStage.length ? (
                    <div className="mt-1 flex flex-col gap-2">
                      <ArchivedToggle
                        count={archivedInStage.length}
                        open={archivedOpen}
                        onToggle={() => setOpenArchived((current) => ({ ...current, [stage.id]: !current[stage.id] }))}
                      />
                      {archivedOpen
                        ? archivedInStage.map((card) => (
                            <BoardCard
                              key={card.id}
                              card={card}
                              labels={labels}
                              thinking={false}
                              typing={false}
                              onOpen={() => setOpenId(card.id)}
                            />
                          ))
                        : null}
                    </div>
                  ) : null}
                </div>
              </section>
            );
          })}
        </div>
      </div>
      {openId ? (
        <CardDialog
          key={openId}
          id={openId}
          summary={summary}
          labels={labels}
          flow={flow}
          backgroundDrafting={backgroundDrafting}
          onToast={showToast}
          onClose={() => setOpenId(null)}
          onRefresh={() => router.refresh()}
          onDone={() => {
            setOpenId(null);
            router.refresh();
          }}
        />
      ) : null}
      {toast ? (
        <div
          role="status"
          className="fixed bottom-5 left-1/2 z-[60] flex -translate-x-1/2 items-center gap-3 rounded-xl border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3.5 py-2.5 text-[13px] text-[var(--color-heading)] shadow-[var(--shadow-pop)]"
        >
          <span>{toast.message}</span>
          {toast.onUndo ? (
            <button
              type="button"
              disabled={undoing}
              onClick={async () => {
                const undo = toast.onUndo;
                if (!undo) return;
                setUndoing(true);
                const result = await undo().catch(() => ({ ok: false }));
                setUndoing(false);
                if (result.ok) {
                  setToast(null);
                  router.refresh();
                }
              }}
              className="rounded-md bg-[var(--color-brand-soft)] px-2.5 py-1 text-xs font-semibold text-[var(--color-brand-strong)] outline-none hover:brightness-110 focus-visible:shadow-[var(--focus-ring)] disabled:opacity-50"
            >
              {undoing ? "Undoing…" : "Undo"}
            </button>
          ) : null}
          <button
            type="button"
            aria-label="Dismiss notification"
            onClick={() => setToast(null)}
            className="text-[var(--color-muted)] hover:text-[var(--color-heading)]"
          >
            ×
          </button>
        </div>
      ) : null}
    </div>
  );
}

type CardTone = "green" | "purple" | "blue" | "yellow" | "orange" | "red";

/** Priority order for a card's highlight colour so each kind of work looks distinct at a glance. */
const ACTION_LABELS: [string, CardTone][] = [
  ["needs_attention", "red"],
  ["ready_to_book", "purple"],
  ["follow_up_due", "yellow"],
  ["reply_ready", "blue"],
];

// Calm 1px coloured border with a subtle soft halo (never flashing).
const ACTION_EDGE: Record<CardTone, string> = {
  green: "border-[color-mix(in_srgb,var(--tag-green-text)_65%,transparent)] ring-2 ring-[color-mix(in_srgb,var(--tag-green-text)_14%,transparent)] hover:border-[var(--tag-green-text)]",
  purple: "border-[color-mix(in_srgb,var(--tag-purple-text)_65%,transparent)] ring-2 ring-[color-mix(in_srgb,var(--tag-purple-text)_14%,transparent)] hover:border-[var(--tag-purple-text)]",
  blue: "border-[color-mix(in_srgb,var(--tag-blue-text)_65%,transparent)] ring-2 ring-[color-mix(in_srgb,var(--tag-blue-text)_14%,transparent)] hover:border-[var(--tag-blue-text)]",
  yellow: "border-[color-mix(in_srgb,var(--tag-yellow-text)_65%,transparent)] ring-2 ring-[color-mix(in_srgb,var(--tag-yellow-text)_14%,transparent)] hover:border-[var(--tag-yellow-text)]",
  orange: "border-[color-mix(in_srgb,var(--tag-orange-text)_65%,transparent)] ring-2 ring-[color-mix(in_srgb,var(--tag-orange-text)_14%,transparent)] hover:border-[var(--tag-orange-text)]",
  red: "border-[color-mix(in_srgb,var(--tag-red-text)_65%,transparent)] ring-2 ring-[color-mix(in_srgb,var(--tag-red-text)_14%,transparent)] hover:border-[var(--tag-red-text)]",
};

const STATUS_TONE: Record<CardTone, { text: string; dot: string }> = {
  green: { text: "text-[var(--tag-green-text)]", dot: "bg-[var(--tag-green-text)]" },
  purple: { text: "text-[var(--tag-purple-text)]", dot: "bg-[var(--tag-purple-text)]" },
  blue: { text: "text-[var(--tag-blue-text)]", dot: "bg-[var(--tag-blue-text)]" },
  yellow: { text: "text-[var(--tag-yellow-text)]", dot: "bg-[var(--tag-yellow-text)]" },
  orange: { text: "text-[var(--tag-orange-text)]", dot: "bg-[var(--tag-orange-text)]" },
  red: { text: "text-[var(--tag-red-text)]", dot: "bg-[var(--tag-red-text)]" },
};

function actionTone(card: WorkflowCardSummary): CardTone | null {
  if (!isOpen(card.stage)) return null;
  return ACTION_LABELS.find(([key]) => card.labels.some((label) => label.key === key))?.[1] ?? null;
}

function BoardCard({
  card,
  labels,
  thinking,
  typing,
  failed,
  onOpen,
}: {
  card: WorkflowCardSummary;
  labels: WorkflowLabelDef[];
  thinking: boolean;
  typing: boolean;
  failed?: string;
  onOpen: () => void;
}) {
  const attention = card.labels.find((label) => label.key === "needs_attention")?.reason;
  const closedWhy = card.stage === "closed" ? card.labels.find((label) => label.key.startsWith("closed_"))?.reason : null;
  const line =
    card.stage === "booked" && card.appointment
      ? `${fmtDateTime(card.appointment.startsAt)}${card.appointment.with ? ` with ${card.appointment.with}` : ""}`
      : (attention ?? closedWhy ?? (card.suggestion?.summary || card.latest));
  const archived = card.stage === "closed";
  // The column says where it is; labels say what's going on. Don't repeat Booked's own reason.
  const shown = card.labels.filter((label) => !((card.stage === "booked" || archived) && label.key.startsWith("closed_")));
  const snoozed = Boolean(card.snoozed);
  // A Cold form lead nobody has answered yet: always green so fresh leads stand out calmly.
  const newLead =
    !snoozed && !archived && Boolean(card.unansweredSince) && card.kind === "lead" && card.stage === "cold" && !has(card, "waiting_on_them") && !has(card, "follow_up_due");
  // Back from a snooze on its reminder date (they didn't message first).
  const reminder = !archived && Boolean(card.unansweredSince && card.snoozedUntil && Date.parse(card.unansweredSince) === Date.parse(card.snoozedUntil));
  const labelTone = archived ? null : actionTone(card);
  // Let each state keep its own colour instead of turning every waiting card red.
  const edge: CardTone | null = archived || snoozed
    ? null
    : newLead
      ? "green"
      : reminder
        ? "orange"
        : labelTone ?? (card.unansweredSince ? "red" : null);
  const statusTone: CardTone = edge ?? "red";
  const statusLabel = newLead
    ? "New lead"
    : reminder
      ? "Reminder"
      : has(card, "needs_attention")
        ? "Needs attention"
        : has(card, "ready_to_book")
          ? "Ready to book"
          : "Waiting for a reply";
  return (
    <article
      className={cn(
        "relative shrink-0 rounded-[10px] border px-3.5 py-3 transition-[border-color,box-shadow,opacity]",
        archived
          ? "border-[var(--color-border)] bg-[var(--color-surface)] opacity-60 hover:border-[var(--color-border-strong)] hover:opacity-100"
          : snoozed
            ? "border-dashed border-[var(--color-border-strong)] bg-[var(--color-surface)] opacity-75 hover:opacity-100"
            : cn(
                "bg-[var(--color-surface)] shadow-[0_1px_2px_rgb(16_24_40/0.04)] hover:shadow-[0_2px_6px_rgb(16_24_40/0.07)]",
                edge ? ACTION_EDGE[edge] : "border-[var(--color-border)] hover:border-[var(--color-border-strong)]",
              ),
      )}
    >
      {!archived && (newLead || card.unansweredSince) ? (
        <p className={cn("mb-1 flex items-center gap-1.5 text-[11px] font-semibold", STATUS_TONE[statusTone].text)}>
          <span className={cn("h-1.5 w-1.5 rounded-full", STATUS_TONE[statusTone].dot)} />
          {statusLabel} · {fmtRelativeTime(card.unansweredSince ?? card.activityAt)}
        </p>
      ) : null}
      <div className="flex items-baseline gap-2">
        <button
          type="button"
          onClick={onOpen}
          data-demo-name="1"
          className="min-w-0 flex-1 truncate text-left text-[13.5px] font-semibold leading-5 text-[var(--color-heading)] outline-none before:absolute before:inset-0 before:rounded-[inherit] focus-visible:before:shadow-[var(--focus-ring)]"
        >
          {card.name}
        </button>
        <span className="shrink-0 text-[11px] tabular-nums text-[var(--color-faint)]">{fmtRelativeTime(card.activityAt)}</span>
      </div>
      <p className="truncate text-[11px] leading-[14px] text-[var(--color-faint)]">
        {cameIn(card)}
        {card.address ? ` · ${card.address.split(",")[0]}` : ""}
      </p>
      {line ? <p className="mt-1.5 line-clamp-2 text-xs leading-[17px] text-[var(--color-text)]">{line}</p> : null}
      {shown.length ? <LabelTags labels={shown} defs={labels} max={3} className="mt-2" /> : null}
      {isOpen(card.stage) ? (
        <div className="mt-2.5 flex items-center gap-1.5 border-t border-[var(--color-border)] pt-2 text-xs font-medium">
          {thinking ? (
            <span className="inline-flex items-center gap-1.5 text-[var(--color-muted)]">
              <Spinner className="h-3 w-3" /> Asmaa is reading…
            </span>
          ) : typing ? (
            <span className="text-[var(--color-muted)]">Waiting for them to finish…</span>
          ) : readPending(card) && card.readFailed ? (
            <span className="truncate text-[var(--tag-red-text)]" title={card.readFailed}>
              Asmaa couldn&apos;t read it: open to see why
            </span>
          ) : readPending(card) ? (
            <span className="inline-flex items-center gap-1.5 text-[var(--color-muted)]">
              <Spinner className="h-3 w-3" /> Asmaa is reading…
            </span>
          ) : failed ? (
            <span className="truncate text-[var(--tag-red-text)]" title={failed}>
              Asmaa couldn&apos;t read it
            </span>
          ) : snoozed ? (
            <span className="inline-flex min-w-0 items-center gap-1.5 text-[var(--tag-yellow-text)]">
              <Bell className="h-3.5 w-3.5 shrink-0" />
              <span className="truncate">
                {card.snoozedUntil ? `Reminder ${fmtFollowUp(card.snoozedUntil)}` : "Paused until they reply"}
              </span>
            </span>
          ) : card.followUpAt ? (
            <span className="inline-flex min-w-0 items-center gap-1.5 text-[var(--color-brand)]">
              <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.8" className="h-3.5 w-3.5 shrink-0">
                <circle cx="10" cy="10" r="7" />
                <path d="M10 6v4l2.5 2" strokeLinecap="round" />
              </svg>
              <span className="truncate">Follow up {fmtFollowUp(card.followUpAt)}</span>
            </span>
          ) : has(card, "ready_to_book") || has(card, "reply_ready") || has(card, "follow_up_due") ? (
            <span className="inline-flex min-w-0 items-center gap-1.5 text-[var(--tag-green-text)]">
              <span className="relative flex h-2 w-2 shrink-0">
                <span className="absolute inline-flex h-full w-full animate-ping rounded-full bg-[var(--tag-green-text)] opacity-60" />
                <span className="relative inline-flex h-2 w-2 rounded-full bg-[var(--tag-green-text)]" />
              </span>
              <span className="truncate">
                {has(card, "ready_to_book") ? "Ready to book" : "Follow-up due now"}
              </span>
            </span>
          ) : has(card, "needs_attention") ? (
            <span className="inline-flex min-w-0 items-center gap-1.5 text-[var(--tag-red-text)]">
              <span className="h-2 w-2 shrink-0 rounded-full bg-[var(--tag-red-text)]" />
              <span className="truncate">Needs attention</span>
            </span>
          ) : (
            <span className="inline-flex min-w-0 items-center gap-1.5 font-normal text-[var(--color-muted)]">
              <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className="h-3.5 w-3.5 shrink-0">
                <path d="M5 10.5l3.2 3.2L15 7" />
              </svg>
              <span className="truncate">No reply needed</span>
            </span>
          )}
        </div>
      ) : null}
    </article>
  );
}

const emptyLead: WorkflowLeadFields = { name: null, address: null, email: null, phone: null, request: null };
const SLOT = TIME_SLOT;

type Step = WorkflowSuggestion["action"];
type Result = { ok: boolean; error?: string };

const SPARK = "M12 2l2.2 6.8L21 11l-6.800 2.200L12 20l-2.200-6.800L3 11l6.800-2.200z";

function Spark({ className }: { className?: string }) {
  return (
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="currentColor" className={cn("h-3.5 w-3.5 shrink-0", className)}>
      <path d={SPARK} />
    </svg>
  );
}

/** A quiet text button for the alternatives. */
function Quiet({ children, onClick, disabled }: { children: React.ReactNode; onClick: () => void; disabled?: boolean }) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className="text-[13px] font-medium text-[var(--color-muted)] outline-none hover:text-[var(--color-heading)] focus-visible:underline disabled:opacity-50"
    >
      {children}
    </button>
  );
}

type DividerTone = "neutral" | "good" | "bad" | "active" | "warn";

type FeedItem =
  | { at: string; order?: number; type: "message"; message: WorkflowMessage }
  | { at: string; order?: number; type: "request"; text: string }
  | { at: string; order?: number; type: "flow"; tone: DividerTone; label: string; meta?: string | null };

/** Staff milestones worth showing inline as hairline flow dividers; Asmaa's reads & backfills live in History. */
const CONVERSATION_EVENTS = new Set([
  "booked",
  "closed",
  "reopened",
  "confirmed_lead",
  "snoozed",
  "woke",
  "dismissed",
  "undismissed",
  "ai_off",
]);

function FlowDivider({ tone, label, meta }: { tone: DividerTone; label: string; meta?: string | null }) {
  const lineCls = tone === "bad" ? "bg-[var(--tag-red-border)]" : "bg-[var(--color-border)]";
  const dotCls =
    tone === "bad"
      ? "bg-[var(--tag-red-text)]"
      : tone === "good"
        ? "bg-[var(--tag-green-text)]"
        : tone === "active"
          ? "bg-[var(--color-brand)]"
          : tone === "warn"
            ? "bg-[var(--tag-yellow-text)]"
            : "bg-[var(--color-faint)]";
  const textCls =
    tone === "bad"
      ? "font-semibold text-[var(--tag-red-text)]"
      : tone === "good"
        ? "font-medium text-[var(--tag-green-text)]"
        : tone === "active"
          ? "font-medium text-[var(--color-brand-strong)]"
          : tone === "warn"
            ? "font-medium text-[var(--tag-yellow-text)]"
            : "text-[var(--color-muted)]";
  return (
    <div className="flex items-center gap-3 py-0.5 text-[11.5px]">
      <span aria-hidden="true" className={cn("h-px flex-1", lineCls)} />
      <span className={cn("inline-flex max-w-[84%] items-center gap-1.5 text-center leading-4", textCls)}>
        <span aria-hidden="true" className={cn("h-1.5 w-1.5 shrink-0 rounded-full", dotCls)} />
        <span className="truncate">{label}</span>
        {meta ? <span className="shrink-0 tabular-nums opacity-70">{meta}</span> : null}
      </span>
      <span aria-hidden="true" className={cn("h-px flex-1", lineCls)} />
    </div>
  );
}

/**
 * Everything with this contact, oldest first: hairline flow milestones (entry,
 * 5-min call SLA pass/fail, stage moves, staff actions), their request, texts,
 * calls, voicemails, emails, and what's next in the flow.
 */
function Activity({ card, onReload }: { card: WorkflowCardDetail; onReload?: () => void }) {
  const end = useRef<HTMLDivElement>(null);
  // Braces: scrollIntoView returns a promise in newer Chrome, and an effect may only return a clean-up.
  useEffect(() => {
    end.current?.scrollIntoView({ block: "end" });
  }, [card]);

  const liveMessages = card.messages.filter((message) => !message.scheduled);
  const arrivedAt = card.createdAt ?? liveMessages[0]?.at ?? null;
  const arrivedMs = arrivedAt ? Date.parse(arrivedAt) : NaN;
  const nowMs = Date.now();
  const slaMs = 5 * 60_000;
  // Only true inbound form leads (no prior conversation before arrival) have the 5-minute Cold Call SLA.
  const hasPriorActivity =
    Number.isFinite(arrivedMs) && liveMessages.some((message) => Date.parse(message.at) < arrivedMs - 120_000);
  const isFreshFormLead = card.kind === "lead" && Number.isFinite(arrivedMs) && !hasPriorActivity;

  const flowItems: FeedItem[] = [];

  // 1. Entry hairline
  if (arrivedAt && Number.isFinite(arrivedMs)) {
    flowItems.push({
      at: arrivedAt,
      order: 0,
      type: "flow",
      tone: "neutral",
      label: card.kind === "lead" ? `Lead came in · ${card.source?.trim() || "Website form"}` : `Opened · ${WORKFLOW_KINDS[card.kind]}`,
      meta: fmtTime(arrivedAt),
    });
  }

  // 2. Cold/form lead 5-minute Call SLA check
  let pendingCallSlaMins: number | null = null;
  if (isFreshFormLead) {
    const firstOutCall = liveMessages.find(
      (message) => message.channel === "call" && message.direction === "outbound" && Date.parse(message.at) >= arrivedMs - 60_000,
    );
    const callMs = firstOutCall ? Date.parse(firstOutCall.at) : NaN;
    if (firstOutCall && Number.isFinite(callMs) && callMs <= arrivedMs + slaMs) {
      const mins = Math.max(0, Math.round((callMs - arrivedMs) / 60_000));
      flowItems.push({
        at: firstOutCall.at,
        order: 0,
        type: "flow",
        tone: "good",
        label: mins > 0 ? `Called within 5 min (${mins}m)` : "Called within 5 min",
        meta: fmtTime(firstOutCall.at),
      });
    } else if (nowMs >= arrivedMs + slaMs) {
      const deadlineIso = new Date(arrivedMs + slaMs).toISOString();
      flowItems.push({
        at: deadlineIso,
        order: 0,
        type: "flow",
        tone: "bad",
        label: "Failed to call within 5 min",
        meta: fmtTime(deadlineIso),
      });
    } else {
      const left = Math.max(1, Math.ceil((arrivedMs + slaMs - nowMs) / 60_000));
      if (Number.isFinite(left) && left <= 5) pendingCallSlaMins = left;
    }
  }

  // 3. First text milestone for form leads
  const firstOutText = liveMessages.find(
    (message) => message.direction === "outbound" && message.channel !== "call" && !message.failed && (!Number.isFinite(arrivedMs) || Date.parse(message.at) >= arrivedMs - 60_000),
  );
  if (card.kind === "lead" && firstOutText) {
    flowItems.push({
      at: firstOutText.at,
      order: 0,
      type: "flow",
      tone: "good",
      label: firstOutText.channel === "email" ? "First email sent" : "First text sent",
      meta: fmtTime(firstOutText.at),
    });
  }

  // 4. Meaningful trail events (staff milestones, stage moves)
  for (const line of card.trail ?? []) {
    if (line.actor === "manager" && line.check && CONVERSATION_EVENTS.has(line.check)) {
      const prefix = line.by ? `${line.by} · ` : "";
      const tone: DividerTone =
        line.check === "booked" || line.check === "confirmed_lead"
          ? "good"
          : line.check === "reopened"
            ? "active"
            : "neutral";
      flowItems.push({
        at: line.at,
        order: 2,
        type: "flow",
        tone,
        label: `${prefix}${fmtTrailSummary(line.summary, line.check)}`,
        meta: fmtTime(line.at),
      });
      continue;
    }
    if (line.from && line.to && line.from !== line.to && line.actor === "rule") {
      const target = stageOf(line.to).name;
      flowItems.push({
        at: line.at,
        order: 2,
        type: "flow",
        tone: line.to === "booked" || line.to === "warm" || line.to === "job_won" ? "good" : "neutral",
        label: `Moved to ${target}`,
        meta: fmtTime(line.at),
      });
    }
  }

  const items: FeedItem[] = [
    ...flowItems,
    ...card.notes.map((text): FeedItem => ({ at: arrivedAt ?? new Date().toISOString(), order: 1, type: "request", text })),
    ...liveMessages.map((message): FeedItem => ({ at: message.at, order: 1, type: "message", message })),
  ].sort((a, b) => Date.parse(a.at) - Date.parse(b.at) || (a.order ?? 1) - (b.order ?? 1));

  // Latest message timestamp for the bottom Swiss-type footer (touchpoints + quiet time + follow-up timer).
  let lastMessageAt: string | null = null;
  if (isOpen(card.stage)) {
    for (let i = items.length - 1; i >= 0; i -= 1) {
      const it = items[i];
      if (it.type === "message") {
        lastMessageAt = it.at;
        break;
      }
    }
  }

  // 5. Live "what's next" hairline at the bottom of the thread
  const attentionReason = card.labels.find((label) => label.key === "needs_attention")?.reason ?? null;
  let nextFlow: { tone: DividerTone; label: string; meta?: string | null } | null = null;
  if (card.snoozed) {
    nextFlow =
      lastMessageAt
        ? null
        : {
            tone: "neutral",
            label: card.snoozedUntil ? `Reminder · ${fmtFollowUp(card.snoozedUntil, card.timezone)}` : "Paused until they message",
          };
  } else if (isOpen(card.stage)) {
    if (pendingCallSlaMins !== null && !firstOutText) {
      nextFlow = { tone: "active", label: "Next: Call within 5 min", meta: `${pendingCallSlaMins}m left` };
    } else if (card.suggestion?.action === "book") {
      nextFlow = { tone: "good", label: "Next: Confirm & book estimate below" };
    } else if (has(card, "needs_attention")) {
      nextFlow = {
        tone: "bad",
        label: attentionReason ? `Next: Needs your attention · ${attentionReason}` : "Next: Needs your attention",
      };
    } else if (has(card, "waiting_on_them") && card.followUpAt && !lastMessageAt) {
      nextFlow = {
        tone: "neutral",
        label: `Waiting for reply · Follow-up ${fmtFollowUp(card.followUpAt)}`,
      };
    } else if (card.readStep) {
      nextFlow = { tone: "neutral", label: "Asmaa is reading…" };
    }
  }

  // Reminders waiting for their time: not sent, so not in the thread.
  const scheduled = card.messages.filter((message) => message.scheduled);

  if (!items.length && !scheduled.length && !nextFlow) return <p className="text-[13px] text-[var(--color-faint)]">Nothing yet.</p>;
  let lastDay = "";
  return (
    <div className="flex flex-col gap-2.5">
      {items.map((item, index) => {
        const day = dayKey(item.at);
        const newDay = day !== lastDay;
        lastDay = day;
        return (
          <Fragment key={index}>
            {newDay ? (
              <div className="self-center pt-1 text-[11.5px] font-medium text-[var(--color-faint)]">{fmtDate(day)}</div>
            ) : null}
            <FeedRow item={item} />
          </Fragment>
        );
      })}
      {nextFlow ? <FlowDivider tone={nextFlow.tone} label={nextFlow.label} meta={nextFlow.meta} /> : null}
      {scheduled.length ? <Scheduled messages={scheduled} /> : null}
      {lastMessageAt ? <MessageFollowUpBar card={card} lastMessageAt={lastMessageAt} onReload={onReload} /> : null}
      <div ref={end} />
    </div>
  );
}

/** Live countdown like "in 2h 32m 14s", "in 26m 14s", "in 2d" for an upcoming follow-up timestamp. */
function fmtFollowUpIn(iso: string, nowMs = Date.now(), showSeconds = false): string {
  const diffSec = Math.floor((Date.parse(iso) - nowMs) / 1000);
  if (diffSec <= 0) return "due now";
  if (showSeconds && diffSec < 86_400) {
    const hours = Math.floor(diffSec / 3600);
    const mins = Math.floor((diffSec % 3600) / 60);
    const secs = diffSec % 60;
    if (hours >= 1) return `in ${hours}h ${String(mins).padStart(2, "0")}m ${String(secs).padStart(2, "0")}s`;
    if (mins === 0) return `in ${secs}s`;
    return `in ${mins}m ${String(secs).padStart(2, "0")}s`;
  }
  const diffMin = Math.round(diffSec / 60);
  if (diffMin <= 0) return "due now";
  if (diffMin < 60) return `in ${diffMin}m`;
  const hours = Math.floor(diffMin / 60);
  const mins = diffMin % 60;
  if (hours < 24) return mins >= 5 ? `in ${hours}h ${mins}m` : `in ${hours}h`;
  const days = Math.round(hours / 24);
  return `in ${days}d`;
}

/** Short timestamp like "Wed 10:32 a.m." for the quiet-since sublabel. */
function fmtQuietStamp(iso: string, timeZone?: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "";
  return new Intl.DateTimeFormat("en-CA", {
    weekday: "short",
    hour: "numeric",
    minute: "2-digit",
    ...(timeZone ? { timeZone } : {}),
  }).format(d);
}

/** Human elapsed time since the last message, like "37m", "2h 10m", "1d 3h". */
function fmtElapsedSince(iso: string, nowMs = Date.now()): string {
  const diffSec = Math.max(0, Math.floor((nowMs - Date.parse(iso)) / 1000));
  if (diffSec < 60) return "just now";
  const mins = Math.floor(diffSec / 60);
  if (mins < 60) return `${mins}m`;
  const hours = Math.floor(mins / 60);
  const remMins = mins % 60;
  if (hours < 24) return remMins >= 5 ? `${hours}h ${remMins}m` : `${hours}h`;
  const days = Math.floor(hours / 24);
  const remHours = hours % 24;
  return remHours > 0 ? `${days}d ${remHours}h` : `${days}d`;
}

/** Format an ISO timestamp as a local datetime-local input value (YYYY-MM-DDTHH:MM). */
function toLocalDatetimeInput(iso: string | null): string {
  const d = iso ? new Date(iso) : new Date(Date.now() + 24 * 3_600_000);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

/** Tomorrow at 8:00 AM local time (operating hours open) as ISO string. */
function tomorrowMorningIso(): string {
  const d = new Date();
  d.setDate(d.getDate() + 1);
  d.setHours(8, 0, 0, 0);
  return d.toISOString();
}

/**
 * Swiss-type thread footer directly below the last message:
 * - Left: Touchpoints summary (calls, texts, replies, Day N)
 * - Right: Quiet since directly beside a live-ticking interactive Next follow-up (or Reminder) timer.
 */
function MessageFollowUpBar({
  card,
  lastMessageAt,
  onReload,
}: {
  card: WorkflowCardDetail;
  lastMessageAt: string;
  onReload?: () => void;
}) {
  const [editing, setEditing] = useState(false);
  const [customVal, setCustomVal] = useState(() => toLocalDatetimeInput(card.followUpAt));
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();
  const [nowMs, setNowMs] = useState(() => Date.now());

  useEffect(() => {
    setCustomVal(toLocalDatetimeInput(card.followUpAt));
  }, [card.followUpAt]);

  const activeTargetIso = card.snoozed ? card.snoozedUntil : card.followUpAt;
  const targetMs = activeTargetIso ? Date.parse(activeTargetIso) : null;
  const liveSeconds = Boolean(targetMs && targetMs > nowMs && targetMs - nowMs < 86_400_000);

  useEffect(() => {
    const timer = setInterval(() => setNowMs(Date.now()), liveSeconds ? 1000 : 30_000);
    return () => clearInterval(timer);
  }, [liveSeconds]);

  const applyFollowUp = (iso: string | null) => {
    setError("");
    startTransition(async () => {
      const res = await setWorkflowFollowUp(card.id, iso);
      if (!res.ok) {
        setError(res.error ?? "Couldn't update follow-up.");
        return;
      }
      setEditing(false);
      onReload?.();
    });
  };

  // Touchpoints summary from real (non-scheduled, non-failed) thread activity
  let outCalls = 0;
  let outTexts = 0;
  let inReplies = 0;
  for (const m of card.messages) {
    if (m.scheduled || m.failed) continue;
    if (m.direction === "outbound") {
      if (m.channel === "call") outCalls += 1;
      else outTexts += 1;
    } else if (m.direction === "inbound") {
      if (m.channel !== "call" || m.call?.answered) inReplies += 1;
    }
  }
  const touchParts = [
    outCalls > 0 ? `${outCalls} ${outCalls === 1 ? "call" : "calls"}` : null,
    outTexts > 0 ? `${outTexts} ${outTexts === 1 ? "text" : "texts"}` : null,
  ].filter(Boolean);
  const touchHeadline = touchParts.length ? touchParts.join(" · ") : "No outreach yet";
  const createdMs = Date.parse(card.createdAt);
  const dayNum = Number.isNaN(createdMs) ? 1 : Math.max(1, Math.floor((nowMs - createdMs) / 86_400_000) + 1);

  const remainingMs = targetMs ? targetMs - nowMs : null;
  const overdue = remainingMs !== null && remainingMs <= 0;
  const soon = remainingMs !== null && remainingMs > 0 && remainingMs <= 30 * 60_000;
  const draftDueNow =
    !card.snoozed &&
    !card.followUpAt &&
    (card.suggestion?.action === "text" ||
      card.suggestion?.action === "book" ||
      has(card, "reply_ready") ||
      has(card, "follow_up_due"));
  const accentColor = overdue
    ? "var(--color-bad)"
    : soon
      ? "var(--color-warn)"
      : "var(--color-brand)";
  const elapsedLabel = fmtElapsedSince(lastMessageAt, nowMs);
  const quietStamp = fmtQuietStamp(lastMessageAt, card.timezone);

  return (
    <div className="mt-1 flex flex-col gap-2 border-t border-[var(--color-border)] pt-3">
      <div className="flex flex-wrap items-start justify-between gap-x-6 gap-y-3">
        {/* Left: Touchpoints */}
        <div>
          <div className="text-[10px] font-medium uppercase tracking-wider text-[var(--color-muted)]">Touchpoints</div>
          <div className="mt-1 text-[13.5px] font-semibold leading-tight tracking-tight tabular-nums text-[var(--color-heading)]">
            {touchHeadline}
          </div>
          <div className="mt-0.5 text-[11.5px] text-[var(--color-muted)]">
            {inReplies} {inReplies === 1 ? "reply" : "replies"} · Day {dayNum}
          </div>
        </div>

        {/* Right: Quiet since beside live interactive Next follow-up timer */}
        <div className="flex items-start gap-5">
          <div className="text-right">
            <div className="text-[10px] font-medium uppercase tracking-wider text-[var(--color-muted)]">Quiet since</div>
            <div className="mt-0.5 text-[15px] font-semibold leading-tight tracking-tight tabular-nums text-[var(--color-heading)]">
              {elapsedLabel === "just now" ? "Just now" : elapsedLabel}
            </div>
            {quietStamp ? <div className="mt-0.5 text-[11.5px] text-[var(--color-muted)]">{quietStamp}</div> : null}
          </div>

          <div className="h-10 w-px self-center bg-[var(--color-border)]" />

          <div className="text-right">
            <div className="text-[10px] font-medium uppercase tracking-wider text-[var(--color-muted)]">
              {card.snoozed ? "Reminder" : "Next follow-up"}
            </div>
            {card.snoozed ? (
              <>
                <div className="mt-1 inline-flex items-center gap-1.5 rounded-full border border-[var(--tag-yellow-text)]/20 bg-[var(--tag-yellow-bg)] px-2.5 py-0.5 text-[12.5px] font-semibold tabular-nums text-[var(--tag-yellow-text)]">
                  <span className="h-1.5 w-1.5 rounded-full bg-[var(--tag-yellow-text)]" />
                  <span>{card.snoozedUntil ? fmtFollowUpIn(card.snoozedUntil, nowMs, true) : "Paused"}</span>
                </div>
                <div className="mt-1 text-[11.5px] text-[var(--color-muted)]">
                  {card.snoozedUntil ? fmtFollowUp(card.snoozedUntil, card.timezone) : "Until they reply"}
                </div>
              </>
            ) : (
              <>
                <Popover
                  open={editing}
                  onOpenChange={setEditing}
                  align="end"
                  side="top"
                  className="w-64 p-1.5 text-left"
                  trigger={
                    <button
                      type="button"
                      disabled={pending}
                      aria-expanded={editing}
                      onClick={() => setEditing((v) => !v)}
                      className={cn(
                        "mt-1 inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-[12.5px] font-semibold tabular-nums transition-colors disabled:opacity-50",
                        draftDueNow
                          ? "border-[var(--color-brand)]/40 bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)] hover:border-[var(--color-brand)]"
                          : !card.followUpAt
                            ? "border-[var(--color-border-strong)] bg-[var(--color-surface-2)] text-[var(--color-heading)] hover:border-[var(--color-brand)] hover:text-[var(--color-brand)]"
                            : overdue
                              ? "border-[var(--tag-red-border)] bg-[var(--tag-red-bg)] text-[var(--tag-red-text)] hover:brightness-95"
                              : soon
                                ? "border-[var(--tag-yellow-text)]/25 bg-[var(--tag-yellow-bg)] text-[var(--tag-yellow-text)] hover:brightness-95"
                                : "border-[var(--color-brand)]/25 bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)] hover:border-[var(--color-brand)]",
                      )}
                    >
                      {draftDueNow ? (
                        <span className="relative flex h-2 w-2">
                          <span className="absolute inline-flex h-full w-full animate-ping rounded-full bg-[var(--color-brand)] opacity-60" />
                          <span className="relative inline-flex h-2 w-2 rounded-full bg-[var(--color-brand)]" />
                        </span>
                      ) : card.followUpAt ? (
                        <span className="h-1.5 w-1.5 rounded-full" style={{ backgroundColor: accentColor }} />
                      ) : null}
                      <span>
                        {draftDueNow
                          ? "Due now"
                          : card.followUpAt
                            ? fmtFollowUpIn(card.followUpAt, nowMs, true)
                            : "Set follow-up"}
                      </span>
                      <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="2" className="h-3 w-3 opacity-70">
                        <path d="M6 8l4 4 4-4" strokeLinecap="round" strokeLinejoin="round" />
                      </svg>
                    </button>
                  }
                >
                  <div className="space-y-0.5">
                    {draftDueNow ? (
                      <div className="px-2 py-1 text-[11px] font-medium text-[var(--color-muted)]">Push follow-up to…</div>
                    ) : null}
                    <MenuItem onClick={() => applyFollowUp(new Date(Date.now() + 3 * 3_600_000).toISOString())}>
                      <span className="flex-1">In 3 hours</span>
                    </MenuItem>
                    <MenuItem onClick={() => applyFollowUp(tomorrowMorningIso())}>
                      <span className="flex-1">Tomorrow · 8:00 AM</span>
                    </MenuItem>
                    <MenuItem onClick={() => applyFollowUp(new Date(Date.now() + 2 * 86_400_000).toISOString())}>
                      <span className="flex-1">In 2 days</span>
                    </MenuItem>
                    <MenuItem onClick={() => applyFollowUp(new Date(Date.now() + 7 * 86_400_000).toISOString())}>
                      <span className="flex-1">In 1 week</span>
                    </MenuItem>
                  </div>
                  <div className="my-1.5 border-t border-[var(--color-border)] pt-1.5">
                    <div className="flex items-center gap-1.5 px-1">
                      <input
                        type="datetime-local"
                        aria-label="Custom follow-up time"
                        value={customVal}
                        onChange={(e) => setCustomVal(e.target.value)}
                        className="min-w-0 flex-1 rounded-[var(--radius-control)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2 py-1 text-[11.5px] text-[var(--color-heading)] outline-none focus:border-[var(--color-brand)]"
                      />
                      <Button
                        size="sm"
                        variant="primary"
                        disabled={pending || !customVal}
                        onClick={() => {
                          const parsed = new Date(customVal);
                          if (!Number.isNaN(parsed.getTime())) applyFollowUp(parsed.toISOString());
                        }}
                      >
                        {pending ? <Spinner className="h-3 w-3" /> : "Save"}
                      </Button>
                    </div>
                  </div>
                  {card.followUpAt ? (
                    <div className="border-t border-[var(--color-border)] pt-1">
                      <MenuItem
                        onClick={() => applyFollowUp(null)}
                        className="text-[var(--color-bad)] hover:bg-[var(--color-bad-soft)] hover:text-[var(--color-bad)]"
                      >
                        Turn off follow-up
                      </MenuItem>
                    </div>
                  ) : null}
                  {error ? <p className="px-2 pt-1 text-[11px] text-[var(--color-bad)]">{error}</p> : null}
                </Popover>
                {draftDueNow ? (
                  <div className="mt-1 text-[11.5px] text-[var(--color-muted)]">
                    {card.suggestion?.action === "book" ? "Booking ready below" : "Draft ready below"}
                  </div>
                ) : card.followUpAt ? (
                  <div className="mt-1 text-[11.5px] text-[var(--color-muted)]">
                    {fmtFollowUp(card.followUpAt, card.timezone)}
                  </div>
                ) : null}
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}

/** Messages that go out on their own later, such as an appointment's reminders. Not sent yet. */
function Scheduled({ messages }: { messages: WorkflowMessage[] }) {
  return (
    <section className="mt-3 rounded-xl border border-dashed border-[var(--color-border-strong)] px-3 py-2.5">
      <h4 className="flex items-center gap-1.5 text-xs font-semibold text-[var(--color-muted)]">
        <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.8" className="h-3.5 w-3.5">
          <circle cx="10" cy="10" r="7" />
          <path d="M10 6v4l2.5 2" />
        </svg>
        Not sent yet · goes out automatically
      </h4>
      <ul className="mt-2 flex flex-col gap-2">
        {messages.map((message, index) => (
          <li key={index} className="text-[13px]">
            <span className="block text-xs font-medium text-[var(--color-heading)]">
              {message.channel === "email" ? "Email" : "Text"} · {fmtDateTime(message.at)}
            </span>
            <span className="line-clamp-2 text-[var(--color-muted)]">{message.text}</span>
          </li>
        ))}
      </ul>
    </section>
  );
}

/** Plays a call's recording or voicemail; the link is fetched from Quo when play is pressed. */
function CallAudio({ callId }: { callId: string }) {
  const [missing, setMissing] = useState(false);
  if (missing) return <p className="my-1 text-xs text-[var(--color-muted)]">No recording.</p>;
  return (
    <audio
      controls
      preload="none"
      src={`/api/calls/${encodeURIComponent(callId)}/audio`}
      onError={() => setMissing(true)}
      className="my-1.5 h-9 w-full min-w-56"
    />
  );
}

function FeedRow({ item }: { item: FeedItem }) {
  const pill = "max-w-[90%] self-center rounded-xl bg-[var(--color-surface-2)] px-2.5 py-1 text-center text-xs text-[var(--color-muted)]";
  if (item.type === "flow") {
    return <FlowDivider tone={item.tone} label={item.label} meta={item.meta} />;
  }
  if (item.type === "request") {
    return (
      <div className={pill}>
        <span className="font-medium text-[var(--color-heading)]">Their request · </span>
        {item.text} <span className="opacity-70">· {fmtTime(item.at)}</span>
      </div>
    );
  }
  const { message } = item;
  const theirs = message.direction === "inbound";
  const voicemail = message.channel === "call" && message.text?.startsWith("Voicemail:");
  if (message.channel === "call" && !voicemail) {
    const notes = message.call;
    const missed = message.direction === "inbound" && (notes ? !notes.answered : /missed/i.test(message.text ?? ""));
    // An answered call has a recording to play, even before Quo has written anything about it.
    const rawSummary = notes?.summary as unknown;
    const summaryPoints = Array.isArray(rawSummary)
      ? rawSummary.filter((point): point is string => typeof point === "string" && Boolean(point.trim()))
      : typeof rawSummary === "string" && rawSummary.trim()
        ? [rawSummary.trim()]
        : [];
    const transcriptText = typeof notes?.transcript === "string" ? notes.transcript : "";
    if (!(notes?.answered && message.callId) && !summaryPoints.length && !transcriptText) {
      if (missed) {
        return (
          <div className="inline-flex max-w-[90%] items-center gap-2 self-center rounded-xl border border-[var(--tag-red-border)] bg-[var(--tag-red-bg)] px-3 py-1.5 text-xs font-semibold text-[var(--tag-red-text)]">
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round" className="h-3.5 w-3.5 shrink-0">
              <path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72c.127.96.361 1.903.7 2.81a2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45c.907.339 1.85.573 2.81.7A2 2 0 0 1 22 16.92z" />
              <path d="m22 2-6 6" />
              <path d="m16 2 6 6" />
            </svg>
            <span>{message.text || "Missed call"}</span>
            <span className="font-normal opacity-80">· {fmtTime(message.at)}</span>
          </div>
        );
      }
      return (
        <div className={pill}>
          {message.text || "Call"} · {fmtTime(message.at)}
          {notes?.answered && notes.notes && notes.notes !== "completed" ? " · no transcript from Quo" : ""}
        </div>
      );
    }
    return (
      <div className="w-full max-w-[90%] self-center rounded-xl border border-[var(--color-border)] px-3 py-2 text-[13px] leading-5">
        <div className="text-xs font-semibold text-[var(--color-muted)]">
          {message.text || "Call"} · {fmtTime(message.at)}
          {notes?.notes && notes.notes !== "completed" ? <span className="font-normal"> · no transcript from Quo</span> : null}
        </div>
        {message.callId ? <CallAudio callId={message.callId} /> : null}
        {summaryPoints.length ? (
          <ul className="mt-1 list-disc pl-4 text-[var(--color-heading)]">
            {summaryPoints.map((point, index) => (
              <li key={index}>{point}</li>
            ))}
          </ul>
        ) : null}
        {transcriptText ? (
          <details className="mt-1" open={!summaryPoints.length}>
            <summary className="cursor-pointer text-xs font-medium text-[var(--color-muted)] hover:text-[var(--color-heading)]">Transcript</summary>
            <p className="mt-1 max-h-60 overflow-y-auto whitespace-pre-line text-[var(--color-text)]">{transcriptText}</p>
          </details>
        ) : null}
      </div>
    );
  }
  if (message.channel === "email") {
    const files = message.attachments ?? [];
    return (
      <EmailCard
        outbound={!theirs}
        subject={message.subject}
        body={message.text}
        meta={fmtTime(message.at)}
      >
        {message.failed ? <NotSent error={message.error} channel="email" /> : null}
        {files.length ? (
          <div className="mt-2 flex flex-wrap gap-1.5">
            {files.map((file, index) => (
              <a key={index} href={file.url} target="_blank" rel="noreferrer" className="text-xs text-[var(--color-brand)] underline">
                {file.name ?? `Attachment ${index + 1}`}
              </a>
            ))}
          </div>
        ) : null}
      </EmailCard>
    );
  }
  const label = voicemail ? "Voicemail" : null;
  const body = voicemail ? message.text!.replace(/^Voicemail:\s*/, "") : message.text;
  const files = message.attachments ?? [];
  return (
    <div className={cn("flex max-w-[80%] flex-col", theirs ? "items-start self-start" : "items-end self-end")}>
      <div
        className={cn(
          "whitespace-pre-line break-words px-3 py-2 text-[13.5px] leading-5",
          theirs
            ? "rounded-[16px_16px_16px_4px] bg-[var(--color-surface-2)] text-[var(--color-heading)]"
            : "rounded-[16px_16px_4px_16px] bg-[var(--color-brand)] text-[var(--color-brand-ink)]",
        )}
      >
        {label ? <span className={cn("mb-0.5 block text-[11.5px] font-semibold", theirs ? "text-[var(--color-muted)]" : "opacity-80")}>{label}</span> : null}
        {voicemail && message.callId ? <CallAudio callId={message.callId} /> : null}
        {body || (files.length ? null : "—")}
        {files.length ? (
          <div className={cn("grid grid-cols-3 gap-1", body && "mt-1.5")}>
            {files.map((file, index) =>
              isImage(file) ? (
                <a key={index} href={file.url} target="_blank" rel="noreferrer" className="block outline-none focus-visible:shadow-[var(--focus-ring)]">
                  <img src={file.url} alt={file.name ?? `Photo ${index + 1}`} loading="lazy" className="aspect-square w-20 rounded-[8px] object-cover" />
                </a>
              ) : (
                <a key={index} href={file.url} target="_blank" rel="noreferrer" className="col-span-3 truncate text-xs underline">
                  {file.name ?? "Attachment"}
                </a>
              ),
            )}
          </div>
        ) : null}
      </div>
      <span
        className="mt-0.5 px-1 text-[11px] text-[var(--color-faint)]"
        title={[!theirs ? message.by : null, !theirs && message.ai ? "drafted by AI" : null].filter(Boolean).join(" · ") || undefined}
      >
        {fmtTime(message.at)}
      </span>
      {message.failed ? <NotSent error={message.error} channel="sms" /> : null}
    </div>
  );
}

/** Ours that never reached them, and why, in plain words. */
function NotSent({ error, channel }: { error?: string | null; channel: "sms" | "email" }) {
  const reason = /A2P/i.test(error ?? "")
    ? "Quo can't text this number (US and toll-free numbers need A2P registration in Quo). Email them instead."
    : (error ?? (channel === "sms" ? "Quo didn't send it." : "It didn't send."));
  return (
    <p role="alert" className="mt-1 max-w-[320px] px-1 text-right text-[11.5px] font-medium text-[var(--tag-red-text)]">
      Not sent · {reason}
    </p>
  );
}

/** One time's day, drawn like the appointment dialog, and other times to use instead. */
/**
 * A drawn day without the held times baked into it when it was saved ("Offered
 * to Kimberley · held"): those are drawn from the card's current holds instead.
 * Drive indexes are kept pointing at the same visits; a drive to or from a
 * dropped hold is dropped with it.
 */
function withoutSavedHolds(day: DrawnDay): DrawnDay {
  const keep = day.visits.map((visit) => !visit.title?.startsWith("Offered to "));
  if (keep.every(Boolean)) return day;
  const moved = new Map<number, number>();
  const visits = day.visits.flatMap((visit, index) => {
    if (!keep[index]) return [];
    moved.set(index, moved.size);
    return [{ ...visit, next: keep[index + 1] === false ? null : visit.next }];
  });
  const remap = <T extends { visit: number } | null>(drive: T): T | null =>
    drive && moved.has(drive.visit) ? { ...drive, visit: moved.get(drive.visit)! } : null;
  return { ...day, visits, blocks: day.blocks.map((block) => ({ ...block, before: remap(block.before), after: remap(block.after) })) };
}

type ActiveHold = {
  personId: string;
  person: string;
  startsAt: string;
  forName: string;
  own: boolean;
  until?: string;
};

/** Compact amber strip at the top of the calendar showing active holds (who it's held for + Remove hold). */
function ActiveHoldsStrip({
  holds,
  timezone,
  busy,
  onJump,
  onRemove,
}: {
  holds: ActiveHold[];
  timezone: string;
  busy: boolean;
  onJump?: (day: string) => void;
  onRemove: (hold: ActiveHold) => void;
}) {
  if (!holds.length) return null;
  return (
    <div className="flex flex-col gap-1.5">
      {holds.map((hold) => {
        const day = onDay(hold.startsAt, timezone);
        const label = workflowTimeLabel(hold.startsAt, timezone);
        return (
          <div
            key={`${hold.own ? "own" : "other"}|${hold.personId}|${hold.startsAt}|${hold.forName}`}
            className="flex items-start justify-between gap-2 rounded-[9px] border border-[var(--tag-yellow-text)]/30 bg-[var(--tag-yellow-bg)] px-2.5 py-2 text-xs text-[var(--tag-yellow-text)]"
          >
            <button
              type="button"
              onClick={() => onJump?.(day)}
              className={cn("min-w-0 flex-1 text-left outline-none", onJump && "cursor-pointer hover:underline")}
            >
              <span className="block font-semibold">
                Held for {hold.forName}
                {hold.until ? ` · until ${fmtTime(hold.until)}` : ""}
              </span>
              <span className="block opacity-90">
                {label}
                {hold.person ? ` · ${hold.person}` : ""}
              </span>
            </button>
            <button
              type="button"
              disabled={busy}
              onClick={() => onRemove(hold)}
              className="shrink-0 rounded-md border border-current/25 bg-[var(--color-surface)]/80 px-2 py-1 text-[11px] font-semibold text-[var(--color-heading)] outline-none hover:bg-[var(--color-surface)] focus-visible:shadow-[var(--focus-ring)] disabled:opacity-50"
            >
              Remove hold
            </button>
          </div>
        );
      })}
    </div>
  );
}

function fmtClockRange(startsAt: string, endsAt: string, timezone: string) {
  const fmt = (iso: string) =>
    new Intl.DateTimeFormat("en-US", { timeZone: timezone, hour: "numeric", minute: "2-digit" }).format(new Date(iso));
  const [sc, sp] = fmt(startsAt).split(/\s+/);
  const [ec, ep] = fmt(endsAt).split(/\s+/);
  return sp === ep ? `${sc} – ${ec} ${ep}` : `${sc} ${sp} – ${ec} ${ep}`;
}

function fmtShortDuration(minutes: number) {
  if (minutes < 60) return `${minutes}m`;
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  return m === 0 ? `${h}h` : `${h}h ${m}m`;
}

function fmtDayPill(startsAt: string, timezone: string) {
  return new Intl.DateTimeFormat("en-US", {
    timeZone: timezone,
    weekday: "short",
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(startsAt));
}

function TimePanel({
  cardId,
  address,
  time,
  suggestion,
  draftTimes = [],
  minutes,
  timezone,
  people = [],
  ownHolds = [],
  bookingBlocked,
  bookingBusy,
  onUse,
  onSelectDraftSlot,
  onBook,
  onBack,
  onReleased,
  onToast,
  held = [],
}: {
  /** Times offered to other customers, still held for them. */
  held?: { personId: string; startsAt: string; for: string }[];
  /** Active holds belonging to this card itself. */
  ownHolds?: ActiveHold[];
  people?: WorkflowPerson[];
  /** All times currently offered in Asmaa's draft text (for multi-day pills & same-day prominent blocks). */
  draftTimes?: WorkflowTime[];
  bookingBlocked?: string | null;
  bookingBusy?: boolean;
  /** A held time was released to use here: the card's held times changed. */
  onReleased: () => void;
  onToast?: (toast: { message: string; onUndo?: () => Promise<Result> }) => void;
  cardId: string;
  /** The address typed on the card, when the customer has none saved yet. */
  address: string | null;
  time: WorkflowTime;
  suggestion: WorkflowSuggestion;
  minutes: number;
  timezone: string;
  onUse: (time: WorkflowTime) => void;
  onSelectDraftSlot?: (slotId: string) => void;
  onBook?: (time: WorkflowTime) => void;
  onBack?: () => void;
}) {
  const date = new Date(time.startsAt).toLocaleDateString("en-CA", { timeZone: timezone });
  const [manualPick, setManualPick] = useState<(WorkflowTime & { endsAt: string; minutes: number; outsideHours: boolean }) | null>(null);
  // Held times for a person's day that the drawing doesn't already show (a
  // suggestion saved before they were held), drawn as "Offered to Kimberley · held".
  // Released here, before the card's held times reload.
  const [released, setReleased] = useState<string[]>([]);
  // Held times always come from the card as it is now, never from the saved
  // drawing: a hold that ended (or was released) since the suggestion was made
  // must not stay drawn.
  const heldFor = (day: DrawnDay) =>
    held
      .filter((hold) => hold.personId === day.userId && !released.includes(`${hold.personId}|${Date.parse(hold.startsAt)}`))
      .reduce<{ start: string; end: string; label: string }[]>((drawn, hold) => {
        const name = hold.for.split(" ")[0];
        const same = drawn.find((item) => item.start === hold.startsAt);
        if (same) same.label = same.label.replace(" · held", `, ${name} · held`);
        else
          drawn.push({
            start: hold.startsAt,
            end: new Date(new Date(hold.startsAt).getTime() + minutes * 60_000).toISOString(),
            label: `Offered to ${name} · held`,
          });
        return drawn;
      }, []);
  // Any day the customer asks for, up to four months out, loaded when picked.
  const today = new Date().toLocaleDateString("en-CA", { timeZone: timezone });
  const last = new Date(Date.now() + 120 * 86_400_000).toLocaleDateString("en-CA", { timeZone: timezone });
  // "Show more dates": two more weeks of open times each time, after the last day listed.
  const [more, setMore] = useState<{ options: WorkflowTime[]; days: DrawnDay[] }>({ options: [], days: [] });
  const [loadingMore, setLoadingMore] = useState(false);
  const [moreError, setMoreError] = useState("");
  const listed = [...suggestion.options, ...more.options.filter((option) => !suggestion.options.some((known) => known.personId === option.personId && onDay(known.startsAt, timezone) === onDay(option.startsAt, timezone)))];
  const lastListed = listed.reduce((latest, option) => (onDay(option.startsAt, timezone) > latest ? onDay(option.startsAt, timezone) : latest), today);
  const [searchedTo, setSearchedTo] = useState(lastListed);
  function loadMore(after: string) {
    if (loadingMore) return;
    const from = nextDay(after);
    setLoadingMore(true);
    setMoreError("");
    getWorkflowMoreTimes(cardId, from, address).then((result) => {
      setLoadingMore(false);
      if (!result.ok) return setMoreError(result.error ?? "More dates couldn't load.");
      setSearchedTo(nextDay(from, 13));
      setMore((current) => ({ options: [...current.options, ...(result.options ?? [])], days: [...current.days, ...(result.days ?? [])] }));
    });
  }
  // The list always reaches two weeks out, even for times found before that was the rule.
  useEffect(() => {
    const twoWeeks = nextDay(today, 13);
    if (suggestion.options.length && lastListed < twoWeeks) loadMore(lastListed);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  const [other, setOther] = useState<{ date: string; days: DrawnDay[]; error?: string } | null>(null);
  const [loadingDay, setLoadingDay] = useState(false);
  function pickDay(day: string) {
    setManualPick(null);
    if (!day || day === date) return setOther(null);
    setLoadingDay(true);
    getWorkflowDay(cardId, day, address).then((result) => {
      setLoadingDay(false);
      setOther({ date: day, days: result.days ?? [], error: result.ok ? undefined : (result.error ?? "That day couldn't load.") });
    });
  }
  /** Looking at a day other than the picked time's. */
  const browsing = other !== null && other.date !== date;
  // Choosing a time elsewhere (the list below, the text) ends the browsing.
  useEffect(() => {
    setOther((current) => (current && current.date !== date ? null : current));
    setManualPick(null);
  }, [time.startsAt, date]);
  // A day loaded here is newer than the suggestion's.
  const found = [...(other?.days ?? []), ...(suggestion.days ?? []), ...more.days].find((day) => day.userId === time.personId && day.date === date);
  // A time with no drawing yet: load its day.
  useEffect(() => {
    if (found || other?.date === date) return;
    let cancelled = false;
    setLoadingDay(true);
    getWorkflowDay(cardId, date, address).then((result) => {
      if (cancelled) return;
      setLoadingDay(false);
      setOther({ date, days: result.days ?? [], error: result.ok ? undefined : (result.error ?? "That day couldn't load.") });
    });
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [date, time.personId]);

  // Take a time held for other customers: release it, redraw its day, use it.
  const [taking, setTaking] = useState(false);
  const [takeError, setTakeError] = useState("");
  async function takeHeld(personId: string, person: string, hold: { start: string; label: string }) {
    const who = hold.label.replace(/^Offered to /, "").replace(/ · held$/, "");
    const when = workflowTimeLabel(hold.start, timezone);
    setTaking(true);
    setTakeError("");
    const result = await releaseWorkflowHold(cardId, personId, hold.start).catch(() => ({ ok: false, error: undefined }));
    if (!result.ok) {
      setTaking(false);
      setTakeError(result.error ?? "Couldn't release that time. Try again.");
      return;
    }
    const key = `${personId}|${Date.parse(hold.start)}`;
    setReleased((current) => [...current, key]);
    const holdDay = new Date(hold.start).toLocaleDateString("en-CA", { timeZone: timezone });
    const fresh = await getWorkflowDay(cardId, holdDay, address).catch(() => null);
    setTaking(false);
    if (fresh?.ok) setOther({ date: holdDay, days: fresh.days ?? [] });
    onUse({ ...time, personId, person, startsAt: hold.start, label: when, near: null, drive: undefined });
    onReleased();
    onToast?.({
      message: `Removed hold for ${who}`,
      onUndo: async () => {
        const restored = await restoreWorkflowHold(cardId, personId, hold.start, false);
        if (restored.ok) {
          setReleased((current) => current.filter((item) => item !== key));
          const again = await getWorkflowDay(cardId, holdDay, address).catch(() => null);
          if (again?.ok) setOther({ date: holdDay, days: again.days ?? [] });
          onReleased();
        }
        return restored;
      },
    });
  }
  async function removeHold(hold: ActiveHold) {
    setTaking(true);
    setTakeError("");
    const result = await releaseWorkflowHold(cardId, hold.personId, hold.startsAt, hold.own).catch(() => ({ ok: false, error: undefined }));
    if (!result.ok) {
      setTaking(false);
      setTakeError(result.error ?? "Couldn't remove that hold. Try again.");
      return;
    }
    const key = `${hold.personId}|${Date.parse(hold.startsAt)}`;
    setReleased((current) => [...current, key]);
    const holdDay = onDay(hold.startsAt, timezone);
    const fresh = await getWorkflowDay(cardId, holdDay, address).catch(() => null);
    setTaking(false);
    if (fresh?.ok) setOther({ date: holdDay, days: fresh.days ?? [] });
    onReleased();
    onToast?.({
      message: `Removed hold for ${hold.forName}`,
      onUndo: async () => {
        const restored = await restoreWorkflowHold(cardId, hold.personId, hold.startsAt, hold.own);
        if (restored.ok) {
          setReleased((current) => current.filter((item) => item !== key));
          const again = await getWorkflowDay(cardId, holdDay, address).catch(() => null);
          if (again?.ok) setOther({ date: holdDay, days: again.days ?? [] });
          onReleased();
        }
        return restored;
      },
    });
  }
  const shownDate = other?.date ?? date;
  const personName = (personId: string) => people.find((person) => person.id === personId)?.name ?? "";
  const activeHolds: ActiveHold[] = [
    ...ownHolds.filter((hold) => !released.includes(`${hold.personId}|${Date.parse(hold.startsAt)}`)),
    ...held
      .filter(
        (hold) =>
          !released.includes(`${hold.personId}|${Date.parse(hold.startsAt)}`) &&
          onDay(hold.startsAt, timezone) === shownDate,
      )
      .map((hold) => ({
        personId: hold.personId,
        person: personName(hold.personId),
        startsAt: hold.startsAt,
        forName: hold.for,
        own: false,
      })),
  ];
  // The offered start may sit between the drawn blocks; draw it too.
  // The time shown is always one of the day's open blocks, and no open block overlaps it.
  const pickedEnd = Date.parse(time.startsAt) + minutes * 60_000;
  const day =
    found && !found.blocks.some((block) => block.start === time.startsAt)
      ? {
          ...found,
          blocks: [
            ...found.blocks.filter((block) => Date.parse(block.end) <= Date.parse(time.startsAt) || Date.parse(block.start) >= pickedEnd),
            { start: time.startsAt, end: new Date(pickedEnd).toISOString(), before: null, after: null },
          ].sort((a, b) => a.start.localeCompare(b.start)),
        }
      : found;
  const isSelected = (option: WorkflowTime) => option.startsAt === time.startsAt && option.personId === time.personId;
  const activeDraftTimes = draftTimes.length ? draftTimes : [time];
  const distinctDraftDays = [...new Set(activeDraftTimes.map((item) => onDay(item.startsAt, timezone)))];
  const draftSlotsFor = (drawn: DrawnDay) =>
    activeDraftTimes
      .filter((item) => item.personId === drawn.userId && onDay(item.startsAt, timezone) === drawn.date)
      .map((item) => ({
        start: item.startsAt,
        end: new Date(Date.parse(item.startsAt) + (item.minutes ?? minutes) * 60_000).toISOString(),
      }));
  // Every open day in date order, so a day that isn't the best fit is still there to see.
  const best = suggestion.options[0];
  const byDate = [...listed].sort((a, b) => Date.parse(a.startsAt) - Date.parse(b.startsAt));
  const shownDraftCount = !browsing && day ? draftSlotsFor(day).length : 0;
  return (
    <div className="flex flex-col gap-4">
      <ActiveHoldsStrip holds={activeHolds} timezone={timezone} busy={taking} onJump={pickDay} onRemove={removeHold} />
      <div>
        <div className="flex items-baseline gap-2">
          <h3 className="text-[15px] font-semibold text-[var(--color-heading)]">{time.label}</h3>
          <span className="text-[13px] text-[var(--color-muted)]">with {time.person}</span>
          {onBack ? (
            <span className="ml-auto">
              <Quiet onClick={onBack}>Done</Quiet>
            </span>
          ) : null}
        </div>
        <label className="mt-2 flex items-center justify-between gap-3 text-xs font-semibold text-[var(--color-muted)]">
          Day
          <Input
            type="date"
            min={today}
            max={last}
            value={other?.date ?? date}
            onChange={(event) => pickDay(event.target.value)}
            className="w-40"
          />
        </label>
        {distinctDraftDays.length > 1 ? (
          <div className="mt-2 flex flex-wrap items-center gap-1.5">
            {activeDraftTimes.map((item) => {
              const itemDay = onDay(item.startsAt, timezone);
              const active = shownDate === itemDay && item.startsAt === time.startsAt;
              return (
                <button
                  key={`${item.id}-${item.startsAt}`}
                  type="button"
                  onClick={() => {
                    setManualPick(null);
                    if (onSelectDraftSlot && item.id) onSelectDraftSlot(item.id);
                    else pickDay(itemDay);
                  }}
                  className={cn(
                    "inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-xs font-medium transition-colors",
                    active
                      ? "border-[var(--color-brand)] bg-[var(--color-brand)] text-[var(--color-brand-ink)]"
                      : "border-[var(--color-border)] bg-[var(--color-surface)] text-[var(--color-heading)] hover:border-[var(--color-brand)]",
                  )}
                >
                  <span className={cn("h-1.5 w-1.5 rounded-full", active ? "bg-current" : "bg-[var(--color-brand)]")} />
                  {fmtDayPill(item.startsAt, timezone)}
                </button>
              );
            })}
          </div>
        ) : null}
        {taking ? (
          <p className="mt-3 flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
            <Spinner className="h-3.5 w-3.5" /> Releasing that time…
          </p>
        ) : null}
        {takeError ? <p className="mt-3 text-[13px] text-[var(--color-bad)]">{takeError}</p> : null}
        {loadingDay ? (
          <p className="mt-3 flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
            <Spinner className="h-3.5 w-3.5" /> Loading that day…
          </p>
        ) : browsing && other.error ? (
          <p className="mt-3 text-[13px] text-[var(--color-bad)]">{other.error}</p>
        ) : browsing && !other.days.length ? (
          <p className="mt-3 text-[13px] text-[var(--color-muted)]">Nobody has a connected calendar for {fmtDate(other.date)}.</p>
        ) : browsing ? (
          other.days.map((choice) => (
            <div key={choice.userId} className="mt-2">
              {other.days.length > 1 ? <p className="text-[13px] font-medium text-[var(--color-heading)]">{choice.name}</p> : null}
              <div className="-mx-3">
                <DayDrawing
                  flexible
                  defaultMinutes={minutes}
                  day={withoutSavedHolds(choice)}
                  held={heldFor(choice)}
                  draftSlots={draftSlotsFor(choice)}
                  selected={manualPick && manualPick.personId === choice.userId ? { start: manualPick.startsAt, end: manualPick.endsAt } : null}
                  onSelectRange={(range) =>
                    setManualPick({
                      ...time,
                      id: `flex:${choice.userId}:${range.start}`,
                      personId: choice.userId,
                      person: choice.name ?? time.person,
                      startsAt: range.start,
                      endsAt: range.end,
                      minutes: range.minutes,
                      outsideHours: range.outsideHours,
                      label: workflowTimeLabel(range.start, timezone),
                      near: null,
                      drive: undefined,
                    })
                  }
                  onClearSelected={() => setManualPick(null)}
                  onTakeHeld={taking ? undefined : (hold) => takeHeld(choice.userId, choice.name ?? time.person, hold)}
                  timezone={timezone}
                  isPicked={() => false}
                  onPick={() => undefined}
                />
              </div>
            </div>
          ))
        ) : day ? (
          <div className="-mx-3 mt-2">
            <DayDrawing
              flexible
              defaultMinutes={minutes}
              day={withoutSavedHolds(day)}
              held={heldFor(day)}
              draftSlots={draftSlotsFor(day)}
              selected={manualPick && manualPick.personId === day.userId ? { start: manualPick.startsAt, end: manualPick.endsAt } : null}
              onSelectRange={(range) =>
                setManualPick({
                  ...time,
                  id: `flex:${day.userId}:${range.start}`,
                  personId: day.userId,
                  person: day.name ?? time.person,
                  startsAt: range.start,
                  endsAt: range.end,
                  minutes: range.minutes,
                  outsideHours: range.outsideHours,
                  label: workflowTimeLabel(range.start, timezone),
                  near: null,
                  drive: undefined,
                })
              }
              onClearSelected={() => setManualPick(null)}
              onTakeHeld={taking ? undefined : (hold) => takeHeld(day.userId, day.name ?? time.person, hold)}
              timezone={timezone}
              isPicked={(block) => block.start === time.startsAt}
              onPick={() => undefined}
            />
          </div>
        ) : other?.error ? (
          <p className="mt-3 text-[13px] text-[var(--color-bad)]">{other.error}</p>
        ) : (
          <p className={cn("mt-2 text-[13px]", driveTone(driveOf(time)))}>{shownNear(time.near) ?? "Nothing else on their day."}</p>
        )}
        {manualPick ? (
          <div className="mt-3 rounded-xl border border-[var(--color-border-strong)] bg-[var(--color-surface)] p-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <p className="text-[13px] font-semibold tabular-nums text-[var(--color-heading)]">
                {fmtClockRange(manualPick.startsAt, manualPick.endsAt, timezone)}{" "}
                <span className="font-normal text-[var(--color-muted)]">({fmtShortDuration(manualPick.minutes)})</span>
                {manualPick.person ? <span className="font-normal text-[var(--color-muted)]"> · {manualPick.person}</span> : null}
              </p>
              {manualPick.outsideHours ? <Tag tone="yellow">Outside hours</Tag> : null}
            </div>
            {bookingBlocked ? <p className="mt-1 text-[12.5px] text-[var(--tag-red-text)]">{bookingBlocked}</p> : null}
            <div className="mt-2.5 flex flex-wrap items-center justify-end gap-2">
              <Button
                type="button"
                variant="secondary"
                className="h-8 px-3 text-xs"
                disabled={bookingBusy}
                onClick={() => {
                  onUse(manualPick);
                  setManualPick(null);
                }}
              >
                Use in text
              </Button>
              {onBook ? (
                <HoldButton
                  label="Book estimate"
                  hint="Hold to book"
                  pendingLabel="Booking…"
                  pending={bookingBusy}
                  disabled={Boolean(bookingBlocked)}
                  className="h-8 px-3 text-xs"
                  onConfirm={() => onBook(manualPick)}
                />
              ) : null}
            </div>
          </div>
        ) : onBook && shownDraftCount === 1 ? (
          <div className="mt-2 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] px-3 py-2">
            <span className="text-xs text-[var(--color-muted)]">
              {bookingBlocked ? <span className="text-[var(--tag-red-text)]">{bookingBlocked}</span> : "Click or drag blue block to adjust"}
            </span>
            <HoldButton
              label={`Book ${new Intl.DateTimeFormat("en-US", { timeZone: timezone, hour: "numeric", minute: "2-digit" }).format(new Date(time.startsAt))}`}
              hint="Hold to book"
              pendingLabel="Booking…"
              pending={bookingBusy}
              disabled={Boolean(bookingBlocked)}
              className="h-7 px-2.5 text-xs"
              onConfirm={() => onBook(time)}
            />
          </div>
        ) : null}
      </div>
      {suggestion.options.length ? (
        <div>
          <h4 className="mb-2 text-xs font-semibold text-[var(--color-muted)]">Open times</h4>
          <ul className="flex flex-col gap-1.5">
            {byDate.map((option) => {
              const selected = isSelected(option);
              const drive = driveOf(option);
              const near = shownNear(option.near) ?? (drive === null ? "Nothing else booked near it" : null);
              return (
                <li key={option.id}>
                  <button
                    type="button"
                    aria-pressed={selected}
                    onClick={() => onUse(option)}
                    className={cn(
                      "flex w-full items-center gap-3 rounded-[9px] border px-2.5 py-2 text-left outline-none focus-visible:shadow-[var(--focus-ring)]",
                      selected
                        ? "border-[var(--color-brand)] bg-[var(--color-brand-soft)]"
                        : "border-[var(--color-border)] bg-[var(--color-surface)] hover:border-[var(--color-border-strong)]",
                    )}
                  >
                    <span className="min-w-0 flex-1">
                      <span className="flex items-center gap-1.5 text-[13px] font-semibold text-[var(--color-heading)]">
                        <span className="min-w-0 truncate">
                          {option.label} <span className="font-normal text-[var(--color-muted)]">· {option.person}</span>
                        </span>
                        {option === best ? <Tag tone="green">Best fit</Tag> : null}
                      </span>
                      {near ? <span className={cn("block text-xs", driveTone(drive))}>{near}</span> : null}
                    </span>
                    <span className={cn("text-xs font-medium", selected ? "text-[var(--color-brand-strong)]" : "text-[var(--color-muted)]")}>
                      {selected ? "Selected" : "Use"}
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
          {moreError ? <p className="mt-2 text-[13px] text-[var(--color-bad)]">{moreError}</p> : null}
          {nextDay(searchedTo) <= last ? (
            <button
              type="button"
              disabled={loadingMore}
              onClick={() => loadMore(searchedTo > lastListed ? searchedTo : lastListed)}
              className="mt-2 flex w-full items-center justify-center gap-2 rounded-[9px] border border-dashed border-[var(--color-border-strong)] px-2.5 py-2 text-[13px] font-medium text-[var(--color-brand-strong)] outline-none hover:border-[var(--color-brand)] focus-visible:shadow-[var(--focus-ring)] disabled:opacity-60"
            >
              {loadingMore ? <Spinner className="h-3.5 w-3.5" /> : null}
              {loadingMore ? "Loading more dates…" : "Show more dates"}
            </button>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}

/** A day ("2026-11-22") in `timezone`. */
const onDay = (iso: string, timezone: string) => new Date(iso).toLocaleDateString("en-CA", { timeZone: timezone });
/** The day `count` days after `day` (both "YYYY-MM-DD"). */
function nextDay(day: string, count = 1) {
  const [year, month, date] = day.split("-").map(Number);
  return new Date(Date.UTC(year, month - 1, date + count)).toISOString().slice(0, 10);
}

/** Long text cut to three lines, with Show more. */
function Clamped({ text }: { text: string }) {
  const [open, setOpen] = useState(false);
  const long = text.length > 140;
  return (
    <>
      <span className={cn("block", long && !open && "line-clamp-3")}>{text}</span>
      {long ? (
        <button type="button" onClick={() => setOpen(!open)} className="mt-0.5 text-xs font-medium text-[var(--color-brand-strong)] hover:underline">
          {open ? "Show less" : "Show more"}
        </button>
      ) : null}
    </>
  );
}

function Detail({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="flex gap-2.5 py-1 text-[13px]">
      <span className="w-16 shrink-0 text-[var(--color-muted)]">{label}</span>
      <span className="min-w-0 break-words text-[var(--color-heading)]">{children}</span>
    </div>
  );
}

type ChatLine = { from: "you" | "ai"; text: string; updated?: boolean };

/** Quick starter prompts when no chat history exists yet. */
const starters = (booking: boolean) =>
  booking ? ["Summarize this", "Offer next week", "Make it shorter", "Why this suggestion?"] : ["Summarize this", "Why this suggestion?"];

function SparklePen({ className = "h-4 w-4" }: { className?: string }) {
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      className={cn("shrink-0", className)}
    >
      <path d="M12 3l1.2 2.8L16 7l-2.8 1.2L12 11l-1.2-2.8L8 7l2.8-1.2L12 3z" />
      <path d="M16.5 11.5l-7 7-3.5 1 1-3.5 7-7 2.5 2.5z" />
    </svg>
  );
}

/**
 * Compact private thread for Ask Asmaa replies (never sent to the customer),
 * rendered inline above the composer when there is an active Q&A or Asmaa is thinking.
 */
function AskAsmaaHistory({
  lines,
  asking,
  onClear,
}: {
  lines: ChatLine[];
  asking: boolean;
  onClear: () => void;
}) {
  const end = useRef<HTMLDivElement>(null);

  useEffect(() => {
    end.current?.scrollIntoView({ block: "end" });
  }, [lines.length, asking]);

  if (!lines.length && !asking) return null;

  return (
    <div className="flex max-h-40 flex-col gap-2 overflow-y-auto rounded-xl border border-[var(--color-brand)]/25 bg-[var(--color-brand-soft)]/40 px-3 py-2 text-[12.5px]">
      <div className="flex items-center justify-between gap-2 text-[11px]">
        <span className="inline-flex items-center gap-1.5 font-semibold text-[var(--color-brand-strong)]">
          <Spark className="h-3 w-3" />
          Private · never sent to customer
        </span>
        {lines.length ? (
          <button
            type="button"
            disabled={asking}
            onClick={onClear}
            className="text-[var(--color-muted)] outline-none hover:text-[var(--color-heading)] disabled:opacity-50"
          >
            Clear
          </button>
        ) : null}
      </div>
      {lines.map((line, index) =>
        line.from === "you" ? (
          <div
            key={index}
            className="max-w-[85%] self-end whitespace-pre-line rounded-xl rounded-br-sm bg-[var(--color-surface)] px-2.5 py-1.5 font-medium leading-5 text-[var(--color-heading)]"
          >
            {line.text}
          </div>
        ) : (
          <div key={index} className="flex max-w-[95%] items-start gap-2 self-start">
            <div className="min-w-0 flex-1 space-y-1">
              <p className="whitespace-pre-line leading-5 text-[var(--color-heading)]">{line.text}</p>
              {line.updated ? (
                <span className="inline-flex items-center gap-1 rounded bg-[var(--tag-green-bg)] px-1.5 py-0.5 text-[10.5px] font-medium text-[var(--tag-green-text)]">
                  ✓ Draft updated
                </span>
              ) : null}
            </div>
          </div>
        ),
      )}
      {asking ? (
        <p className="flex items-center gap-2 text-xs text-[var(--color-muted)]">
          <Spinner className="h-3.5 w-3.5" /> Thinking…
        </p>
      ) : null}
      <div ref={end} />
    </div>
  );
}

/**
 * Inline AI edit strip (attached to the bottom of the draft bubble in Design 3).
 * Explicit "Rewrite" button + quick-idea chips so users never worry about pressing Enter.
 */
function AskAsmaaPill({
  asking,
  disabled,
  onSend,
  attached = false,
}: {
  asking: boolean;
  disabled: boolean;
  onSend: (text: string) => void;
  attached?: boolean;
}) {
  const [draft, setDraft] = useState("");
  const ideas = ["Shorten", "Softer", "More casual", "Add urgency"];

  const submit = (text: string) => {
    const trimmed = text.trim();
    if (!trimmed || asking || disabled) return;
    onSend(trimmed);
    setDraft("");
  };

  return (
    <div
      className={cn(
        "space-y-2 p-2.5",
        attached
          ? "border-t border-[var(--color-border)] bg-[var(--color-surface)]"
          : "rounded-2xl border border-[var(--color-brand)]/40 bg-[var(--color-surface)]",
      )}
    >
      <form
        className="flex items-center gap-2"
        onSubmit={(event) => {
          event.preventDefault();
          submit(draft);
        }}
      >
        <SparklePen className="ml-1 h-4 w-4 text-[var(--color-brand)]" />
        <input
          aria-label="Edit draft with AI"
          value={draft}
          onChange={(event) => setDraft(event.target.value)}
          maxLength={1000}
          disabled={disabled}
          autoFocus
          placeholder="How should Asmaa change this?"
          className="min-w-0 flex-1 bg-transparent text-[13px] text-[var(--color-heading)] outline-none placeholder:text-[var(--color-faint)] disabled:opacity-50"
        />
        <button
          type="submit"
          disabled={!draft.trim() || asking || disabled}
          className="shrink-0 rounded-full bg-[var(--color-primary)] px-3.5 py-1.5 text-[12px] font-semibold text-[var(--color-primary-ink)] outline-none hover:opacity-90 focus-visible:shadow-[var(--focus-ring)] disabled:opacity-40"
        >
          {asking ? "Rewriting…" : "Rewrite"}
        </button>
      </form>
      <div className="flex flex-wrap gap-1.5 pl-1">
        {ideas.map((idea) => (
          <button
            key={idea}
            type="button"
            disabled={asking || disabled}
            onClick={() => submit(idea)}
            className="rounded-full border border-[var(--color-border-strong)] bg-[var(--color-surface-2)] px-2.5 py-0.5 text-[11px] font-medium text-[var(--color-muted)] outline-none hover:border-[var(--color-brand)] hover:text-[var(--color-heading)] disabled:opacity-50"
          >
            {idea}
          </button>
        ))}
      </div>
    </div>
  );
}

/** Always-on calendar on the right when Asmaa hasn't focused a time slot: pick a day, inspect visits & holds, offer or book. */
function CalendarPanel({
  cardId,
  address,
  minutes,
  timezone,
  people,
  held = [],
  ownHolds = [],
  hasConnected,
  initialDate,
  bookingBlocked,
  bookingBusy,
  onBook,
  onOffer,
  onReleased,
  onToast,
}: {
  cardId: string;
  address: string | null;
  minutes: number;
  timezone: string;
  people: WorkflowPerson[];
  held?: { personId: string; startsAt: string; for: string }[];
  ownHolds?: ActiveHold[];
  hasConnected: boolean;
  initialDate?: string | null;
  bookingBlocked?: string | null;
  bookingBusy?: boolean;
  onBook?: (time: WorkflowTime) => void;
  onOffer?: (time: WorkflowTime) => void;
  onReleased: () => void;
  onToast?: (toast: { message: string; onUndo?: () => Promise<Result> }) => void;
}) {
  const today = new Date().toLocaleDateString("en-CA", { timeZone: timezone });
  const last = new Date(Date.now() + 120 * 86_400_000).toLocaleDateString("en-CA", { timeZone: timezone });
  const [date, setDate] = useState(initialDate || today);
  const [days, setDays] = useState<DrawnDay[]>([]);
  const [hasAddress, setHasAddress] = useState(Boolean(address?.trim()));
  const [loadingDay, setLoadingDay] = useState(hasConnected);
  const [dayError, setDayError] = useState("");
  const [picked, setPicked] = useState<(WorkflowTime & { endsAt?: string; outsideHours?: boolean }) | null>(null);
  const [more, setMore] = useState<{ options: WorkflowTime[]; days: DrawnDay[] }>({ options: [], days: [] });
  const [loadingMore, setLoadingMore] = useState(hasConnected);
  const [moreError, setMoreError] = useState("");
  const [searchedTo, setSearchedTo] = useState(today);
  const [released, setReleased] = useState<string[]>([]);
  const [removing, setRemoving] = useState(false);
  const [removeError, setRemoveError] = useState("");
  const userPickedDay = useRef(Boolean(initialDate));
  const dayReq = useRef(0);
  const moreReq = useRef(0);

  function loadDay(target: string) {
    if (!target || !hasConnected) return;
    const ticket = ++dayReq.current;
    setLoadingDay(true);
    setDayError("");
    getWorkflowDay(cardId, target, address).then((result) => {
      if (ticket !== dayReq.current) return;
      setLoadingDay(false);
      if (result.hasAddress !== undefined) setHasAddress(result.hasAddress);
      if (!result.ok) {
        setDays([]);
        setDayError(result.error ?? "That day couldn't load.");
        return;
      }
      setDays(result.days ?? []);
    });
  }

  function loadMore(from: string, initial = false, replace = false) {
    if (!hasConnected) return;
    const ticket = ++moreReq.current;
    setLoadingMore(true);
    setMoreError("");
    if (initial && !userPickedDay.current) {
      setLoadingDay(true);
      setDayError("");
    }
    getWorkflowMoreTimes(cardId, from, address).then((result) => {
      if (ticket !== moreReq.current) return;
      setLoadingMore(false);
      if (result.hasAddress !== undefined) setHasAddress(result.hasAddress);
      if (!result.ok) {
        const message = result.error ?? "Open times couldn't load.";
        setMoreError(message);
        if (initial && !userPickedDay.current) {
          setDayError(message);
          setLoadingDay(false);
        }
        return;
      }
      const nextOptions = result.options ?? [];
      const nextDays = result.days ?? [];
      setSearchedTo(nextDay(from, 13));
      setMore((current) =>
        replace
          ? { options: nextOptions, days: nextDays }
          : {
              options: [
                ...current.options,
                ...nextOptions.filter(
                  (option) => !current.options.some((known) => known.personId === option.personId && onDay(known.startsAt, timezone) === onDay(option.startsAt, timezone)),
                ),
              ],
              days: [...current.days, ...nextDays],
            },
      );
      // On initial load without a fixed day, open straight on the best-fit day
      // using the drawn day already returned here instead of fetching today first.
      if (initial && !userPickedDay.current) {
        if (nextOptions.length) {
          const firstDay = onDay(nextOptions[0].startsAt, timezone);
          setDate(firstDay);
          const cached = nextDays.filter((day) => day.date === firstDay);
          if (cached.length) {
            dayReq.current += 1;
            setDays(cached);
            setDayError("");
            setLoadingDay(false);
          } else {
            loadDay(firstDay);
          }
        } else {
          dayReq.current += 1;
          setDays([]);
          setDayError("");
          setLoadingDay(false);
        }
      }
    });
  }

  useEffect(() => {
    if (!hasConnected) return;
    if (initialDate) loadDay(initialDate);
    loadMore(today, true, true);
    return () => {
      dayReq.current += 1;
      moreReq.current += 1;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [cardId, hasConnected]);

  if (!hasConnected) {
    return (
      <div className="flex flex-col gap-2">
        <h3 className="text-xs font-semibold text-[var(--color-muted)]">Calendar</h3>
        <p className="text-[13px] leading-5 text-[var(--color-muted)]">No salesperson has a connected calendar yet.</p>
      </div>
    );
  }

  if (loadingDay && !userPickedDay.current && !days.length && !dayError) {
    return (
      <p className="flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
        <Spinner className="h-3.5 w-3.5" /> Loading calendar…
      </p>
    );
  }

  const pickDay = (next: string) => {
    if (!next) return;
    userPickedDay.current = true;
    setDate(next);
    setPicked(null);
    loadDay(next);
  };

  const selectOption = (option: WorkflowTime) => {
    userPickedDay.current = true;
    const optionDay = onDay(option.startsAt, timezone);
    setPicked(option);
    if (optionDay !== date) {
      setDate(optionDay);
      const cached = more.days.filter((day) => day.date === optionDay);
      if (cached.length) {
        dayReq.current += 1;
        setDays(cached);
        setDayError("");
        setLoadingDay(false);
      } else {
        loadDay(optionDay);
      }
    }
  };

  const personName = (personId: string) => people.find((person) => person.id === personId)?.name ?? "";

  const heldFor = (day: DrawnDay) =>
    [
      ...held.map((hold) => ({ personId: hold.personId, startsAt: hold.startsAt, forName: hold.for, own: false })),
      ...ownHolds.map((hold) => ({ personId: hold.personId, startsAt: hold.startsAt, forName: hold.forName, own: true })),
    ]
      .filter((hold) => hold.personId === day.userId && !released.includes(`${hold.personId}|${Date.parse(hold.startsAt)}`))
      .reduce<{ start: string; end: string; label: string }[]>((drawn, hold) => {
        const first = hold.forName.split(" ")[0];
        const same = drawn.find((item) => item.start === hold.startsAt);
        if (same) {
          if (!same.label.includes(first)) same.label = same.label.replace(" · held", `, ${first} · held`);
        } else {
          drawn.push({
            start: hold.startsAt,
            end: new Date(Date.parse(hold.startsAt) + minutes * 60_000).toISOString(),
            label: `Held for ${first} · held`,
          });
        }
        return drawn;
      }, []);

  async function removeHold(hold: ActiveHold, selectAfter = false) {
    const when = workflowTimeLabel(hold.startsAt, timezone);
    setRemoving(true);
    setRemoveError("");
    const result = await releaseWorkflowHold(cardId, hold.personId, hold.startsAt, hold.own).catch(() => ({ ok: false, error: undefined }));
    if (!result.ok) {
      setRemoving(false);
      setRemoveError(result.error ?? "Couldn't remove that hold. Try again.");
      return;
    }
    const key = `${hold.personId}|${Date.parse(hold.startsAt)}`;
    setReleased((current) => [...current, key]);
    setRemoving(false);
    if (selectAfter) {
      setPicked({
        id: `cal:${hold.personId}:${hold.startsAt}`,
        personId: hold.personId,
        person: hold.person || personName(hold.personId),
        startsAt: hold.startsAt,
        label: when,
        near: null,
        drive: undefined,
      });
    }
    loadDay(date);
    loadMore(today, false, true);
    onReleased();
    onToast?.({
      message: `Removed hold for ${hold.forName}`,
      onUndo: async () => {
        const restored = await restoreWorkflowHold(cardId, hold.personId, hold.startsAt, hold.own);
        if (restored.ok) {
          setReleased((current) => current.filter((item) => item !== key));
          loadDay(date);
          loadMore(today, false, true);
          onReleased();
        }
        return restored;
      },
    });
  }

  const activeHolds: ActiveHold[] = [
    ...ownHolds.filter((hold) => !released.includes(`${hold.personId}|${Date.parse(hold.startsAt)}`)),
    ...held
      .filter(
        (hold) =>
          !released.includes(`${hold.personId}|${Date.parse(hold.startsAt)}`) &&
          onDay(hold.startsAt, timezone) === date,
      )
      .map((hold) => ({
        personId: hold.personId,
        person: personName(hold.personId),
        startsAt: hold.startsAt,
        forName: hold.for,
        own: false,
      })),
  ];

  const best = hasAddress ? (more.options[0] ?? null) : null;
  const byDate = [...more.options].sort((a, b) => Date.parse(a.startsAt) - Date.parse(b.startsAt));

  return (
    <div className="flex flex-col gap-4">
      <ActiveHoldsStrip holds={activeHolds} timezone={timezone} busy={removing} onJump={pickDay} onRemove={(hold) => removeHold(hold, false)} />
      {removing ? (
        <p className="flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
          <Spinner className="h-3.5 w-3.5" /> Removing hold…
        </p>
      ) : null}
      {removeError ? <p className="text-[13px] text-[var(--color-bad)]">{removeError}</p> : null}
      <div>
        <div className="flex items-center justify-between gap-3">
          <h3 className="text-xs font-semibold text-[var(--color-muted)]">Calendar</h3>
          <Input
            type="date"
            aria-label="Day"
            min={today}
            max={last}
            value={date}
            onChange={(event) => pickDay(event.target.value)}
            className="w-40"
          />
        </div>
        {loadingDay ? (
          <p className="mt-3 flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
            <Spinner className="h-3.5 w-3.5" /> Loading {fmtDate(date)}…
          </p>
        ) : dayError ? (
          <p className="mt-3 text-[13px] text-[var(--color-bad)]">{dayError}</p>
        ) : !days.length ? (
          <p className="mt-3 text-[13px] text-[var(--color-muted)]">Nobody has an opening on {fmtDate(date)}.</p>
        ) : (
          days.map((choice) => (
            <div key={choice.userId} className="mt-2">
              {days.length > 1 ? <p className="text-[13px] font-medium text-[var(--color-heading)]">{choice.name}</p> : null}
              <div className="-mx-3">
                <DayDrawing
                  flexible
                  defaultMinutes={minutes}
                  day={withoutSavedHolds(choice)}
                  held={heldFor(choice)}
                  selected={
                    picked && picked.personId === choice.userId
                      ? {
                          start: picked.startsAt,
                          end: picked.endsAt ?? new Date(Date.parse(picked.startsAt) + (picked.minutes ?? minutes) * 60_000).toISOString(),
                        }
                      : null
                  }
                  onSelectRange={(range) =>
                    setPicked({
                      id: `cal:${choice.userId}:${range.start}`,
                      personId: choice.userId,
                      person: choice.name ?? "",
                      startsAt: range.start,
                      endsAt: range.end,
                      minutes: range.minutes,
                      outsideHours: range.outsideHours,
                      label: workflowTimeLabel(range.start, timezone),
                      near: null,
                      drive: undefined,
                    })
                  }
                  onClearSelected={() => setPicked(null)}
                  onTakeHeld={
                    removing
                      ? undefined
                      : (hold) => {
                          const ownMatch = ownHolds.find((item) => item.personId === choice.userId && Date.parse(item.startsAt) === Date.parse(hold.start));
                          const otherMatch = held.find((item) => item.personId === choice.userId && Date.parse(item.startsAt) === Date.parse(hold.start));
                          removeHold(
                            {
                              personId: choice.userId,
                              person: choice.name ?? personName(choice.userId),
                              startsAt: hold.start,
                              forName: ownMatch?.forName ?? otherMatch?.for ?? hold.label.replace(/^Held for /, "").replace(/ · held$/, ""),
                              own: Boolean(ownMatch),
                            },
                            true,
                          );
                        }
                  }
                  timezone={timezone}
                  isPicked={(block) => Boolean(picked && picked.personId === choice.userId && block.start === picked.startsAt)}
                  onPick={() => undefined}
                />
              </div>
            </div>
          ))
        )}
        {picked ? (
          <div className="mt-3 rounded-xl border border-[var(--color-border-strong)] bg-[var(--color-surface)] p-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <p className="text-[13.5px] font-semibold text-[var(--color-heading)]">
                {picked.endsAt
                  ? `${fmtDate(onDay(picked.startsAt, timezone))} · ${fmtClockRange(picked.startsAt, picked.endsAt, timezone)}`
                  : picked.label}
                {picked.minutes && picked.minutes !== minutes ? (
                  <span className="font-normal text-[var(--color-muted)]"> ({fmtShortDuration(picked.minutes)})</span>
                ) : null}
                {picked.person ? <span className="font-normal text-[var(--color-muted)]"> with {picked.person}</span> : null}
              </p>
              {picked.outsideHours ? <Tag tone="yellow">Outside hours</Tag> : null}
            </div>
            {bookingBlocked ? <p className="mt-1 text-[12.5px] text-[var(--tag-red-text)]">{bookingBlocked}</p> : null}
            <div className="mt-2.5 flex flex-wrap items-center justify-end gap-2">
              {onOffer ? (
                <Button type="button" variant="secondary" className="h-8 px-3 text-xs" disabled={bookingBusy} onClick={() => onOffer(picked)}>
                  Offer in text
                </Button>
              ) : null}
              {onBook ? (
                <HoldButton
                  label="Book estimate"
                  hint="Hold to book"
                  pendingLabel="Booking…"
                  pending={bookingBusy}
                  disabled={Boolean(bookingBlocked)}
                  className="h-8 px-3 text-xs"
                  onConfirm={() => onBook(picked)}
                />
              ) : null}
            </div>
          </div>
        ) : null}
      </div>

      <div>
        <h4 className="mb-1.5 text-xs font-semibold text-[var(--color-muted)]">Open times</h4>
        {!hasAddress ? (
          <p className="mb-2 text-xs text-[var(--color-muted)]">No address yet — add one to calculate drive times.</p>
        ) : null}
        {loadingMore && !byDate.length ? (
          <p className="flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
            <Spinner className="h-3.5 w-3.5" /> Loading open times…
          </p>
        ) : byDate.length ? (
          <ul className="flex flex-col gap-1.5">
            {byDate.map((option) => {
              const selected = Boolean(picked && picked.startsAt === option.startsAt && picked.personId === option.personId);
              const drive = hasAddress ? driveOf(option) : null;
              const near = hasAddress ? (shownNear(option.near) ?? (drive === null ? "Nothing else booked near it" : null)) : null;
              return (
                <li key={option.id}>
                  <button
                    type="button"
                    aria-pressed={selected}
                    onClick={() => selectOption(option)}
                    className={cn(
                      "flex w-full items-center gap-3 rounded-[9px] border px-2.5 py-2 text-left outline-none focus-visible:shadow-[var(--focus-ring)]",
                      selected
                        ? "border-[var(--color-brand)] bg-[var(--color-brand-soft)]"
                        : "border-[var(--color-border)] bg-[var(--color-surface)] hover:border-[var(--color-border-strong)]",
                    )}
                  >
                    <span className="min-w-0 flex-1">
                      <span className="flex items-center gap-1.5 text-[13px] font-semibold text-[var(--color-heading)]">
                        <span className="min-w-0 truncate">
                          {option.label} <span className="font-normal text-[var(--color-muted)]">· {option.person}</span>
                        </span>
                        {option === best ? <Tag tone="green">Best fit</Tag> : null}
                      </span>
                      {near ? <span className={cn("block text-xs", driveTone(drive))}>{near}</span> : null}
                    </span>
                    <span className={cn("text-xs font-medium", selected ? "text-[var(--color-brand-strong)]" : "text-[var(--color-muted)]")}>
                      {selected ? "Selected" : "Use"}
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
        ) : moreError ? (
          <p className="text-[13px] text-[var(--color-bad)]">{moreError}</p>
        ) : (
          <p className="text-[13px] text-[var(--color-muted)]">No openings in the next two weeks.</p>
        )}
        {byDate.length && nextDay(searchedTo) <= last ? (
          <button
            type="button"
            disabled={loadingMore}
            onClick={() => loadMore(nextDay(searchedTo))}
            className="mt-2 flex w-full items-center justify-center gap-2 rounded-[9px] border border-dashed border-[var(--color-border-strong)] px-2.5 py-2 text-[13px] font-medium text-[var(--color-brand-strong)] outline-none hover:border-[var(--color-brand)] focus-visible:shadow-[var(--focus-ring)] disabled:opacity-60"
          >
            {loadingMore ? <Spinner className="h-3.5 w-3.5" /> : null}
            {loadingMore ? "Loading more dates…" : "Show more dates"}
          </button>
        ) : null}
      </div>
    </div>
  );
}

/** Whether the address was found inside the service area. */
function AddressStatus({ check, area }: { check: NonNullable<WorkflowCardDetail["addressCheck"]>; area: string | null }) {
  if (check.status === "ok") {
    return <span className="mt-0.5 block text-xs text-[var(--color-good)]">✓ Found in {area ?? "our area"}{check.km !== null ? `, ${check.km} km out` : ""}</span>;
  }
  if (check.status === "outside") {
    return (
      <span className="mt-0.5 block text-xs text-[var(--tag-red-text)]">
        Outside our area{check.formatted ? `: ${check.formatted}` : ""}{check.km !== null ? `, ${check.km} km away` : ""}
      </span>
    );
  }
  return <span className="mt-0.5 block text-xs text-[var(--tag-yellow-text)]">Couldn&apos;t find it near {area ?? "us"}: ask for the full address</span>;
}

const STATUS_WORDS: Record<string, string> = {
  estimate_scheduled: "Estimate scheduled",
  proposal_sent: "Proposal sent",
};
const statusWord = (status: string) => STATUS_WORDS[status] ?? status.charAt(0).toUpperCase() + status.slice(1).replace(/_/g, " ");

/** What they've done with us before: the same history the AI reads. */
function History({ history }: { history: WorkflowCardDetail["history"] | undefined }) {
  if (!history) return null;
  const otherDeals = history.deals.filter((deal) => !deal.thisCard);
  if (!history.proposals.length && !history.jobs.length && !otherDeals.length && !history.pastVisits.length) {
    return (
      <div>
        <h3 className="mb-1.5 text-xs font-semibold text-[var(--color-muted)]">History</h3>
        <p className="text-[13px] text-[var(--color-muted)]">New to us</p>
      </div>
    );
  }
  const row = "flex items-baseline justify-between gap-2 text-[13px] leading-5";
  return (
    <div className="flex flex-col gap-1">
      <h3 className="mb-0.5 text-xs font-semibold text-[var(--color-muted)]">History</h3>
      {history.jobs.map((job) => (
        <p key={job.id} className={row}>
          <span className="min-w-0 truncate text-[var(--color-heading)]">Job · {statusWord(job.status)}</span>
          <span className="shrink-0 text-xs tabular-nums text-[var(--color-muted)]">
            {job.completedOn ? fmtDate(job.completedOn) : job.scheduledOn ? fmtDate(job.scheduledOn) : job.amountCents ? fmtMoney(job.amountCents / 100) : ""}
          </span>
        </p>
      ))}
      {history.proposals.map((proposal, index) => (
        <p key={`${proposal.dealId}-${index}`} className={row}>
          <span className="min-w-0 truncate text-[var(--color-heading)]">
            Proposal · {statusWord(proposal.status)}
            {proposal.amountCents ? ` · ${fmtMoney(proposal.amountCents / 100)}` : ""}
          </span>
          <span className="shrink-0 text-xs tabular-nums text-[var(--color-muted)]">
            {fmtDate(proposal.acceptedAt ?? proposal.declinedAt ?? proposal.sentAt)}
          </span>
        </p>
      ))}
      {history.pastVisits.map((visit) => (
        <p key={visit.startsAt} className={row}>
          <span className="min-w-0 truncate text-[var(--color-heading)]">Estimate · {statusWord(visit.status === "scheduled" ? "done" : visit.status)}</span>
          <span className="shrink-0 text-xs tabular-nums text-[var(--color-muted)]">{fmtDate(visit.startsAt)}</span>
        </p>
      ))}
      {otherDeals.map((deal) => (
        <Link key={deal.id} href={`/deals/${deal.id}`} className={cn(row, "rounded hover:underline")}>
          <span className="min-w-0 truncate text-[var(--color-heading)]">Deal · {statusWord(deal.status)}</span>
          <span className="shrink-0 text-xs tabular-nums text-[var(--color-muted)]">{fmtDate(deal.createdAt)}</span>
        </Link>
      ))}
    </div>
  );
}


function Bell({ className }: { className?: string }) {
  return (
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" className={className}>
      <path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9" />
      <path d="M10.3 21a1.94 1.94 0 0 0 3.4 0" />
    </svg>
  );
}

/** A day ("2026-11-22") in the company's time zone, `offset` days from `nowMs`. */
function dayIn(zone: string, offset: number, nowMs = Date.now()) {
  return new Date(nowMs + offset * 86_400_000).toLocaleDateString("en-CA", { timeZone: zone });
}

/** A wall-clock time on `day` ("2026-11-22") in the company's time zone, as an ISO instant. */
function atZoneTime(day: string, hour: number, minute: number, zone: string) {
  const [year, month, date] = day.split("-").map(Number);
  const target = Date.UTC(year, month - 1, date, hour, minute);
  const format = new Intl.DateTimeFormat("en-US", {
    timeZone: zone,
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  });
  let guess = target;
  for (let pass = 0; pass < 2; pass += 1) {
    const parts = Object.fromEntries(format.formatToParts(new Date(guess)).map((part) => [part.type, Number(part.value)]));
    guess += target - Date.UTC(parts.year, parts.month - 1, parts.day, parts.hour % 24, parts.minute);
  }
  return new Date(guess).toISOString();
}

/** 9:00 a.m. on `day` in the company's time zone, as an instant. */
function nineAm(day: string, zone: string) {
  return atZoneTime(day, 9, 0, zone);
}

/** Default date & time for the custom reminder picker: ~1 hour from now rounded to 15 min. */
function defaultCustomDateTime(zone: string, nowMs: number): { date: string; time: string } {
  const rounded = Math.ceil((nowMs + 60 * 60_000) / (15 * 60_000)) * (15 * 60_000);
  const d = new Date(rounded);
  const date = d.toLocaleDateString("en-CA", { timeZone: zone });
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-US", { timeZone: zone, hourCycle: "h23", hour: "2-digit", minute: "2-digit" })
      .formatToParts(d)
      .map((part) => [part.type, part.value]),
  );
  const hour = parts.hour === "24" ? "00" : parts.hour;
  return { date, time: `${hour}:${parts.minute}` };
}

const QUICK_REMINDERS = [
  { label: "In 30 min", minutes: 30 },
  { label: "In 1 hour", minutes: 60 },
  { label: "In 2 hours", minutes: 120 },
  { label: "In 4 hours", minutes: 240 },
] as const;

/** Reminder dropdown: quick times today (30 min, 1h, 2h, 4h), later days at 9:00 a.m., custom date & time, or until they message. */
function ReminderMenu({
  timezone,
  reminded,
  showUntilMessage = true,
  disabled,
  onRemind,
  onClear,
}: {
  timezone: string;
  /** Active reminder: until they message (`until` null) or a reminder time. */
  reminded: { until: string | null } | null;
  /** Offer "Until they message" (open leads); booked cards use No reply needed instead. */
  showUntilMessage?: boolean;
  disabled: boolean;
  onRemind: (until: string | null) => void;
  onClear: () => void;
}) {
  const [open, setOpen] = useState(false);
  const [openedAt, setOpenedAt] = useState(() => Date.now());
  const [choosingCustom, setChoosingCustom] = useState(false);
  const [customDate, setCustomDate] = useState("");
  const [customTime, setCustomTime] = useState("");
  const [customError, setCustomError] = useState("");

  const today = dayIn(timezone, 0, openedAt);
  const maxDay = dayIn(timezone, 119, openedAt);
  const weekday = new Date(`${today}T12:00:00Z`).getUTCDay();
  const dayReminders = [
    { label: "Tomorrow", at: nineAm(dayIn(timezone, 1, openedAt), timezone) },
    { label: "In 3 days", at: nineAm(dayIn(timezone, 3, openedAt), timezone) },
    { label: "Next week", at: nineAm(dayIn(timezone, (8 - weekday) % 7 || 7, openedAt), timezone) },
  ];

  const closeMenu = () => {
    setOpen(false);
    setChoosingCustom(false);
    setCustomError("");
  };

  const pick = (until: string | null) => {
    closeMenu();
    onRemind(until);
  };

  const toggleOpen = (next: boolean) => {
    if (next) {
      setOpenedAt(Date.now());
      setCustomError("");
    } else {
      setChoosingCustom(false);
      setCustomError("");
    }
    setOpen(next);
  };

  const openCustomPicker = () => {
    const nowMs = Date.now();
    const initial = defaultCustomDateTime(timezone, nowMs);
    setOpenedAt(nowMs);
    setCustomDate(initial.date);
    setCustomTime(initial.time);
    setCustomError("");
    setChoosingCustom(true);
  };

  const submitCustom = (event: React.FormEvent) => {
    event.preventDefault();
    if (!customDate || !customTime) return;
    const [hourStr, minuteStr] = customTime.split(":");
    const hour = Number(hourStr);
    const minute = Number(minuteStr);
    if (!Number.isFinite(hour) || !Number.isFinite(minute)) return;
    const iso = atZoneTime(customDate, hour, minute, timezone);
    const ms = Date.parse(iso);
    const nowMs = Date.now();
    if (ms <= nowMs) {
      setCustomError("Pick a time in the future.");
      return;
    }
    if (ms > nowMs + 120 * 86_400_000) {
      setCustomError("Pick a date within 120 days.");
      return;
    }
    pick(iso);
  };

  const quickHint = (minutes: number) => {
    const preview = new Date(openedAt + minutes * 60_000);
    const previewDay = preview.toLocaleDateString("en-CA", { timeZone: timezone });
    if (previewDay === today) {
      return preview.toLocaleTimeString("en-CA", { timeZone: timezone, hour: "numeric", minute: "2-digit" });
    }
    return fmtFollowUp(preview.toISOString(), timezone);
  };

  return (
    <Popover
      open={open}
      onOpenChange={toggleOpen}
      align="end"
      className="w-64 p-1"
      trigger={
        <Button
          type="button"
          variant="secondary"
          aria-expanded={open}
          className={cn("h-7 shrink-0 gap-1.5 px-2.5 text-xs", reminded && "text-[var(--color-brand-strong)]")}
          disabled={disabled}
          onClick={() => toggleOpen(!open)}
        >
          <Bell className="h-3.5 w-3.5" />
          {reminded ? "Reminder set" : "Reminder"}
        </Button>
      }
    >
      {reminded ? (
        <>
          <p className="px-2 py-1.5 text-xs text-[var(--color-muted)]">
            {reminded.until ? `Reminder ${fmtFollowUp(reminded.until, timezone)}, sooner if they message` : "Until they message"}
          </p>
          <MenuItem
            onClick={() => {
              closeMenu();
              onClear();
            }}
          >
            Clear reminder
          </MenuItem>
        </>
      ) : (
        <>
          <p className="px-2 pb-0.5 pt-1 text-[11px] font-medium text-[var(--color-faint)]">Today</p>
          {QUICK_REMINDERS.map((item) => (
            <MenuItem key={item.minutes} onClick={() => pick(new Date(Date.now() + item.minutes * 60_000).toISOString())}>
              <span className="flex-1">{item.label}</span>
              <span className="text-xs tabular-nums text-[var(--color-faint)]">{quickHint(item.minutes)}</span>
            </MenuItem>
          ))}
          <div className="my-1 h-px bg-[var(--color-border)]" />
          <p className="px-2 pb-0.5 pt-1 text-[11px] font-medium text-[var(--color-faint)]">Later · 9:00 a.m.</p>
          {dayReminders.map((reminder) => (
            <MenuItem key={reminder.label} onClick={() => pick(reminder.at)}>
              <span className="flex-1">{reminder.label}</span>
              <span className="text-xs text-[var(--color-faint)]">{fmtFollowUp(reminder.at, timezone).split(" ")[0]}</span>
            </MenuItem>
          ))}
          {choosingCustom ? (
            <form onSubmit={submitCustom} className="mt-1 flex flex-col gap-1.5 rounded-md bg-[var(--color-surface-2)] p-2">
              <div className="flex gap-1.5">
                <Input
                  type="date"
                  autoFocus
                  aria-label="Reminder date"
                  value={customDate}
                  min={today}
                  max={maxDay}
                  className="h-8 min-w-0 flex-1 px-2 text-xs"
                  onChange={(event) => {
                    const nextDate = event.target.value;
                    setCustomDate(nextDate);
                    if (nextDate && nextDate !== today && customDate === today) setCustomTime("09:00");
                    setCustomError("");
                  }}
                />
                <Input
                  type="time"
                  aria-label="Reminder time"
                  value={customTime}
                  className="h-8 w-[104px] shrink-0 px-2 text-xs"
                  onChange={(event) => {
                    setCustomTime(event.target.value);
                    setCustomError("");
                  }}
                />
              </div>
              {customError ? <p className="text-[11px] text-[var(--tag-red-text)]">{customError}</p> : null}
              <Button type="submit" className="h-7 w-full text-xs" disabled={!customDate || !customTime}>
                Set reminder
              </Button>
            </form>
          ) : (
            <MenuItem onClick={openCustomPicker}>Pick date &amp; time…</MenuItem>
          )}
          {showUntilMessage ? (
            <>
              <div className="my-1 h-px bg-[var(--color-border)]" />
              <MenuItem onClick={() => pick(null)}>Until they message</MenuItem>
            </>
          ) : null}
        </>
      )}
    </Popover>
  );
}

/** Click-to-edit field for Name, Email, or Address right inside the card sidebar. */
function InlineField({
  value,
  placeholder,
  label,
  type = "text",
  heading = false,
  disabled = false,
  onSave,
}: {
  value: string;
  placeholder: string;
  label: string;
  type?: "text" | "email";
  heading?: boolean;
  disabled?: boolean;
  onSave: (next: string) => Promise<boolean>;
}) {
  const [editing, setEditing] = useState(false);
  const [draft, setDraft] = useState(value);
  const [saving, setSaving] = useState(false);

  const open = () => {
    if (disabled) return;
    setDraft(value);
    setEditing(true);
  };

  const commit = async () => {
    const trimmed = draft.trim();
    if (trimmed === value.trim()) {
      setEditing(false);
      return;
    }
    setSaving(true);
    const ok = await onSave(trimmed);
    setSaving(false);
    if (ok) setEditing(false);
  };

  if (editing) {
    return (
      <form
        className="flex flex-col gap-1.5"
        onSubmit={(event) => {
          event.preventDefault();
          void commit();
        }}
      >
        <Input
          type={type}
          aria-label={label}
          autoFocus
          value={draft}
          placeholder={placeholder}
          disabled={saving}
          onChange={(event) => setDraft(event.target.value)}
          onKeyDown={(event) => {
            if (event.key === "Escape") {
              event.stopPropagation();
              setEditing(false);
            }
          }}
          className="h-8 text-[13px]"
        />
        <span className="flex items-center gap-1.5">
          <Button type="submit" className="h-7 px-2.5 text-xs" disabled={saving}>
            {saving ? <Spinner className="h-3 w-3" /> : null}
            Save
          </Button>
          <Button type="button" variant="ghost" className="h-7 px-2 text-xs" disabled={saving} onClick={() => setEditing(false)}>
            Cancel
          </Button>
        </span>
      </form>
    );
  }

  return (
    <button
      type="button"
      disabled={disabled}
      onClick={open}
      title={`Edit ${label.toLowerCase()}`}
      className={cn(
        "group inline-flex max-w-full items-start gap-1.5 rounded text-left outline-none hover:text-[var(--color-brand-strong)] focus-visible:shadow-[var(--focus-ring)] disabled:cursor-default",
        heading ? "text-base font-semibold leading-6 text-[var(--color-heading)]" : "text-[13px] text-[var(--color-heading)]",
      )}
    >
      <span className={cn("min-w-0 break-words", !value && "text-[var(--color-muted)]")}>{value || placeholder}</span>
      {!disabled ? (
        <svg
          aria-hidden="true"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="2"
          strokeLinecap="round"
          strokeLinejoin="round"
          className={cn(
            "shrink-0 text-[var(--color-faint)] opacity-0 transition-opacity group-hover:opacity-100 group-focus-visible:opacity-100",
            heading ? "mt-1 h-3.5 w-3.5" : "mt-0.5 h-3 w-3",
          )}
        >
          <path d="M12 20h9" />
          <path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z" />
        </svg>
      ) : null}
    </button>
  );
}

/** "⋯": what's rarely needed. Today, Ignore this number (inline confirm). */
function MoreMenu({ name, disabled, onIgnore }: { name: string; disabled: boolean; onIgnore: () => void }) {
  const [open, setOpen] = useState(false);
  const [confirming, setConfirming] = useState(false);
  const close = () => {
    setOpen(false);
    setConfirming(false);
  };
  return (
    <span className="relative flex">
      <Button
        type="button"
        variant="secondary"
        className="h-9 w-9 px-0"
        aria-label="More"
        aria-expanded={open}
        disabled={disabled}
        onClick={() => {
          setOpen(!open);
          if (open) setConfirming(false);
        }}
      >
        <svg aria-hidden="true" viewBox="0 0 24 24" fill="currentColor" className="h-4 w-4">
          <circle cx="5" cy="12" r="1.8" />
          <circle cx="12" cy="12" r="1.8" />
          <circle cx="19" cy="12" r="1.8" />
        </svg>
      </Button>
      {open ? (
        <span role="menu" className="absolute bottom-full right-0 z-20 mb-1.5 w-64 rounded-lg border border-[var(--color-border)] bg-[var(--color-surface)] p-1.5 shadow-lg">
          {confirming ? (
            <span className="flex flex-col gap-2 p-1.5 text-xs">
              <span className="leading-4 text-[var(--color-text)]">
                Ignore {name}&apos;s number? Asmaa stops reading it and the card closes. Undo in Settings › Ignored numbers.
              </span>
              <span className="flex justify-end gap-1.5">
                <Button type="button" variant="ghost" className="h-7 px-2 text-xs" onClick={close}>
                  Cancel
                </Button>
                <Button
                  type="button"
                  variant="danger"
                  className="h-7 px-2.5 text-xs"
                  disabled={disabled}
                  onClick={() => {
                    close();
                    onIgnore();
                  }}
                >
                  Ignore number
                </Button>
              </span>
            </span>
          ) : (
            <button
              type="button"
              role="menuitem"
              className="flex w-full flex-col rounded-md px-2.5 py-2 text-left hover:bg-[var(--color-hover)]"
              onClick={() => setConfirming(true)}
            >
              <span className="text-[13px] font-medium text-[var(--tag-red-text)]">Ignore this number</span>
              <span className="text-xs text-[var(--color-muted)]">Crew, suppliers, anyone who isn&apos;t a customer</span>
            </button>
          )}
        </span>
      ) : null}
    </span>
  );
}

const HOLD_MS = 600;

/**
 * Primary action button with a press-and-hold barrier (~600ms).
 * Quick clicks never fire: the blue sweep retracts and the button briefly prompts "Hold to …" in place.
 */
function HoldButton({
  label,
  hint,
  pendingLabel,
  pending = false,
  disabled = false,
  className,
  onConfirm,
}: {
  label: string;
  hint: string;
  pendingLabel: string;
  pending?: boolean;
  disabled?: boolean;
  className?: string;
  onConfirm: () => void;
}) {
  const [holding, setHolding] = useState(false);
  const [completed, setCompleted] = useState(false);
  const [showHint, setShowHint] = useState(false);
  const holdTimer = useRef<number | null>(null);
  const hintTimer = useRef<number | null>(null);
  const holdingRef = useRef(false);
  const onConfirmRef = useRef(onConfirm);
  onConfirmRef.current = onConfirm;

  const clearHoldTimer = () => {
    if (holdTimer.current !== null) {
      window.clearTimeout(holdTimer.current);
      holdTimer.current = null;
    }
  };

  const clearHintTimer = () => {
    if (hintTimer.current !== null) {
      window.clearTimeout(hintTimer.current);
      hintTimer.current = null;
    }
  };

  const cancelHold = (notifyShortTap: boolean) => {
    if (!holdingRef.current) return;
    holdingRef.current = false;
    clearHoldTimer();
    setHolding(false);
    if (notifyShortTap) {
      clearHintTimer();
      setShowHint(true);
      hintTimer.current = window.setTimeout(() => {
        hintTimer.current = null;
        setShowHint(false);
      }, 1600);
    }
  };

  const startHold = () => {
    if (disabled || pending || holdingRef.current || completed) return;
    clearHintTimer();
    setShowHint(false);
    holdingRef.current = true;
    setHolding(true);
    holdTimer.current = window.setTimeout(() => {
      holdTimer.current = null;
      holdingRef.current = false;
      setHolding(false);
      setCompleted(true);
      onConfirmRef.current();
    }, HOLD_MS);
  };

  useEffect(() => {
    if (!disabled && !pending) return;
    if (holdingRef.current) {
      holdingRef.current = false;
      clearHoldTimer();
      setHolding(false);
    }
  }, [disabled, pending]);

  useEffect(() => {
    if (!completed || pending) return;
    const t = window.setTimeout(() => setCompleted(false), 250);
    return () => window.clearTimeout(t);
  }, [completed, pending]);

  useEffect(() => {
    if (!holding) return;
    const onWindowUp = () => cancelHold(false);
    window.addEventListener("pointerup", onWindowUp);
    window.addEventListener("pointercancel", onWindowUp);
    window.addEventListener("blur", onWindowUp);
    return () => {
      window.removeEventListener("pointerup", onWindowUp);
      window.removeEventListener("pointercancel", onWindowUp);
      window.removeEventListener("blur", onWindowUp);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [holding]);

  useEffect(() => {
    return () => {
      clearHoldTimer();
      clearHintTimer();
    };
  }, []);

  const filled = holding || completed || pending;
  const activeText = pending ? pendingLabel : showHint ? hint : label;

  const content = (
    <span className="inline-grid place-items-center">
      {/* Invisible sizers lock button width across states so it never shifts horizontally. */}
      <span aria-hidden="true" className="invisible col-start-1 row-start-1 whitespace-nowrap">
        {label}
      </span>
      <span aria-hidden="true" className="invisible col-start-1 row-start-1 whitespace-nowrap">
        {hint}
      </span>
      <span aria-hidden="true" className="invisible col-start-1 row-start-1 inline-flex items-center gap-1.5 whitespace-nowrap">
        <span className="h-3.5 w-3.5 shrink-0" />
        {pendingLabel}
      </span>
      <span className="col-start-1 row-start-1 inline-flex items-center justify-center gap-1.5 whitespace-nowrap">
        {pending ? <Spinner className="h-3.5 w-3.5" /> : null}
        {activeText}
      </span>
    </span>
  );

  return (
    <button
      type="button"
      title={hint}
      aria-label={`${label} (${hint.toLowerCase()})`}
      disabled={disabled || pending}
      onContextMenu={(event) => event.preventDefault()}
      onPointerDown={(event) => {
        if (event.pointerType === "mouse" && event.button !== 0) return;
        startHold();
      }}
      onPointerUp={() => cancelHold(true)}
      onPointerLeave={() => cancelHold(false)}
      onPointerCancel={() => cancelHold(false)}
      onKeyDown={(event) => {
        if (event.key !== "Enter" && event.key !== " ") return;
        event.preventDefault();
        if (!event.repeat) startHold();
      }}
      onKeyUp={(event) => {
        if (event.key !== "Enter" && event.key !== " ") return;
        event.preventDefault();
        cancelHold(true);
      }}
      onBlur={() => cancelHold(false)}
      className={cn(
        "relative inline-flex h-9 shrink-0 cursor-pointer select-none touch-none items-center justify-center overflow-hidden rounded-[var(--radius-control)] bg-[var(--color-primary)] px-4 text-[13px] font-medium text-[var(--color-primary-ink)] outline-none transition-transform duration-100 hover:bg-[var(--color-primary-hover)] focus-visible:shadow-[var(--focus-ring)] disabled:pointer-events-none",
        disabled && !pending && "opacity-45",
        holding && "scale-[0.985]",
        showHint && "ring-2 ring-[var(--color-brand)]/45",
        className,
      )}
    >
      {content}
      <span
        aria-hidden="true"
        style={{
          clipPath: filled ? "inset(0 0% 0 0)" : "inset(0 100% 0 0)",
          transition: holding ? `clip-path ${HOLD_MS}ms linear` : "clip-path 180ms ease-out",
        }}
        className="pointer-events-none absolute inset-0 flex items-center justify-center bg-[var(--color-brand)] text-[var(--color-brand-ink)]"
      >
        {content}
      </span>
    </button>
  );
}

function CardDialog({
  id,
  summary,
  labels,
  flow,
  backgroundDrafting,
  onToast,
  onClose,
  onRefresh,
  onDone,
}: {
  id: string;
  /** From the board; a card opened from the panel may not be on it. */
  summary: WorkflowCardSummary | null;
  labels: WorkflowLabelDef[];
  flow: WorkflowFlowGraph;
  backgroundDrafting: boolean;
  onToast: (toast: { message: string; onUndo?: () => Promise<Result> }) => void;
  onClose: () => void;
  onRefresh: () => void;
  onDone: () => void;
}) {
  const [card, setCard] = useState<WorkflowCardDetail | null>(null);
  const [suggestion, setSuggestion] = useState<WorkflowSuggestion | null>(null);
  const [error, setError] = useState("");
  const [asking, setAsking] = useState(false);
  const [pending, startTransition] = useTransition();
  const [chat, setChat] = useState<ChatLine[]>(() => {
    try {
      const saved = typeof window !== "undefined" ? window.sessionStorage.getItem(`workflow-asmaa-chat:${id}`) : null;
      return saved ? (JSON.parse(saved) as ChatLine[]) : [];
    } catch {
      return [];
    }
  });
  useEffect(() => {
    try {
      if (chat.length) window.sessionStorage.setItem(`workflow-asmaa-chat:${id}`, JSON.stringify(chat.slice(-24)));
      else window.sessionStorage.removeItem(`workflow-asmaa-chat:${id}`);
    } catch {
      // Ignore storage quota / private mode issues.
    }
  }, [chat, id]);
  const [chatOpen, setChatOpen] = useState(false);
  const [tab, setTab] = useState<"conversation" | "flow">("conversation");
  const [slots, setSlots] = useState<Record<string, WorkflowTime>>({});
  const [bookTime, setBookTime] = useState<WorkflowTime | null>(null);
  const [lead, setLead] = useState<WorkflowLeadFields>(emptyLead);
  /** Manual inline edits to Asmaa's draft text (keeps {{t1}} placeholders intact). */
  const [draftOverride, setDraftOverride] = useState<string | null>(null);
  const [editingDraft, setEditingDraft] = useState(false);
  /** Selected index across Asmaa's draft options (0 = Recommended, 1..2 = Alternatives). */
  const [optionIdx, setOptionIdx] = useState(0);
  /** Inline confirmation for destructive/sidebar actions (replaces window.confirm). */
  const [confirming, setConfirming] = useState<{
    question: string;
    label: string;
    danger?: boolean;
    action: () => Promise<Result>;
  } | null>(null);
  /** Bumped when customer address changes so the right-hand calendar immediately recalculates drives. */
  const [calendarVersion, setCalendarVersion] = useState(0);
  /** How her reply goes; null follows the way they last wrote. */
  const [channel, setChannel] = useState<WorkflowReplyChannel | null>(null);
  /** Create lead's form, filled from what we know; null while closed. */
  const [newLead, setNewLead] = useState<WorkflowNewLead | null>(null);
  /** The time shown on the right: a slot's id, or "book". */
  const [focus, setFocus] = useState<string | null>(null);
  /** Channel of a message just sent from this open card (keeps dialog open with confirmation). */
  const [justSent, setJustSent] = useState<WorkflowReplyChannel | null>(null);
  /** Optional follow-up override chosen in the draft box BEFORE clicking Send. */
  const [draftFollowUp, setDraftFollowUp] = useState<{ set: true; at: string | null } | null>(null);
  const [editingDraftFollowUp, setEditingDraftFollowUp] = useState(false);
  const [draftFollowUpInput, setDraftFollowUpInput] = useState("");

  function take(next: WorkflowSuggestion | null) {
    if (next) setJustSent(null);
    setSuggestion(next);
    setSlots(Object.fromEntries((next?.times ?? []).map((time) => [time.id, time])));
    setBookTime(next?.book ?? next?.options?.[0] ?? null);
    setLead(next?.lead ?? emptyLead);
    setDraftOverride(null);
    setEditingDraft(false);
    setDraftFollowUp(null);
    setEditingDraftFollowUp(false);
    setOptionIdx(0);
    setConfirming(null);
    setChannel(null);
    // The first offered time's day shows straight away.
    setFocus(next?.action === "book" ? "book" : next?.action === "text" ? (next.times[0]?.id ?? null) : null);
  }

  useEffect(() => {
    let cancelled = false;
    getWorkflowCard(id).then(
      (detail) => {
        if (cancelled) return;
        setCard(detail);
        take(detail.suggestion);
      },
      () => !cancelled && setError("This card couldn't load."),
    );
    return () => {
      cancelled = true;
    };
  }, [id]);

  useEffect(() => {
    const keydown = (event: KeyboardEvent) => {
      // Escape closes the Create lead popup first, not the card under it.
      if (event.key === "Escape" && !newLead) onClose();
    };
    window.addEventListener("keydown", keydown);
    return () => window.removeEventListener("keydown", keydown);
  }, [onClose, newLead]);

  const name = summary?.name ?? card?.name ?? card?.phone ?? "…";
  const stage: WorkflowStage = card?.stage ?? summary?.stage ?? "maybe";
  const open = isOpen(stage);

  function say(text: string) {
    const lines: ChatLine[] = [...chat, { from: "you", text }];
    setChat(lines);
    setError("");
    setAsking(true);
    chatWorkflowAI(
      id,
      lines.map(({ from, text: lineText }) => ({ from, text: lineText })),
    ).then((result) => {
      setAsking(false);
      if (!result.ok) {
        setChat([...lines, { from: "ai", text: result.error ?? "I couldn't answer that. Try again." }]);
        return;
      }
      setChat([
        ...lines,
        {
          from: "ai",
          text: result.answer || (result.suggestion ? "I updated the recommendation." : "Done."),
          updated: Boolean(result.suggestion),
        },
      ]);
      if (result.suggestion) take(result.suggestion);
    });
  }

  // A read is due (they just wrote): wait until a minute after their last
  // message, then pick up her read (or, without the background reader, ask
  // for it), so an open card never sits on an old recommendation.
  const [waitUntil, setWaitUntil] = useState<number | null>(null);
  const due = Boolean(card && open && card.readStep);
  // Her last read failed: the newest line on the card's trail says so.
  const lastLine = card?.trail.reduce<WorkflowTrailLine | null>((latest, line) => (!latest || line.at > latest.at ? line : latest), null) ?? null;
  const readFailure = lastLine?.check === "failed" ? lastLine : null;
  useEffect(() => {
    if (!card || !due) return;
    const lastIn = [...card.messages].reverse().find((message) => message.direction === "inbound");
    const quietAt = Math.max(new Date(summary?.activityAt ?? card.createdAt).getTime(), lastIn ? new Date(lastIn.at).getTime() : 0) + QUIET_MS;
    setWaitUntil(quietAt > Date.now() ? quietAt : null);
    let cancelled = false;
    const look = () =>
      getWorkflowCard(id)
        .catch(() => null)
        .then((fresh) => {
          if (cancelled || !fresh) return;
          if (!fresh.readStep) {
            setCard(fresh);
            take(fresh.suggestion);
          } else timer = setTimeout(look, 8000);
        });
    let timer = setTimeout(
      () => {
        setWaitUntil(null);
        if (backgroundDrafting) look();
        else retry();
      },
      Math.max(quietAt - Date.now(), 0) + (backgroundDrafting ? 5000 : 0),
    );
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
    // Only when a read becomes due, not on every reload of the card.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [due, id]);

  // A fresh read from scratch, when this one is off.
  const [retrying, setRetrying] = useState(false);
  function retry() {
    setError("");
    setJustSent(null);
    setAsking(true);
    setRetrying(true);
    suggestNext(id).then((result) => {
      setAsking(false);
      setRetrying(false);
      if (!result.ok) setError(result.error ?? "Asmaa couldn't read the card.");
      getWorkflowCard(id)
        .then((fresh) => {
          setCard(fresh);
          take(fresh.suggestion);
        })
        .catch(() => null);
    });
  }

  function createFollowUp() {
    setError("");
    setJustSent(null);
    setAsking(true);
    setRetrying(true);
    draftWorkflowFollowUp(id).then((result) => {
      setAsking(false);
      setRetrying(false);
      if (!result.ok) setError(result.error ?? "Asmaa couldn't draft a follow-up.");
      getWorkflowCard(id)
        .then((fresh) => {
          setCard(fresh);
          take(fresh.suggestion);
        })
        .catch(() => null);
    });
  }

  // Re-check once shortly after sending so a delivery failure (e.g. Quo A2P) surfaces inline while the card stays open.
  useEffect(() => {
    if (!justSent) return;
    let cancelled = false;
    const timer = setTimeout(() => {
      getWorkflowCard(id)
        .then((fresh) => {
          if (cancelled) return;
          setCard((current) => {
            if (!current) return fresh;
            const changed =
              fresh.messages.length !== current.messages.length ||
              fresh.messages.some(
                (message, index) =>
                  message.failed !== current.messages[index]?.failed ||
                  message.error !== current.messages[index]?.error ||
                  message.by !== current.messages[index]?.by,
              );
            return changed ? fresh : current;
          });
        })
        .catch(() => null);
    }, 4000);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [justSent, id]);

  function run(
    action: () => Promise<Result>,
    toast?: { message: string; onUndo?: () => Promise<Result> },
    options?: { keepOpen?: boolean; sentMessage?: { channel: WorkflowReplyChannel; text: string } },
  ) {
    setError("");
    setConfirming(null);
    startTransition(async () => {
      const result = await action();
      if (!result.ok) setError(result.error ?? "That didn't work.");
      else if (options?.keepOpen) {
        if (toast) onToast(toast);
        if (options.sentMessage) {
          const sent = options.sentMessage;
          setJustSent(sent.channel);
          setTab("conversation");
          take(null);
          // Populate the sent message in the conversation thread right away while the full card refreshes.
          setCard((current) =>
            current
              ? {
                  ...current,
                  suggestion: null,
                  unansweredSince: null,
                  snoozed: false,
                  snoozedUntil: null,
                  messages: [
                    ...current.messages,
                    {
                      direction: "outbound",
                      channel: sent.channel,
                      text: sent.text,
                      subject: null,
                      by: null,
                      ai: true,
                      at: new Date().toISOString(),
                      callId: null,
                      call: null,
                    },
                  ],
                }
              : current,
          );
        }
        const fresh = await getWorkflowCard(id).catch(() => null);
        if (fresh) {
          setCard(fresh);
          take(fresh.suggestion);
        } else if (!options.sentMessage) {
          take(null);
        }
        onRefresh();
      } else {
        if (toast) onToast(toast);
        onDone();
      }
    });
  }

  async function saveContactField(fields: { name?: string; address?: string; email?: string }): Promise<boolean> {
    setError("");
    const result = await updateWorkflowContact(id, fields);
    if (!result.ok) {
      setError(result.error ?? "Couldn't save that change.");
      return false;
    }
    const fresh = await getWorkflowCard(id).catch(() => null);
    if (fresh) {
      setCard(fresh);
      setLead((current) => ({
        ...current,
        ...(fields.name !== undefined ? { name: fields.name || null } : {}),
        ...(fields.address !== undefined ? { address: fields.address || null } : {}),
        ...(fields.email !== undefined ? { email: fields.email || null } : {}),
      }));
    }
    if (fields.address !== undefined) setCalendarVersion((version) => version + 1);
    onToast({ message: "Saved customer details" });
    return true;
  }

  const step: Step | null = suggestion?.action ?? null;
  const draftOptions =
    step === "text" && suggestion?.message
      ? [{ label: "Recommended", message: suggestion.message }, ...(suggestion.alternatives ?? [])]
      : [];
  const safeOptionIdx = draftOptions.length ? Math.min(optionIdx, draftOptions.length - 1) : 0;
  const template = draftOptions[safeOptionIdx]?.message ?? suggestion?.message ?? "";
  const activeTemplate = draftOverride ?? template;
  const selectDraftOption = (nextIdx: number) => {
    if (!draftOptions.length) return;
    const wrapped = (nextIdx + draftOptions.length) % draftOptions.length;
    setOptionIdx(wrapped);
    setDraftOverride(null);
    setEditingDraft(false);
  };
  // {{t1}} reads "Wednesday at 10 AM", {{t1:day}} "Wednesday", {{t1:time}} "10 AM".
  const slotText = (slotId: string, part: string | undefined) => {
    const time = slots[slotId];
    if (!time || !card) return null;
    return workflowTextTime(time.startsAt, card.timezone, part === "day" || part === "time" ? part : null);
  };
  const text = activeTemplate.replace(SLOT, (whole, slotId: string, part?: string) => slotText(slotId, part) ?? whole);
  // The times this text offers, remembered so their reply books exactly one of them.
  const mentions = [...activeTemplate.matchAll(SLOT)];
  const offeredTimes = [...new Set(mentions.map((match) => match[1]))].flatMap((slotId) =>
    slots[slotId] ? [{ ...slots[slotId], dayOnly: mentions.every((match) => match[1] !== slotId || match[2] === "day") }] : [],
  );
  const focused = focus === "book" ? bookTime : focus ? (slots[focus] ?? null) : null;
  const needsLead = card ? !card.leadId : false;
  const leadMissing = needsLead && (!lead.name?.trim() || !lead.address?.trim());
  const replyBy: WorkflowReplyChannel = channel ?? (card ? workflowReplyChannel(card) : "sms");
  const canEmail = Boolean(card?.email || lead.email?.trim());
  const canText = Boolean(card?.phone);
  /** Booking needs their name, a phone number or email, and the address. */
  const missing = card ? workflowMissing(card, lead) : [];
  const pickTime = (time: WorkflowTime) => {
    if (focus === "book") setBookTime(time);
    else if (focus) setSlots((current) => ({ ...current, [focus]: { ...time, id: focus } }));
  };
  const holdMinutes = card?.settings.holdMinutes ?? 60;
  const ownHolds: ActiveHold[] =
    card && stage !== "booked" && stage !== "closed" && holdMinutes > 0
      ? (card.offered ?? []).flatMap((item) => {
          const untilMs = Date.parse(item.sentAt) + holdMinutes * 60_000;
          if (item.releasedAt || item.dayOnly || !(untilMs > Date.now()) || !(Date.parse(item.startsAt) > Date.now())) return [];
          return [
            {
              personId: item.personId,
              person: item.person ?? card.people.find((person) => person.id === item.personId)?.name ?? "",
              startsAt: item.startsAt,
              forName: name,
              own: true,
              until: new Date(untilMs).toISOString(),
            },
          ];
        })
      : [];
  const reloadCard = () =>
    getWorkflowCard(id)
      .then(setCard)
      .catch(() => null);
  const tag = stageOf(stage);
  const cardLabels = card?.labels ?? summary?.labels ?? [];
  const attention = cardLabels.find((label) => label.key === "needs_attention")?.reason ?? null;

  // Inline confirmation for destructive/sidebar actions (never native window.confirm).
  const askConfirm = (
    question: string,
    label: string,
    action: () => Promise<Result>,
    danger = false,
  ) => {
    setConfirming({ question, label, danger, action });
  };
  const canIgnore = Boolean(card && !card.aiOff && card.phone && stage === "maybe");
  const canRemind = Boolean(card && !card.snoozed && (isOpen(stage) || stage === "booked"));
  const unansweredSince = card
    ? card.unansweredSince !== undefined
      ? card.unansweredSince
      : (summary?.unansweredSince ?? null)
    : (summary?.unansweredSince ?? null);
  const reminder = Boolean(unansweredSince && card?.snoozedUntil && Date.parse(unansweredSince) === Date.parse(card.snoozedUntil));
  const showReminderBanner = Boolean(card?.snoozed);
  const showWaitingBanner = Boolean(!showReminderBanner && unansweredSince);
  const hasActionableFlag = cardLabels.some(
    (label) =>
      label.key === "needs_attention" ||
      label.key === "reply_ready" ||
      label.key === "ready_to_book" ||
      label.key === "follow_up_due",
  );
  const hasActionableSuggestion = Boolean(suggestion && suggestion.action !== "none");
  const canDismiss = Boolean(
    card &&
      !showWaitingBanner &&
      !showReminderBanner &&
      (isOpen(stage) || stage === "booked") &&
      (hasActionableFlag || hasActionableSuggestion || Boolean(attention)),
  );
  const more = canIgnore ? <MoreMenu name={name} disabled={pending} onIgnore={() => run(() => turnWorkflowAiOff({ cardId: id }, "other", null))} /> : null;
  const firstSlot = Object.keys(slots)[0] ?? null;
  const doRemind = (until: string | null) =>
    run(() => snoozeWorkflowCard(id, until), {
      message: until ? `Reminder set for ${name} · ${fmtFollowUp(until, card?.timezone)}` : `Paused ${name} until they message`,
      onUndo: () => wakeWorkflowCard(id),
    });
  const doDismiss = () =>
    run(() => dismissWorkflowReply(id), {
      message: `Marked no reply needed · ${name}`,
      onUndo: () => undismissWorkflowReply(id),
    });
  const canChat = open && !card?.aiOff;

  /** Icon-only sparkle-pen toggle for inline Ask Asmaa ("Help me write" style). */
  const askAsmaaToggle = canChat ? (
    <button
      type="button"
      onClick={() => setChatOpen((prev) => !prev)}
      aria-label="Ask Asmaa"
      aria-expanded={chatOpen}
      title="Ask Asmaa"
      className={cn(
        "relative flex h-9 w-9 items-center justify-center rounded-lg outline-none transition-colors focus-visible:shadow-[var(--focus-ring)]",
        chatOpen
          ? "bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)]"
          : "text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]",
      )}
    >
      <SparklePen className="h-[18px] w-[18px]" />
      {chat.length && !chatOpen ? (
        <span className="absolute right-1.5 top-1.5 h-1.5 w-1.5 rounded-full bg-[var(--color-brand)]" aria-hidden="true" />
      ) : null}
    </button>
  ) : null;

  /** Compact follow-up timing pill + floating popover menu (only shown on text drafts). */
  const followUpMenu =
    step === "text" && card
      ? (() => {
          const preview = previewTextSentFollowUp(
            flow,
            card.stage,
            suggestion?.flowNodeId ?? card.flowNodeId,
            new Date(),
            card.timezone,
          );
          const effectiveAt = draftFollowUp ? draftFollowUp.at : preview.waitUntil;
          const label = effectiveAt ? fmtFollowUpIn(effectiveAt).replace(/^in\s+/i, "") : "Off";
          const presets = [
            { label: "In 2 hours", ms: 2 * 3_600_000 },
            { label: "In 1 day", ms: 24 * 3_600_000 },
            { label: "In 3 days", ms: 3 * 24 * 3_600_000 },
            { label: "In 1 week", ms: 7 * 24 * 3_600_000 },
            { label: "In 2 weeks", ms: 14 * 24 * 3_600_000 },
            { label: "In 1 month", ms: 30 * 24 * 3_600_000 },
          ];
          return (
            <div className="relative">
              {editingDraftFollowUp ? (
                <div className="absolute bottom-11 left-0 z-20 w-56 rounded-xl border border-[var(--color-border-strong)] bg-[var(--color-surface)] py-1 text-[12.5px] shadow-[var(--shadow-pop)]">
                  <div className="px-3 py-1 text-[11px] font-medium text-[var(--color-muted)]">Next follow-up</div>
                  {presets.map((preset) => (
                    <button
                      key={preset.label}
                      type="button"
                      onClick={() => {
                        setDraftFollowUp({ set: true, at: new Date(Date.now() + preset.ms).toISOString() });
                        setEditingDraftFollowUp(false);
                      }}
                      className="flex w-full items-center justify-between px-3 py-1.5 text-left text-[var(--color-heading)] outline-none hover:bg-[var(--color-hover)]"
                    >
                      <span>{preset.label}</span>
                    </button>
                  ))}
                  <div className="my-1 border-t border-[var(--color-border)]" />
                  <div className="space-y-1.5 px-3 py-1.5">
                    <div className="text-[11px] font-medium text-[var(--color-muted)]">Specific date</div>
                    <div className="flex items-center gap-1.5">
                      <input
                        type="datetime-local"
                        value={draftFollowUpInput}
                        onChange={(e) => setDraftFollowUpInput(e.target.value)}
                        className="h-7 min-w-0 flex-1 rounded-md border border-[var(--color-border-strong)] bg-[var(--color-surface-2)] px-2 text-[11px] text-[var(--color-heading)] outline-none focus:border-[var(--color-brand)]"
                      />
                      <button
                        type="button"
                        onClick={() => {
                          if (!draftFollowUpInput) return;
                          const parsed = new Date(draftFollowUpInput);
                          if (Number.isNaN(parsed.getTime())) return;
                          setDraftFollowUp({ set: true, at: parsed.toISOString() });
                          setEditingDraftFollowUp(false);
                        }}
                        className="h-7 shrink-0 rounded-md bg-[var(--color-primary)] px-2.5 text-[11px] font-medium text-[var(--color-primary-ink)]"
                      >
                        Set
                      </button>
                    </div>
                  </div>
                  <div className="my-1 border-t border-[var(--color-border)]" />
                  <button
                    type="button"
                    onClick={() => {
                      setDraftFollowUp({ set: true, at: null });
                      setEditingDraftFollowUp(false);
                    }}
                    className="flex w-full items-center justify-between px-3 py-1.5 text-left text-[var(--color-muted)] outline-none hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
                  >
                    <span>Off</span>
                    {!effectiveAt ? <span className="font-bold text-[var(--color-brand)]">✓</span> : null}
                  </button>
                  {draftFollowUp ? (
                    <button
                      type="button"
                      onClick={() => {
                        setDraftFollowUp(null);
                        setEditingDraftFollowUp(false);
                      }}
                      className="flex w-full items-center justify-between px-3 py-1.5 text-left font-medium text-[var(--color-brand)] outline-none hover:bg-[var(--color-hover)]"
                    >
                      <span>Reset to Flow</span>
                    </button>
                  ) : null}
                </div>
              ) : null}
              <button
                type="button"
                onClick={() => {
                  setDraftFollowUpInput(toLocalDatetimeInput(effectiveAt));
                  setEditingDraftFollowUp((v) => !v);
                }}
                className="inline-flex h-9 items-center gap-1.5 rounded-full border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 text-[12px] font-medium text-[var(--color-heading)] outline-none transition-colors hover:border-[var(--color-brand)] focus-visible:shadow-[var(--focus-ring)]"
              >
                <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.8" className="h-3.5 w-3.5 shrink-0 text-[var(--color-muted)]">
                  <circle cx="10" cy="10" r="7" />
                  <path d="M10 6v4l2.5 2" />
                </svg>
                <span>Next: {label}</span>
                <span className="text-[10px] text-[var(--color-muted)]">▾</span>
              </button>
            </div>
          );
        })()
      : null;

  /** The recommendation's primary action button (hold-to-confirm barrier in place). */
  const primary = (
    label: string,
    hint: string,
    pendingLabel: string,
    disabled: boolean,
    action: () => Promise<Result>,
    runOptions?: { keepOpen?: boolean; sentMessage?: { channel: WorkflowReplyChannel; text: string } },
  ) => (
    <div className="flex flex-wrap items-center justify-between gap-2">
      <div className="flex items-center gap-1.5">{followUpMenu}</div>
      <div className="flex flex-wrap items-center justify-end gap-2">
        {step === "text" && firstSlot && !focus ? (
          <Button type="button" variant="secondary" className="h-9 px-4" disabled={pending} onClick={() => setFocus(firstSlot)}>
            Other time
          </Button>
        ) : null}
        {askAsmaaToggle}
        <HoldButton
          label={label}
          hint={hint}
          pendingLabel={pendingLabel}
          pending={pending}
          disabled={disabled}
          onConfirm={() => run(action, undefined, runOptions)}
        />
      </div>
    </div>
  );

  const heading =
    asking && (!suggestion || retrying)
      ? "Asmaa is reading…"
      : due && waitUntil
        ? "Waiting for them to finish…"
        : due
          ? "Asmaa is reading…"
          : stage === "booked"
            ? "Estimate booked"
            : stage === "proposal_sent"
              ? "Proposal sent"
              : stage === "job_won"
                ? "Job won"
                : stage === "closed"
              ? "Archived"
              : step === "text"
                ? `Asmaa's next ${replyBy === "email" ? "email" : "text"} · not sent`
                : step === "book"
                  ? "Asmaa recommends booking it"
                  : step === "close"
                    ? "Asmaa says there's nothing to book"
                    : step === "none"
                      ? attention
                        ? "Needs your attention"
                        : "Nothing to send now"
                      : justSent
                        ? justSent === "email"
                          ? "Email sent"
                          : "Text sent"
                        : "No recommendation yet";

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-[var(--color-backdrop)] p-4"
      onMouseDown={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <section
        role="dialog"
        aria-modal="true"
        aria-label={name}
        className="relative grid h-[min(860px,calc(100dvh-2rem))] w-full max-w-[1340px] grid-cols-1 overflow-y-auto rounded-2xl bg-[var(--color-surface)] shadow-[var(--shadow-pop)] lg:grid-cols-[270px_minmax(0,1fr)_400px] lg:overflow-hidden"
      >
        <aside className="order-2 flex min-h-0 flex-col overflow-y-auto border-t border-[var(--color-border)] bg-[var(--color-surface-2)] p-4 lg:order-none lg:border-r lg:border-t-0">
          <div className="flex flex-1 flex-col gap-5">
            <div className="flex flex-col gap-1.5">
              <InlineField
                value={card?.name ?? name}
                placeholder="Customer name"
                label="Name"
                heading
                disabled={!card || pending}
                onSave={(next) => saveContactField({ name: next })}
              />
              <span className="flex flex-wrap items-center gap-2">
                <Tag tone={tag.tone}>{tag.name}</Tag>
                {card?.leadId ? (
                  <Link href={`/deals/${card.leadId}`} className="text-xs font-medium text-[var(--color-brand-strong)] hover:underline">
                    Open deal ↗
                  </Link>
                ) : null}
              </span>
            </div>
            <div>
              {card?.phone ? <Detail label="Phone">{fmtHandle(card.phone)}</Detail> : null}
              {card ? (
                <Detail label="Email">
                  <InlineField
                    value={card.email ?? lead.email ?? ""}
                    placeholder="Add email"
                    label="Email"
                    type="email"
                    disabled={pending}
                    onSave={(next) => saveContactField({ email: next })}
                  />
                </Detail>
              ) : null}
              <Detail label="Address">
                <InlineField
                  value={card?.addressCheck?.status === "ok" && card.addressCheck.formatted ? card.addressCheck.formatted : (card?.address ?? lead.address ?? "")}
                  placeholder="Not yet"
                  label="Address"
                  disabled={!card || pending}
                  onSave={(next) => saveContactField({ address: next })}
                />
                {card?.addressCheck ? <AddressStatus check={card.addressCheck} area={card.settings.area?.name ?? null} /> : null}
              </Detail>
              {lead.request ? (
                <Detail label="Wants">
                  <Clamped key={lead.request} text={lead.request} />
                </Detail>
              ) : null}
              {summary ? <Detail label="Came in">{cameIn(summary)}</Detail> : null}
              {card && card.unanswered > 0 ? (
                <Detail label="Our texts">
                  {card.unanswered} without a reply
                </Detail>
              ) : null}
              {open && card && (card.stage === "maybe" || card.stage === "cold" || card.stage === "warm") ? (() => {
                const pos = describeFlowPosition(flow, card.stage, card.flowNodeId ?? card.suggestion?.flowNodeId);
                return (
                  <Detail label="Flow step">
                    {pos.inFlow ? (
                      <span>
                        {pos.nodeLabel}
                        {pos.nextLabel ? (
                          <span className="text-[var(--color-muted)]"> → {pos.nextLabel}</span>
                        ) : null}
                      </span>
                    ) : (
                      <span className="font-medium text-[var(--color-warn)]">Off flow · no next step</span>
                    )}
                  </Detail>
                );
              })() : null}
              {open && card?.followUpAt ? <Detail label="Follow up">{fmtFollowUp(card.followUpAt)}</Detail> : null}
              {card?.aiOff ? <Detail label="Asmaa">Off for this number ({card.aiOff})</Detail> : null}
            </div>
            {cardLabels.length ? (
              <div>
                <h3 className="mb-1.5 text-xs font-semibold text-[var(--color-muted)]">Labels</h3>
                <ul className="flex flex-col gap-1.5">
                  {cardLabels.map((label) => (
                    <li key={label.key} className="flex flex-col gap-0.5">
                      <LabelTags labels={[label]} defs={labels} />
                      {label.reason ? <span className="text-xs text-[var(--color-muted)]">{label.reason}</span> : null}
                    </li>
                  ))}
                </ul>
              </div>
            ) : null}
            {card?.appointments.length ? (
              <div>
                <h3 className="mb-1.5 text-xs font-semibold text-[var(--color-muted)]">Booked</h3>
                {card.appointments.map((appointment) => (
                  <p key={appointment.startsAt} className="text-[13px] text-[var(--color-heading)]">
                    {fmtDateTime(appointment.startsAt)}
                    {appointment.with ? ` with ${appointment.with}` : ""}
                  </p>
                ))}
              </div>
            ) : null}
            {card ? <History history={card.history} /> : null}
            <div className="sticky -bottom-4 -mx-4 -mb-4 mt-auto flex flex-col gap-2 border-t border-[var(--color-border)] bg-[var(--color-surface)] px-4 py-3">
              {confirming ? (
                <div className="flex flex-col gap-2 text-xs">
                  <span className="leading-4 text-[var(--color-heading)]">{confirming.question}</span>
                  <span className="flex gap-1.5">
                    <Button
                      type="button"
                      variant={confirming.danger ? "danger" : "primary"}
                      className="h-8 flex-1 px-3 text-xs"
                      disabled={pending}
                      onClick={() => run(confirming.action)}
                    >
                      {pending ? <Spinner className="h-3 w-3" /> : null}
                      {confirming.label}
                    </Button>
                    <Button type="button" variant="ghost" className="h-8 px-2.5 text-xs" disabled={pending} onClick={() => setConfirming(null)}>
                      Cancel
                    </Button>
                  </span>
                </div>
              ) : open && stage === "maybe" && card && !card.aiOff ? (
                <>
                  {newLead ? (
                    <CreateLeadDialog
                      cardId={id}
                      initial={newLead}
                      onClose={() => setNewLead(null)}
                      onCreated={() => {
                        setNewLead(null);
                        onDone();
                      }}
                    />
                  ) : null}
                  <div className="flex flex-col gap-1.5">
                    <Button
                      type="button"
                      className="h-9 w-full px-3"
                      disabled={pending}
                      onClick={() => {
                        const handle = card.phone ?? "";
                        const isEmail = handle.includes("@");
                        const known = (value: string | null | undefined) => (value && !/^[+0-9 ()-]+$/.test(value) && !value.includes("@") ? value : "");
                        setNewLead({
                          name: known(lead.name) || known(card.name),
                          phone: (isEmail ? "" : handle) || lead.phone || "",
                          email: card.email || lead.email || (isEmail ? handle : ""),
                          address: card.address || lead.address || "",
                          request: lead.request || "",
                        });
                      }}
                    >
                      Create lead
                    </Button>
                    <span className="flex items-center gap-1.5">
                      <Button
                        type="button"
                        variant="secondary"
                        className="h-9 flex-1 px-3"
                        disabled={pending}
                        onClick={() =>
                          run(() => closeWorkflowCard(id, "dealt_with", null), {
                            message: `Archived ${name}`,
                            onUndo: () => reopenWorkflowCard(id),
                          })
                        }
                      >
                        Archive
                      </Button>
                      {more}
                    </span>
                  </div>
                </>
              ) : (open || stage === "booked") && card ? (
                <span className="flex items-start gap-2">
                  <Button
                    type="button"
                    variant="secondary"
                    className="h-9 flex-1 px-3"
                    disabled={pending}
                    onClick={() =>
                      run(
                        () => closeWorkflowCard(id, step === "close" ? (suggestion?.closeReason ?? "dealt_with") : "dealt_with", null),
                        {
                          message: `Archived ${name}`,
                          onUndo: () => reopenWorkflowCard(id),
                        },
                      )
                    }
                  >
                    Archive lead
                  </Button>
                  {more}
                </span>
              ) : stage === "closed" ? (
                <Button
                  type="button"
                  variant="secondary"
                  className="h-9"
                  disabled={pending}
                  onClick={() =>
                    run(() => reopenWorkflowCard(id), {
                      message: `Unarchived ${name}`,
                    })
                  }
                >
                  Unarchive
                </Button>
              ) : more ? (
                <span className="flex justify-end">{more}</span>
              ) : null}
            </div>
          </div>
        </aside>

        <div className="order-1 flex min-h-0 flex-col lg:order-none">
          <header className="flex items-center gap-3 border-b border-[var(--color-border)] px-5 py-2.5">
            <div role="tablist" aria-label="Show" className="mr-auto flex rounded-md bg-[var(--color-surface-2)] p-0.5 text-xs">
              {(["conversation", "flow"] as const).map((value) => (
                <button
                  key={value}
                  type="button"
                  role="tab"
                  aria-selected={tab === value}
                  onClick={() => setTab(value)}
                  className={cn(
                    "rounded px-2.5 py-1 font-medium",
                    tab === value ? "bg-[var(--color-surface)] text-[var(--color-heading)] shadow-sm" : "text-[var(--color-muted)]",
                  )}
                >
                  {value === "conversation" ? "Conversation" : "History"}
                </button>
              ))}
            </div>
            {canDismiss ? (
              <Button
                type="button"
                variant="secondary"
                className="h-7 shrink-0 gap-1 px-2.5 text-xs"
                disabled={pending || !card}
                onClick={doDismiss}
              >
                <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" className="h-3.5 w-3.5">
                  <path d="M20 6 9 17l-5-5" />
                </svg>
                No reply needed
              </Button>
            ) : null}
            {card && canRemind && !showWaitingBanner && !showReminderBanner ? (
              <ReminderMenu
                timezone={card.timezone}
                reminded={null}
                showUntilMessage={isOpen(stage)}
                disabled={pending}
                onRemind={doRemind}
                onClear={() => run(() => wakeWorkflowCard(id))}
              />
            ) : null}
            <button
              type="button"
              onClick={onClose}
              aria-label="Close"
              className="flex h-7 w-7 shrink-0 items-center justify-center rounded-md text-[var(--color-muted)] outline-none hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)] focus-visible:shadow-[var(--focus-ring)]"
            >
              <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" className="h-4 w-4">
                <path d="M6 6l12 12M18 6 6 18" />
              </svg>
            </button>
          </header>

          {showReminderBanner && card ? (
            <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--color-border)] bg-[var(--color-brand-soft)] px-5 py-2 text-xs text-[var(--color-brand-strong)]">
              <span className="flex items-center gap-1.5 font-medium">
                <Bell className="h-3.5 w-3.5 shrink-0" />
                {card.snoozedUntil ? `Reminder · ${fmtFollowUp(card.snoozedUntil, card.timezone)}` : "Paused · until they message"}
              </span>
              <button
                type="button"
                disabled={pending}
                onClick={() => run(() => wakeWorkflowCard(id))}
                className="font-semibold underline underline-offset-2 outline-none hover:opacity-80 focus-visible:rounded focus-visible:shadow-[var(--focus-ring)] disabled:opacity-50"
              >
                Clear reminder
              </button>
            </div>
          ) : showWaitingBanner && unansweredSince ? (
            <div
              role="status"
              className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--tag-red-border,var(--color-border))] bg-[var(--tag-red-bg)] px-5 py-2"
            >
              <span className="flex items-center gap-2 text-xs font-semibold text-[var(--tag-red-text)]">
                <span className="h-2 w-2 shrink-0 rounded-full bg-[var(--tag-red-text)]" />
                {reminder ? "Reminder" : "Waiting for a reply"} · {fmtRelativeTime(unansweredSince)}
              </span>
              <div className="flex items-center gap-1.5">
                <Button
                  type="button"
                  variant="secondary"
                  className="h-7 gap-1 px-2.5 text-xs"
                  disabled={pending || !card}
                  onClick={doDismiss}
                >
                  <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" className="h-3.5 w-3.5">
                    <path d="M20 6 9 17l-5-5" />
                  </svg>
                  No reply needed
                </Button>
                {card && canRemind ? (
                  <ReminderMenu
                    timezone={card.timezone}
                    reminded={null}
                    showUntilMessage={isOpen(stage)}
                    disabled={pending}
                    onRemind={doRemind}
                    onClear={() => run(() => wakeWorkflowCard(id))}
                  />
                ) : null}
              </div>
            </div>
          ) : null}

          <div className="min-h-40 flex-1 overflow-y-auto px-5 py-4">
            {!card ? (
              <p className="flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
                {error || (
                  <>
                    <Spinner className="h-3.5 w-3.5" /> Loading…
                  </>
                )}
              </p>
            ) : tab === "flow" ? (
              <WorkflowTrail cardId={id} trail={card.trail} defs={labels} />
            ) : (
              <Activity card={card} onReload={reloadCard} />
            )}
          </div>

          <div className="flex flex-col gap-2.5 border-t border-[var(--color-border)] bg-[var(--color-surface-2)] px-5 pb-4 pt-3.5">
            <div className="flex flex-wrap items-center gap-1.5 text-[12.5px] font-semibold text-[var(--color-brand-strong)]">
              <Spark />
              {heading}
              {open && card && !card.aiOff ? (
                <span className="ml-auto flex items-center gap-2.5">
                  {!due && step === "text" && draftOptions.length > 1 ? (
                    <span className="inline-flex items-center gap-1 rounded-full border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-1 py-0.5 text-[11px] font-medium text-[var(--color-heading)]">
                      <button
                        type="button"
                        aria-label="Previous response option"
                        disabled={asking || pending}
                        onClick={() => selectDraftOption(safeOptionIdx - 1)}
                        className="flex h-5 w-5 items-center justify-center rounded-full text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)] disabled:opacity-40"
                      >
                        ‹
                      </button>
                      <span className="px-1 tabular-nums">
                        {safeOptionIdx + 1}/{draftOptions.length}
                        <span className="ml-1 font-normal text-[var(--color-muted)]">· {draftOptions[safeOptionIdx]?.label}</span>
                      </span>
                      <button
                        type="button"
                        aria-label="Next response option"
                        disabled={asking || pending}
                        onClick={() => selectDraftOption(safeOptionIdx + 1)}
                        className="flex h-5 w-5 items-center justify-center rounded-full text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)] disabled:opacity-40"
                      >
                        ›
                      </button>
                    </span>
                  ) : null}
                  {!due && step === "text" ? (
                    <Quiet
                      onClick={() => setEditingDraft(!editingDraft)}
                      disabled={asking || pending}
                    >
                      {editingDraft ? "Done" : "Edit"}
                    </Quiet>
                  ) : null}
                  {due || (step && step !== "none") ? (
                    <Quiet onClick={retry} disabled={asking}>
                      {retrying ? "Reading…" : "Retry"}
                    </Quiet>
                  ) : null}
                </span>
              ) : null}
            </div>

            {!open ? (
              <p className="text-[14px] leading-5 text-[var(--color-heading)]">
                {stage === "proposal_sent" || stage === "job_won"
                  ? `${stage === "job_won" ? "Job won" : "Proposal sent"}. This follows their deal in Sales; Asmaa doesn't read cards here, and their messages show in the panel.`
                  : stage === "booked"
                  ? card?.appointments.length
                    ? `${fmtDateTime(card.appointments[card.appointments.length - 1].startsAt)}. Asmaa doesn't read booked cards; their messages show in the panel.`
                    : "Booked. Asmaa doesn't read booked cards; their messages show in the panel."
                  : "Archived. If they write again within 60 days, it unarchives automatically."}
              </p>
            ) : due && readFailure ? (
              <div className="rounded-lg border border-[var(--tag-red-border,var(--color-border))] bg-[var(--tag-red-bg)] px-3 py-2.5 text-[13px] leading-5 text-[var(--tag-red-text)]">
                <p className="font-semibold">Asmaa couldn&apos;t read it ({fmtTime(readFailure.at)})</p>
                <p className="break-words">{(readFailure.summary ?? "").replace(/^Asmaa couldn't read it:\s*/, "")}</p>
                <p className="mt-1 text-xs">She tries again every 10 minutes. Press Retry to try now.</p>
              </div>
            ) : due ? (
              <p className="text-[13px] text-[var(--color-muted)]">
                {waitUntil
                  ? `Asmaa reads it a minute after their last message, in case they send more (${fmtTime(new Date(waitUntil).toISOString())}).`
                  : "Asmaa is reading what came in. Her recommendation shows here in a moment."}
              </p>
            ) : step === "text" ? (
              <>
                {editingDraft ? (
                  <div className="flex flex-col gap-1.5">
                    <textarea
                      aria-label="Edit draft message"
                      autoFocus
                      rows={4}
                      value={activeTemplate}
                      onChange={(event) => setDraftOverride(event.target.value)}
                      onKeyDown={(event) => {
                        if (event.key === "Escape") {
                          event.stopPropagation();
                          setEditingDraft(false);
                        }
                      }}
                      className="w-full rounded-xl border border-[var(--color-brand)] bg-[var(--color-surface)] px-3.5 py-2.5 text-[14px] leading-6 text-[var(--color-heading)] outline-none focus-visible:shadow-[var(--focus-ring)]"
                    />
                    <div className="flex items-center justify-between gap-2 text-xs text-[var(--color-muted)]">
                      <span>{/\{\{t\d+/.test(template) ? "Keep {{t1}} placeholders to keep clickable time slots." : ""}</span>
                      <span className="flex items-center gap-2">
                        {draftOverride !== null && draftOverride !== template ? (
                          <button
                            type="button"
                            onClick={() => setDraftOverride(null)}
                            className="font-medium text-[var(--color-muted)] hover:text-[var(--color-heading)]"
                          >
                            Reset
                          </button>
                        ) : null}
                        <Button type="button" variant="secondary" className="h-7 px-2.5 text-xs" onClick={() => setEditingDraft(false)}>
                          Done editing
                        </Button>
                      </span>
                    </div>
                  </div>
                ) : (
                  <div
                    className={cn(
                      "ml-auto w-full max-w-[560px] overflow-hidden rounded-2xl border",
                      canChat && chatOpen
                        ? "border-[var(--color-brand)]/60"
                        : "border-[1.5px] border-dashed border-[var(--color-brand)]",
                    )}
                  >
                    <div className="px-3.5 py-2.5 text-[14px] leading-8 text-[var(--color-heading)]">
                      {activeTemplate.split(/(\{\{t\d+(?::(?:day|time))?\}\})/).map((piece, index) => {
                        const match = piece.match(/^\{\{(t\d+)(?::(day|time))?\}\}$/);
                        if (!match) return <span key={index} className="whitespace-pre-line">{piece}</span>;
                        const part = match[1];
                        return (
                          <button
                            key={index}
                            type="button"
                            title={slots[part]?.label}
                            onClick={() => setFocus(focus === part ? null : part)}
                            aria-pressed={focus === part}
                            className={cn(
                              "mx-0.5 inline-flex items-center gap-1 whitespace-nowrap rounded-md border px-1.5 align-baseline text-[13.5px] font-semibold leading-6 outline-none focus-visible:shadow-[var(--focus-ring)]",
                              focus === part
                                ? "border-[var(--color-brand)] bg-[var(--color-brand)] text-[var(--color-brand-ink)]"
                                : "border-transparent bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)] hover:border-[var(--color-brand)]",
                            )}
                          >
                            {slotText(part, match[2]) ?? (match[2] === "day" ? "a day" : "a time")}
                            <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="2.4" className="h-2.5 w-2.5">
                              <path d="M5 8l5 5 5-5" />
                            </svg>
                          </button>
                        );
                      })}
                    </div>
                    {canChat && chatOpen ? (
                      <AskAsmaaPill
                        attached
                        asking={asking}
                        disabled={!card || !open || Boolean(card?.aiOff)}
                        onSend={say}
                      />
                    ) : null}
                  </div>
                )}
                {canEmail && canText ? (
                  <div className="flex items-center justify-end gap-2 text-[12.5px] text-[var(--color-muted)]">
                    Send as
                    <Segmented
                      label="Send as"
                      value={replyBy}
                      onChange={(value) => setChannel(value)}
                      options={[
                        { value: "sms", label: "Text" },
                        { value: "email", label: "Email" },
                      ]}
                    />
                  </div>
                ) : null}
                {canChat && (chat.length > 0 || asking) ? (
                  <AskAsmaaHistory lines={chat} asking={asking} onClear={() => setChat([])} />
                ) : null}
                {editingDraft && canChat && chatOpen ? (
                  <AskAsmaaPill
                    asking={asking}
                    disabled={!card || !open || Boolean(card?.aiOff)}
                    onSend={say}
                  />
                ) : null}
                {primary(
                  "Send",
                  "Hold to send",
                  "Sending…",
                  !text.trim() || chatOpen,
                  () =>
                    approveText(
                      id,
                      text,
                      lead,
                      offeredTimes,
                      // Manual text edit or swapped time counts as changed on her track record.
                      (draftOverride !== null && draftOverride !== template) ||
                        (suggestion?.times ?? []).some((time) => slots[time.id] && slots[time.id].startsAt !== time.startsAt),
                      replyBy,
                      draftFollowUp ?? undefined,
                    ),
                  { keepOpen: true, sentMessage: { channel: replyBy, text: text.trim() } },
                )}
              </>
            ) : step === "book" ? (
              <>
                {bookTime ? (
                  <button
                    type="button"
                    onClick={() => setFocus("book")}
                    className="rounded-xl border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 py-2.5 text-left outline-none focus-visible:shadow-[var(--focus-ring)]"
                  >
                    <span className="flex flex-wrap items-center gap-1.5 text-[14px] font-semibold text-[var(--color-heading)]">
                      <span>
                        {bookTime.label} <span className="font-normal text-[var(--color-muted)]">with {bookTime.person}</span>
                      </span>
                      {bookTime.override ? (
                        <span className="rounded-full bg-[var(--tag-yellow-bg)] px-2 py-0.5 text-[11px] font-medium text-[var(--tag-yellow-text)]">
                          Override
                        </span>
                      ) : null}
                    </span>
                    <span className="block text-[12.5px] text-[var(--color-muted)]">
                      On-site estimate, {card?.settings.minutes ?? 60} min{card?.address ? ` · ${card.address}` : ""} · they get your usual confirmation
                    </span>
                  </button>
                ) : (
                  <p className="text-[13px] text-[var(--color-muted)]">No open times: {(suggestion?.noTimes ?? "none found").toLowerCase()}</p>
                )}
                {needsLead ? (
                  <p className="text-[12.5px] text-[var(--tag-red-text)]">Create the lead first, then book.</p>
                ) : missing.length ? (
                  <p className="text-[12.5px] text-[var(--tag-red-text)]">Before booking we need their {missing.join(", ")}: ask them first.</p>
                ) : null}
                {canChat && (chat.length > 0 || asking) ? (
                  <AskAsmaaHistory lines={chat} asking={asking} onClear={() => setChat([])} />
                ) : null}
                {canChat && chatOpen ? (
                  <AskAsmaaPill
                    asking={asking}
                    disabled={!card || !open || Boolean(card?.aiOff)}
                    onSend={say}
                  />
                ) : null}
                {primary(
                  "Book estimate",
                  "Hold to book",
                  "Booking…",
                  !bookTime || needsLead || missing.length > 0,
                  () => approveBooking(id, bookTime!, lead),
                )}
              </>
            ) : step === "close" ? (
              <>
                <p className="text-[14px] leading-5 text-[var(--color-heading)]">{suggestion?.reason || suggestion?.summary}</p>
                {canChat && (chat.length > 0 || asking) ? (
                  <AskAsmaaHistory lines={chat} asking={asking} onClear={() => setChat([])} />
                ) : null}
                {canChat && chatOpen ? (
                  <AskAsmaaPill
                    asking={asking}
                    disabled={!card || !open || Boolean(card?.aiOff)}
                    onSend={say}
                  />
                ) : null}
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex items-center gap-1.5">{askAsmaaToggle}</div>
                  <Button
                    type="button"
                    variant="secondary"
                    className="h-9 px-4"
                    disabled={pending || asking}
                    onClick={() =>
                      run(() => closeWorkflowCard(id, suggestion?.closeReason ?? "not_interested", null), {
                        message: `Archived ${name}`,
                        onUndo: () => reopenWorkflowCard(id),
                      })
                    }
                  >
                    Archive lead
                  </Button>
                </div>
              </>
            ) : (
              <>
                {step === "none" && (attention || suggestion?.reason || suggestion?.summary) ? (
                  <p className="text-[13.5px] leading-5 text-[var(--color-muted)]">
                    {attention || suggestion?.reason || suggestion?.summary}
                  </p>
                ) : null}
                <div className="flex flex-wrap items-center justify-end gap-2">
                  <Button
                    type="button"
                    variant="secondary"
                    className="h-9 px-4"
                    disabled={!card || pending || asking || Boolean(card?.aiOff)}
                    onClick={step === "none" ? createFollowUp : retry}
                  >
                    Create follow-up
                  </Button>
                </div>
              </>
            )}

            {error && card ? (
              <p role="alert" className="text-[13px] text-[var(--color-bad)]">
                {error}
              </p>
            ) : null}
          </div>
        </div>

        <aside className="order-3 flex min-h-0 flex-col overflow-y-auto border-t border-[var(--color-border)] bg-[var(--color-surface-2)] p-4 lg:order-none lg:border-l lg:border-t-0">
          {focused && card && suggestion ? (
            <TimePanel
              key={`suggestion-${calendarVersion}`}
              cardId={id}
              address={card.address ?? lead.address}
              time={focused}
              suggestion={suggestion}
              draftTimes={offeredTimes}
              minutes={card.settings.minutes}
              timezone={card.timezone}
              people={card.people}
              held={card.held ?? []}
              ownHolds={ownHolds}
              bookingBlocked={
                needsLead
                  ? "Create the lead first, then book."
                  : missing.length
                    ? `Before booking we need their ${missing.join(", ")}: ask them first.`
                    : null
              }
              bookingBusy={pending || asking}
              onUse={pickTime}
              onSelectDraftSlot={(slotId) => setFocus(slotId)}
              onBook={stage !== "closed" ? (pickedTime) => run(() => approveBooking(id, pickedTime, lead)) : undefined}
              onReleased={reloadCard}
              onToast={onToast}
            />
          ) : card ? (
            <CalendarPanel
              key={`${card.id}-${calendarVersion}`}
              cardId={id}
              address={card.address ?? lead.address}
              minutes={card.settings.minutes}
              timezone={card.timezone}
              people={card.people}
              held={card.held ?? []}
              ownHolds={ownHolds}
              hasConnected={card.people.some((person) => person.connected)}
              initialDate={card.appointments.length ? onDay(card.appointments[card.appointments.length - 1].startsAt, card.timezone) : null}
              bookingBlocked={
                needsLead
                  ? "Create the lead first, then book."
                  : missing.length
                    ? `Before booking we need their ${missing.join(", ")}: ask them first.`
                    : null
              }
              bookingBusy={pending || asking}
              onOffer={
                open && !card.aiOff
                  ? (time) => {
                      setChatOpen(true);
                      say(`Offer ${time.label}${time.person ? ` with ${time.person}` : ""} in the text.`);
                    }
                  : undefined
              }
              onBook={stage !== "closed" ? (time) => run(() => approveBooking(id, time, lead)) : undefined}
              onReleased={reloadCard}
              onToast={onToast}
            />
          ) : (
            <p className="flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
              <Spinner className="h-3.5 w-3.5" /> Loading calendar…
            </p>
          )}
        </aside>
      </section>
    </div>
  );
}
