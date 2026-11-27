"use client";

import Link from "next/link";
import { useState, useTransition } from "react";
import { getWorkflowDayMetrics, getWorkflowFlowMetrics } from "@/lib/actions/workflows";
import { dayKey, fmtRelativeTime } from "@/lib/format";
import {
  WORKFLOW_PROMPT_NAMES,
  stageOf,
  type WorkflowDayMetrics,
  type WorkflowFlowMetrics,
} from "@/lib/workflow-types";
import { Spinner, Tag, cn } from "./ui";

const CLOSE_LABELS: Record<string, string> = {
  closed_no_reply: "No reply",
  closed_not_interested: "Not interested",
  closed_outside_area: "Outside area",
  closed_not_a_lead: "Not a lead",
  closed_spam: "Spam",
  closed_dealt_with: "Dealt with",
  closed_other: "Other",
};

const closeLabel = (key: string) => CLOSE_LABELS[key] ?? key.replace(/^closed_/, "").replace(/_/g, " ");

const pct = (part: number, total: number) => (total > 0 ? Math.round((part / total) * 100) : 0);

const fmtMin = (minutes: number | null) => {
  if (minutes === null || !Number.isFinite(minutes)) return "—";
  if (minutes < 1) return "< 1m";
  if (minutes < 60) return `${Math.round(minutes)}m`;
  const h = Math.floor(minutes / 60);
  const m = Math.round(minutes % 60);
  return m ? `${h}h ${m}m` : `${h}h`;
};

const fmtClock = (iso: string, timeZone: string) => {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "—";
  return d.toLocaleTimeString("en-CA", { timeZone, hour: "numeric", minute: "2-digit" });
};

const fmtAppt = (iso: string, timeZone: string) => {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "—";
  const day = d.toLocaleDateString("en-CA", { timeZone, weekday: "short", month: "short", day: "numeric" });
  const time = d.toLocaleTimeString("en-CA", { timeZone, hour: "numeric", minute: "2-digit" });
  return `${day} · ${time}`;
};

const fmtDayHeading = (day: string) => {
  const [y, m, d] = day.split("-").map(Number);
  if (!y || !m || !d) return day;
  return new Date(Date.UTC(y, m - 1, d, 12)).toLocaleDateString("en-US", {
    timeZone: "UTC",
    weekday: "long",
    month: "short",
    day: "numeric",
  });
};

const prevDayKey = (day: string) => {
  const [y, m, d] = day.split("-").map(Number);
  if (!y || !m || !d) return null;
  const prev = new Date(Date.UTC(y, m - 1, d - 1, 12));
  const yy = prev.getUTCFullYear();
  const mm = String(prev.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(prev.getUTCDate()).padStart(2, "0");
  return `${yy}-${mm}-${dd}`;
};

type MetricsRange = "today" | "yesterday" | 7 | 30 | 90;

const RANGE_OPTIONS: { value: MetricsRange; label: string }[] = [
  { value: "today", label: "Today" },
  { value: "yesterday", label: "Yesterday" },
  { value: 7, label: "Last 7d" },
  { value: 30, label: "Last 30d" },
  { value: 90, label: "Last 90d" },
];

function FunnelCard({
  title,
  subtitle,
  dotColor,
  steps,
}: {
  title: string;
  subtitle: string;
  dotColor: string;
  steps: { label: string; count: number; total: number; tone?: "brand" | "good" | "bad" | "warn" | "neutral"; hint?: string }[];
}) {
  const barTone = {
    brand: "bg-[var(--color-brand)]",
    good: "bg-[var(--tag-green-text)]",
    bad: "bg-[var(--tag-red-text)]",
    warn: "bg-[var(--tag-yellow-text)]",
    neutral: "bg-[var(--color-faint)]",
  };
  return (
    <section className="flex flex-col gap-3 rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
      <div className="flex items-baseline justify-between gap-2">
        <div className="flex items-center gap-2">
          <span className="h-2.5 w-2.5 rounded-full" style={{ background: dotColor }} />
          <h3 className="text-sm font-semibold text-[var(--color-heading)]">{title}</h3>
        </div>
        <span className="text-xs text-[var(--color-muted)]">{subtitle}</span>
      </div>
      <div className="space-y-2.5">
        {steps.map((step) => {
          const ratio = pct(step.count, step.total);
          return (
            <div key={step.label} className="space-y-1">
              <div className="flex items-baseline justify-between gap-2 text-xs">
                <span className="font-medium text-[var(--color-heading)]">
                  {step.label}
                  {step.hint ? <span className="ml-1.5 font-normal text-[var(--color-muted)]">· {step.hint}</span> : null}
                </span>
                <span className="shrink-0 tabular-nums text-[var(--color-muted)]">
                  <strong className="font-semibold text-[var(--color-heading)]">{step.count}</strong>
                  {step.total > 0 ? <span className="ml-1 text-[11px]">({ratio}%)</span> : null}
                </span>
              </div>
              <div className="h-2 w-full overflow-hidden rounded-full bg-[var(--color-surface-2)]">
                <div
                  className={cn("h-full rounded-full transition-all", barTone[step.tone ?? "brand"])}
                  style={{ width: `${step.count > 0 ? Math.max(4, ratio) : 0}%` }}
                />
              </div>
            </div>
          );
        })}
      </div>
    </section>
  );
}

function DayMetricsView({ data }: { data: WorkflowDayMetrics }) {
  const { intake, outcomes, sla, activity, closes, bookedItems, formLeadItems, closedItems, live, timezone, isToday } = data;
  const slaTotal = sla.calledWithin5m + sla.missedCallSla;
  const slaPassPct = pct(sla.calledWithin5m, slaTotal);

  const maybeBreakdown = [
    intake.missedCalls ? `${intake.missedCalls} missed call${intake.missedCalls === 1 ? "" : "s"}` : null,
    intake.voicemails ? `${intake.voicemails} voicemail${intake.voicemails === 1 ? "" : "s"}` : null,
    intake.texts ? `${intake.texts} text${intake.texts === 1 ? "" : "s"}` : null,
    intake.calls ? `${intake.calls} call${intake.calls === 1 ? "" : "s"}` : null,
    intake.emails ? `${intake.emails} email${intake.emails === 1 ? "" : "s"}` : null,
  ]
    .filter(Boolean)
    .join(" · ");

  const asmaaBreakdown =
    activity.asmaaSent > 0
      ? [
          activity.asmaaAsWritten ? `${activity.asmaaAsWritten} as written` : null,
          activity.asmaaEdited ? `${activity.asmaaEdited} edited` : null,
          activity.asmaaAuto ? `${activity.asmaaAuto} auto` : null,
        ]
          .filter(Boolean)
          .join(" · ")
      : null;

  const topCloses = closes
    .slice(0, 2)
    .map((c) => `${c.count} ${closeLabel(c.key).toLowerCase()}`)
    .join(" · ");

  const bookedSub =
    outcomes.booked === 0
      ? isToday
        ? "No estimates booked yet"
        : "No estimates booked"
      : outcomes.bookedFromToday > 0 && outcomes.bookedFromEarlier > 0
        ? `${outcomes.bookedFromToday} ${isToday ? "from today" : "same-day"} · ${outcomes.bookedFromEarlier} earlier`
        : outcomes.bookedFromToday > 0
          ? `All from ${isToday ? "today's" : "that day's"} leads`
          : "From earlier leads";

  const waitingSub =
    live.waitingForReply === 0
      ? "All caught up"
      : [
          live.readyToBook ? `${live.readyToBook} ready to book` : null,
          live.needsAttention ? `${live.needsAttention} needs attention` : null,
          live.followUpDue ? `${live.followUpDue} follow-up due` : null,
        ]
          .filter(Boolean)
          .join(" · ") || "Waiting for a reply";

  const breakdownRows: { label: string; count: number; hint?: string | null }[] = [
    { label: "Form leads arrived", count: intake.formLeads },
    { label: "Calls, texts & emails", count: intake.maybe, hint: maybeBreakdown || null },
    { label: "Leads replied", count: outcomes.replied },
    {
      label: "Outbound calls",
      count: activity.outboundCalls,
      hint: activity.outboundCalls > 0 ? `${activity.outboundCallsAnswered} answered` : null,
    },
    {
      label: "Texts & emails sent",
      count: activity.textsSent,
      hint: asmaaBreakdown,
    },
    { label: "Follow-ups sent", count: activity.followUpsSent },
    {
      label: "Estimate times offered",
      count: activity.timesOffered,
      hint: activity.timesOffered > 0 ? (activity.timesOffered === 1 ? "lead" : "leads") : null,
    },
    { label: "Closed", count: outcomes.closed, hint: topCloses || null },
  ];

  const waitingStatusMeta: Record<WorkflowDayMetrics["live"]["waitingCards"][number]["status"], { dot: string; label?: string; tone?: "red" | "purple" | "green" }> = {
    needs_attention: { dot: "bg-[var(--tag-red-text)]", label: "Needs attention", tone: "red" },
    ready_to_book: { dot: "bg-[var(--tag-purple-text)]", label: "Ready to book", tone: "purple" },
    new_lead: { dot: "bg-[var(--tag-green-text)]", label: "New lead", tone: "green" },
    waiting: { dot: "bg-[var(--tag-red-text)]" },
  };

  const totalClosed = closes.reduce((sum, item) => sum + item.count, 0);

  return (
    <>
      {/* Top KPI strip */}
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Came in</p>
          <p className="mt-1 text-2xl font-semibold tabular-nums text-[var(--color-heading)]">{intake.total}</p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">
            {intake.formLeads} form · {intake.maybe} calls &amp; texts
          </p>
        </div>

        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Booked</p>
          <p
            className={cn(
              "mt-1 text-2xl font-semibold tabular-nums",
              outcomes.booked > 0 ? "text-[var(--tag-green-text)]" : "text-[var(--color-heading)]",
            )}
          >
            {outcomes.booked}
          </p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">{bookedSub}</p>
        </div>

        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Called within 5 min</p>
          <p
            className={cn(
              "mt-1 text-2xl font-semibold tabular-nums",
              slaTotal === 0
                ? "text-[var(--color-heading)]"
                : slaPassPct >= 60
                  ? "text-[var(--tag-green-text)]"
                  : slaPassPct >= 30
                    ? "text-[var(--tag-yellow-text)]"
                    : "text-[var(--tag-red-text)]",
            )}
          >
            {slaTotal > 0 ? `${slaPassPct}%` : "—"}
          </p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">
            {slaTotal > 0
              ? `${sla.calledWithin5m} hit · ${sla.missedCallSla} missed · med ${fmtMin(sla.medianFirstCallMin)}`
              : sla.pendingCallSla > 0
                ? `${sla.pendingCallSla} in 5m window`
                : "No form leads"}
          </p>
        </div>

        {isToday ? (
          <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
            <p className="text-xs text-[var(--color-muted)]">Still waiting</p>
            <p
              className={cn(
                "mt-1 text-2xl font-semibold tabular-nums",
                live.waitingForReply > 0 ? "text-[var(--tag-red-text)]" : "text-[var(--tag-green-text)]",
              )}
            >
              {live.waitingForReply}
            </p>
            <p className="mt-0.5 text-xs text-[var(--color-muted)]">{waitingSub}</p>
          </div>
        ) : (
          <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
            <p className="text-xs text-[var(--color-muted)]">Median first text</p>
            <p className="mt-1 text-2xl font-semibold tabular-nums text-[var(--color-heading)]">
              {fmtMin(sla.medianFirstTextMin)}
            </p>
            <p className="mt-0.5 text-xs text-[var(--color-muted)]">
              {sla.gotFirstText} of {sla.formLeads} form leads texted
            </p>
          </div>
        )}
      </div>

      {/* Middle row: Day breakdown + Booked */}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <div className="mb-2 flex items-baseline justify-between gap-2">
            <h3 className="text-sm font-semibold text-[var(--color-heading)]">What happened</h3>
            {isToday && sla.medianFirstTextMin !== null ? (
              <span className="text-xs tabular-nums text-[var(--color-muted)]">
                Med first text {fmtMin(sla.medianFirstTextMin)}
              </span>
            ) : null}
          </div>
          <div className="divide-y divide-[var(--color-border)]">
            {breakdownRows.map((row) => (
              <div key={row.label} className="flex items-baseline justify-between gap-3 py-2 text-xs first:pt-1 last:pb-0">
                <div className="min-w-0">
                  <span className="font-medium text-[var(--color-heading)]">{row.label}</span>
                  {row.hint ? <span className="ml-1.5 text-[var(--color-muted)]">· {row.hint}</span> : null}
                </div>
                <span
                  className={cn(
                    "shrink-0 font-semibold tabular-nums",
                    row.count > 0 ? "text-[var(--color-heading)]" : "text-[var(--color-faint)]",
                  )}
                >
                  {row.count}
                </span>
              </div>
            ))}
          </div>
        </section>

        <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <div className="mb-3 flex items-baseline justify-between gap-2">
            <h3 className="text-sm font-semibold text-[var(--color-heading)]">
              {isToday ? "Booked today" : "Booked"}
            </h3>
            <span className="text-xs tabular-nums text-[var(--color-muted)]">{outcomes.booked}</span>
          </div>
          {bookedItems.length ? (
            <div className="divide-y divide-[var(--color-border)]">
              {bookedItems.map((item) => (
                <Link
                  key={item.cardId}
                  href={`/workflows?card=${item.cardId}`}
                  className="-mx-2 flex items-center justify-between gap-3 rounded-lg px-2 py-2 text-xs transition hover:bg-[var(--color-row-hover)]"
                >
                  <div className="min-w-0">
                    <p className="truncate font-medium text-[var(--color-heading)]">{item.name}</p>
                    <p className="truncate text-[var(--color-muted)]">
                      {item.appointment
                        ? `${fmtAppt(item.appointment.startsAt, timezone)}${item.appointment.with ? ` · ${item.appointment.with}` : ""}`
                        : item.summary || `Booked ${fmtClock(item.bookedAt, timezone)}`}
                    </p>
                  </div>
                  <Tag tone={item.fromToday ? "green" : "gray"}>
                    {item.fromToday ? (isToday ? "Today's lead" : "Same-day lead") : "Earlier lead"}
                  </Tag>
                </Link>
              ))}
            </div>
          ) : (
            <p className="text-xs text-[var(--color-muted)]">
              No estimates booked {isToday ? "yet today" : "that day"}.
            </p>
          )}
        </section>
      </div>

      {/* Bottom row: Form leads 5-min SLA + Still waiting (Today) / Closed (Yesterday) */}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <div className="mb-3 flex items-baseline justify-between gap-2">
            <h3 className="text-sm font-semibold text-[var(--color-heading)]">Form leads</h3>
            <span className="text-xs text-[var(--color-muted)]">5-min call SLA</span>
          </div>
          {formLeadItems.length ? (
            <div className="divide-y divide-[var(--color-border)]">
              {formLeadItems.map((item) => {
                const st = stageOf(item.stage);
                return (
                  <Link
                    key={item.cardId}
                    href={`/workflows?card=${item.cardId}`}
                    className="-mx-2 flex items-center justify-between gap-3 rounded-lg px-2 py-2 text-xs transition hover:bg-[var(--color-row-hover)]"
                  >
                    <div className="min-w-0">
                      <p className="truncate font-medium text-[var(--color-heading)]">{item.name}</p>
                      <p className="truncate text-[var(--color-muted)]">
                        {fmtClock(item.arrivedAt, timezone)}
                        {item.source ? ` · ${item.source}` : ""}
                      </p>
                    </div>
                    <div className="flex shrink-0 items-center gap-1.5">
                      <Tag tone={st.tone}>{st.name}</Tag>
                      {item.slaStatus === "hit" ? (
                        <Tag tone="green">Called {fmtMin(item.callMinutes)}</Tag>
                      ) : item.slaStatus === "pending" ? (
                        <Tag tone="yellow">In 5m window</Tag>
                      ) : (
                        <Tag tone="red">
                          {item.callMinutes !== null ? `Called ${fmtMin(item.callMinutes)}` : "Missed 5m"}
                        </Tag>
                      )}
                    </div>
                  </Link>
                );
              })}
            </div>
          ) : (
            <p className="text-xs text-[var(--color-muted)]">
              No form leads arrived {isToday ? "yet today" : "that day"}.
            </p>
          )}
        </section>

        {isToday ? (
          <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
            <div className="mb-3 flex items-baseline justify-between gap-2">
              <h3 className="text-sm font-semibold text-[var(--color-heading)]">Still waiting now</h3>
              <Link href="/workflows" className="text-xs font-medium text-[var(--color-brand-strong)] hover:underline">
                Open board →
              </Link>
            </div>
            {live.waitingCards.length ? (
              <div className="divide-y divide-[var(--color-border)]">
                {live.waitingCards.map((item) => {
                  const meta = waitingStatusMeta[item.status];
                  const st = stageOf(item.stage);
                  return (
                    <Link
                      key={item.cardId}
                      href={`/workflows?card=${item.cardId}`}
                      className="-mx-2 flex items-center justify-between gap-3 rounded-lg px-2 py-2 text-xs transition hover:bg-[var(--color-row-hover)]"
                    >
                      <div className="flex min-w-0 items-center gap-2">
                        <span className={cn("h-2 w-2 shrink-0 rounded-full", meta.dot)} />
                        <div className="min-w-0">
                          <p className="truncate font-medium text-[var(--color-heading)]">{item.name}</p>
                          <p className="truncate text-[var(--color-muted)]">{st.name}</p>
                        </div>
                      </div>
                      <div className="flex shrink-0 items-center gap-2">
                        {meta.label && meta.tone ? <Tag tone={meta.tone}>{meta.label}</Tag> : null}
                        <span className="tabular-nums text-[var(--color-muted)]">
                          {fmtRelativeTime(item.waitingSince)}
                        </span>
                      </div>
                    </Link>
                  );
                })}
              </div>
            ) : (
              <p className="text-xs text-[var(--tag-green-text)]">
                All caught up — nobody is waiting for a reply.
              </p>
            )}
          </section>
        ) : (
          <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
            <div className="mb-3 flex items-baseline justify-between gap-2">
              <h3 className="text-sm font-semibold text-[var(--color-heading)]">Closed</h3>
              <span className="text-xs tabular-nums text-[var(--color-muted)]">{totalClosed} closed</span>
            </div>
            {closes.length ? (
              <div className="space-y-3">
                <div className="space-y-2">
                  {closes.map((item) => {
                    const ratio = pct(item.count, totalClosed);
                    return (
                      <div key={item.key} className="space-y-1">
                        <div className="flex items-baseline justify-between text-xs">
                          <span className="font-medium text-[var(--color-heading)]">{closeLabel(item.key)}</span>
                          <span className="tabular-nums text-[var(--color-muted)]">
                            <strong className="text-[var(--color-heading)]">{item.count}</strong> ({ratio}%)
                          </span>
                        </div>
                        <div className="h-2 w-full overflow-hidden rounded-full bg-[var(--color-surface-2)]">
                          <div
                            className="h-full rounded-full bg-[var(--color-muted)]/60"
                            style={{ width: `${Math.max(4, ratio)}%` }}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>
                {closedItems.length ? (
                  <div className="divide-y divide-[var(--color-border)] border-t border-[var(--color-border)] pt-2">
                    {closedItems.slice(0, 6).map((item) => (
                      <Link
                        key={item.cardId}
                        href={`/workflows?card=${item.cardId}`}
                        className="-mx-2 flex items-center justify-between gap-3 rounded-lg px-2 py-1.5 text-xs transition hover:bg-[var(--color-row-hover)]"
                      >
                        <span className="truncate font-medium text-[var(--color-heading)]">{item.name}</span>
                        <span className="shrink-0 text-[var(--color-muted)]">{closeLabel(item.closeKey)}</span>
                      </Link>
                    ))}
                  </div>
                ) : null}
              </div>
            ) : (
              <p className="text-xs text-[var(--color-muted)]">No cards closed that day.</p>
            )}
          </section>
        )}
      </div>
    </>
  );
}

function FlowMetricsView({ data, days }: { data: WorkflowFlowMetrics; days: number }) {
  const { totals, cold, maybe, warm, steps, closes } = data;
  const realLeads = totals.realLeads ?? totals.cards;
  const slaTotal = cold.calledWithin5m + cold.missedCallSla;
  const slaPassPct = pct(cold.calledWithin5m, slaTotal);
  const totalClosed = closes.reduce((sum, item) => sum + item.count, 0);

  return (
    <>
      {/* Top KPI strip */}
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Total cards ({days}d)</p>
          <p className="mt-1 text-2xl font-semibold tabular-nums text-[var(--color-heading)]">{totals.cards}</p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">
            {totals.open} open · {totals.booked} booked · {totals.closed} closed
          </p>
        </div>
        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Booked rate</p>
          <p className="mt-1 text-2xl font-semibold tabular-nums text-[var(--tag-green-text)]">
            {realLeads > 0 ? `${pct(totals.booked, realLeads)}%` : "—"}
          </p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">
            {totals.booked} of {realLeads} real lead{realLeads === 1 ? "" : "s"} booked
          </p>
        </div>
        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Called within 5 min</p>
          <p
            className={cn(
              "mt-1 text-2xl font-semibold tabular-nums",
              slaPassPct >= 60 ? "text-[var(--tag-green-text)]" : slaPassPct >= 30 ? "text-[var(--tag-yellow-text)]" : "text-[var(--tag-red-text)]",
            )}
          >
            {slaTotal > 0 ? `${slaPassPct}%` : "—"}
          </p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">
            {cold.calledWithin5m} hit · {cold.missedCallSla} missed
            {cold.calledCount !== undefined
              ? ` · ${cold.calledCount} called (med ${fmtMin(cold.medianFirstCallMin)})`
              : ` · med ${fmtMin(cold.medianFirstCallMin)}`}
          </p>
        </div>
        <div className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <p className="text-xs text-[var(--color-muted)]">Median first text</p>
          <p className="mt-1 text-2xl font-semibold tabular-nums text-[var(--color-heading)]">
            {fmtMin(cold.medianFirstTextMin)}
          </p>
          <p className="mt-0.5 text-xs text-[var(--color-muted)]">
            {cold.gotFirstText} of {cold.entered} form leads texted
          </p>
        </div>
      </div>

      {/* Speed-to-lead proof: Called within 5 min vs Missed 5-min SLA */}
      {slaTotal > 0 ? (
        <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <div className="mb-3 flex flex-wrap items-baseline justify-between gap-2">
            <h3 className="text-sm font-semibold text-[var(--color-heading)]">Does calling within 5 minutes work?</h3>
            <span className="text-xs text-[var(--color-muted)]">Form leads over the last {days} days</span>
          </div>
          <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
            <div className="rounded-xl border border-[var(--tag-green-text)]/30 bg-[var(--tag-green-bg)]/45 p-3.5">
              <div className="flex items-center justify-between text-xs">
                <span className="font-semibold text-[var(--tag-green-text)]">Called within 5 min</span>
                <span className="tabular-nums text-[var(--color-muted)]">{cold.calledWithin5m} leads</span>
              </div>
              <div className="mt-2.5 flex items-baseline gap-6">
                <div>
                  <span className="text-xl font-semibold tabular-nums text-[var(--color-heading)]">
                    {pct(cold.called5mReplied, cold.calledWithin5m)}%
                  </span>
                  <span className="ml-1.5 text-xs text-[var(--color-muted)]">replied ({cold.called5mReplied})</span>
                </div>
                <div>
                  <span className="text-xl font-semibold tabular-nums text-[var(--tag-green-text)]">
                    {pct(cold.called5mBooked, cold.calledWithin5m)}%
                  </span>
                  <span className="ml-1.5 text-xs text-[var(--color-muted)]">booked ({cold.called5mBooked})</span>
                </div>
              </div>
            </div>
            <div className="rounded-xl border border-[var(--tag-red-border)] bg-[var(--tag-red-bg)]/55 p-3.5">
              <div className="flex items-center justify-between text-xs">
                <span className="font-semibold text-[var(--tag-red-text)]">Missed 5-min call SLA</span>
                <span className="tabular-nums text-[var(--color-muted)]">{cold.missedCallSla} leads</span>
              </div>
              <div className="mt-2.5 flex items-baseline gap-6">
                <div>
                  <span className="text-xl font-semibold tabular-nums text-[var(--color-heading)]">
                    {pct(cold.missed5mReplied, cold.missedCallSla)}%
                  </span>
                  <span className="ml-1.5 text-xs text-[var(--color-muted)]">replied ({cold.missed5mReplied})</span>
                </div>
                <div>
                  <span className="text-xl font-semibold tabular-nums text-[var(--color-heading)]">
                    {pct(cold.missed5mBooked, cold.missedCallSla)}%
                  </span>
                  <span className="ml-1.5 text-xs text-[var(--color-muted)]">booked ({cold.missed5mBooked})</span>
                </div>
              </div>
            </div>
          </div>
        </section>
      ) : null}

      {/* 3 Stage Funnels: How far customers get */}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-3">
        <FunnelCard
          title="Cold leads"
          subtitle="Form leads → Booked"
          dotColor="var(--tag-blue-text)"
          steps={[
            { label: "Entered Cold", count: cold.entered, total: cold.entered, tone: "neutral" },
            { label: "Called within 5 min", count: cold.calledWithin5m, total: cold.entered, tone: cold.calledWithin5m > 0 ? "good" : "bad" },
            { label: "First text sent", count: cold.gotFirstText, total: cold.entered, tone: "brand" },
            { label: "Replied (moved to Warm)", count: cold.replied, total: cold.entered, tone: "brand" },
            {
              label: "Needed follow-up",
              count: cold.neededFollowUp,
              total: cold.entered,
              tone: "warn",
              hint: cold.neededFollowUp ? `${pct(cold.repliedAfterFollowUp, cold.neededFollowUp)}% replied after` : undefined,
            },
            { label: "Booked estimate", count: cold.booked, total: cold.entered, tone: "good" },
          ]}
        />

        <FunnelCard
          title="Warm leads"
          subtitle="Replied → Booked"
          dotColor="var(--tag-orange-text)"
          steps={[
            { label: "Reached Warm", count: warm.entered, total: warm.entered, tone: "neutral" },
            { label: "Have street address", count: warm.hasAddress, total: warm.entered, tone: "brand" },
            { label: "Offered estimate time", count: warm.offeredTime, total: warm.entered, tone: "brand" },
            { label: "Booked estimate", count: warm.booked, total: warm.entered, tone: "good" },
            { label: "Still open", count: warm.stillOpen, total: warm.entered, tone: "warn" },
            { label: "Closed without booking", count: warm.closed, total: warm.entered, tone: "bad" },
          ]}
        />

        <FunnelCard
          title="Maybe leads"
          subtitle="Unknown contacts → Booked"
          dotColor="var(--tag-purple-text)"
          steps={[
            { label: "Entered Maybe", count: maybe.entered, total: maybe.entered, tone: "neutral" },
            { label: "Sorted as real lead", count: maybe.sortedLead, total: maybe.entered, tone: "brand" },
            { label: "Clarifying (unclear)", count: maybe.sortedUnclear, total: maybe.entered, tone: "warn" },
            { label: "Created lead (deal)", count: maybe.createdLead, total: maybe.entered, tone: "brand" },
            { label: "Booked estimate", count: maybe.booked, total: maybe.entered, tone: "good" },
            { label: "Closed: Not a lead / spam", count: maybe.closedNotLead, total: maybe.entered, tone: "neutral" },
          ]}
        />
      </div>

      {/* Bottom row: Asmaa draft accuracy by step + Close reasons */}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)]">
        <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <div className="mb-3 flex items-baseline justify-between gap-2">
            <div>
              <h3 className="text-sm font-semibold text-[var(--color-heading)]">Asmaa draft quality by step</h3>
              <p className="text-xs text-[var(--color-muted)]">
                Low &ldquo;As written&rdquo; % means that step&apos;s example messages or prompt need tuning.
              </p>
            </div>
            <Link href="/workflows?tab=flow" className="text-xs font-medium text-[var(--color-brand-strong)] hover:underline">
              Tune in Flow →
            </Link>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[var(--color-border)] text-[11px] font-medium text-[var(--color-muted)]">
                  <th className="pb-2 pr-3">Step</th>
                  <th className="pb-2 px-2 text-right">Drafted</th>
                  <th className="pb-2 px-2 text-right">Sent</th>
                  <th className="pb-2 px-2 text-right">As written</th>
                  <th className="pb-2 px-2 text-right">Edited</th>
                  <th className="pb-2 pl-2 text-right">Auto</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[var(--color-border)]">
                {steps.map((row) => {
                  const acc = pct(row.asWritten, row.sent);
                  const toneCls =
                    row.sent === 0
                      ? "text-[var(--color-faint)]"
                      : acc >= 75
                        ? "text-[var(--tag-green-text)] font-semibold"
                        : acc >= 50
                          ? "text-[var(--tag-yellow-text)] font-semibold"
                          : "text-[var(--tag-red-text)] font-semibold";
                  return (
                    <tr key={row.step}>
                      <td className="py-2.5 pr-3 font-medium text-[var(--color-heading)]">
                        {WORKFLOW_PROMPT_NAMES[row.step]}
                      </td>
                      <td className="py-2.5 px-2 text-right tabular-nums text-[var(--color-muted)]">{row.written}</td>
                      <td className="py-2.5 px-2 text-right tabular-nums text-[var(--color-heading)]">{row.sent}</td>
                      <td className={cn("py-2.5 px-2 text-right tabular-nums", toneCls)}>
                        {row.sent > 0 ? `${acc}%` : "—"}
                      </td>
                      <td className="py-2.5 px-2 text-right tabular-nums text-[var(--color-muted)]">{row.edited}</td>
                      <td className="py-2.5 pl-2 text-right tabular-nums text-[var(--color-muted)]">{row.auto}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </section>

        <section className="rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
          <div className="mb-3 flex items-baseline justify-between gap-2">
            <h3 className="text-sm font-semibold text-[var(--color-heading)]">Why cards closed</h3>
            <span className="text-xs text-[var(--color-muted)]">{totalClosed} closed</span>
          </div>
          {closes.length ? (
            <div className="space-y-2.5">
              {closes.map((item) => {
                const ratio = pct(item.count, totalClosed);
                return (
                  <div key={item.key} className="space-y-1">
                    <div className="flex items-baseline justify-between text-xs">
                      <span className="font-medium text-[var(--color-heading)]">{closeLabel(item.key)}</span>
                      <span className="tabular-nums text-[var(--color-muted)]">
                        <strong className="text-[var(--color-heading)]">{item.count}</strong> ({ratio}%)
                      </span>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-[var(--color-surface-2)]">
                      <div className="h-full rounded-full bg-[var(--color-muted)]/60" style={{ width: `${Math.max(4, ratio)}%` }} />
                    </div>
                  </div>
                );
              })}
            </div>
          ) : (
            <p className="text-xs text-[var(--color-muted)]">No closed cards in the last {days} days.</p>
          )}
        </section>
      </div>
    </>
  );
}

export function WorkflowMetrics({
  initialDay,
  initialFlow = null,
}: {
  initialDay: WorkflowDayMetrics | null;
  initialFlow?: WorkflowFlowMetrics | null;
}) {
  const [range, setRange] = useState<MetricsRange>("today");
  const [dayCache, setDayCache] = useState<Partial<Record<"today" | "yesterday", WorkflowDayMetrics>>>(() =>
    initialDay ? { today: initialDay } : {},
  );
  const [flowCache, setFlowCache] = useState<Partial<Record<7 | 30 | 90, WorkflowFlowMetrics>>>(() =>
    initialFlow && (initialFlow.days === 7 || initialFlow.days === 30 || initialFlow.days === 90)
      ? { [initialFlow.days]: initialFlow }
      : {},
  );
  const [pending, startTransition] = useTransition();

  const selectRange = (next: MetricsRange) => {
    setRange(next);
    startTransition(async () => {
      if (next === "today") {
        const fresh = await getWorkflowDayMetrics();
        if (fresh) setDayCache((prev) => ({ ...prev, today: fresh }));
      } else if (next === "yesterday") {
        const baseDay = dayCache.today?.day ?? dayKey(new Date());
        const yday = prevDayKey(baseDay);
        const fresh = await getWorkflowDayMetrics(yday);
        if (fresh) setDayCache((prev) => ({ ...prev, yesterday: fresh }));
      } else {
        const fresh = await getWorkflowFlowMetrics(next);
        if (fresh) setFlowCache((prev) => ({ ...prev, [next]: fresh }));
      }
    });
  };

  const isDayView = range === "today" || range === "yesterday";
  const activeDay = isDayView ? (dayCache[range] ?? null) : null;
  const activeFlow = !isDayView ? (flowCache[range] ?? null) : null;
  const expectedDay =
    range === "today"
      ? (dayCache.today?.day ?? dayKey(new Date()))
      : range === "yesterday"
        ? prevDayKey(dayCache.today?.day ?? dayKey(new Date()))
        : null;

  return (
    <div className="min-h-0 flex-1 overflow-y-auto px-[var(--gutter)] py-6">
      <div className="mx-auto flex max-w-[1220px] flex-col gap-6">
        {/* Header & time range */}
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-base font-semibold text-[var(--color-heading)]">
              {isDayView ? (range === "today" ? "Today" : "Yesterday") : "Flow performance"}
            </h2>
            <p className="text-xs text-[var(--color-muted)]">
              {isDayView
                ? activeDay
                  ? fmtDayHeading(activeDay.day)
                  : expectedDay
                    ? fmtDayHeading(expectedDay)
                    : "Daily recap"
                : `How leads moved through your flow over the last ${range} days`}
            </p>
          </div>
          <div className="flex items-center gap-2">
            {pending ? <Spinner className="h-3.5 w-3.5 text-[var(--color-muted)]" /> : null}
            <div className="flex rounded-lg border border-[var(--color-border)] bg-[var(--color-surface-2)] p-0.5 text-xs">
              {RANGE_OPTIONS.map((option) => (
                <button
                  key={option.value}
                  type="button"
                  onClick={() => selectRange(option.value)}
                  className={cn(
                    "rounded-md px-2.5 py-1 font-medium transition",
                    range === option.value
                      ? "bg-[var(--color-surface)] text-[var(--color-heading)] shadow-xs"
                      : "text-[var(--color-muted)] hover:text-[var(--color-heading)]",
                  )}
                >
                  {option.label}
                </button>
              ))}
            </div>
          </div>
        </div>

        <div className={cn("flex flex-col gap-6 transition-opacity", pending ? "opacity-65" : "opacity-100")}>
          {isDayView ? (
            activeDay ? (
              <DayMetricsView data={activeDay} />
            ) : (
              <div className="flex flex-1 items-center justify-center py-16 text-sm text-[var(--color-muted)]">
                {pending ? "Loading daily metrics…" : "Daily metrics couldn't load yet."}
              </div>
            )
          ) : activeFlow ? (
            <FlowMetricsView data={activeFlow} days={range} />
          ) : (
            <div className="flex flex-1 items-center justify-center py-16 text-sm text-[var(--color-muted)]">
              {pending ? "Loading flow metrics…" : "Flow metrics couldn't load yet."}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
