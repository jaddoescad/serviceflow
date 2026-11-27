import { NextResponse } from "next/server";
import { processWorkflowEvent, runScheduledCardStep, sortWorkflowConversation } from "@/lib/actions/workflows";
import { asSystem, systemCallNotes, systemClient } from "@/lib/workflow-system";

// Appointment workflows unified 1-minute runner (pg_cron job `workflow-drafts`).
// 1. Pulls pending Quo call transcripts so calls are evaluated with full text.
// 2. Sweeps due Flow waits, expired snoozes, and Google Calendar bookings every 1 min
//    (`workflow_enqueue_due_timers`, replacing the old 10-min & 5-min cron jobs).
// 3. Drains queued `private.workflow_event_queue` events through the single reducer.
// 4. Claims due AI reads (`gemini-decision-1` + slim Gemini writer).

export const maxDuration = 120;
export const dynamic = "force-dynamic";

/** Cards per run: each read is one Decisions pass plus optional writer call. */
const PER_RUN = 3;

export async function POST(request: Request) {
  const secret = process.env.WORKFLOW_CRON_SECRET;
  if (!secret || request.headers.get("authorization") !== `Bearer ${secret}`) {
    return NextResponse.json({ error: "Not allowed" }, { status: 401 });
  }
  const admin = systemClient(null);
  if (!admin) return NextResponse.json({ error: "SUPABASE_SERVICE_ROLE_KEY isn't set" }, { status: 503 });

  // 1. Quo writes a call's notes shortly after it ends: fetch them first.
  const { data: calls } = await admin.rpc("workflow_calls_awaiting_notes", { requested_limit: 10 });
  const byOrg = new Map<string, string[]>();
  for (const call of (calls ?? []) as { org_id: string; call_id: string }[]) {
    byOrg.set(call.org_id, [...(byOrg.get(call.org_id) ?? []), call.call_id]);
  }
  for (const [org, callIds] of byOrg) {
    await asSystem(org, () => systemCallNotes(callIds.slice(0, 5))).catch(() => 0);
  }

  // 2. Sweep due Flow waits, expired snoozes, and calendar bookings every 1 minute.
  const { data: timers } = await admin.rpc("workflow_enqueue_due_timers").then(
    (res) => res,
    () => ({ data: null }),
  );

  // 3. Process any queued events in private.workflow_event_queue via the single reducer.
  const { data: queuedEvents } = await admin.rpc("workflow_claim_events", { requested_limit: 10 }).then(
    (res) => res,
    () => ({ data: null }),
  );
  const eventResults = [];
  for (const ev of (queuedEvents ?? []) as Array<{
    id: string;
    org_id: string;
    card_id: string | null;
    event_type: string;
    payload: Record<string, unknown>;
  }>) {
    if (!ev.card_id) continue;
    const result = await asSystem(ev.org_id, () =>
      processWorkflowEvent({
        eventId: ev.id,
        cardId: ev.card_id!,
        eventType: ev.event_type,
        payload: ev.payload ?? {},
      }),
    ).catch((reason: unknown) => ({
      ok: false,
      error: reason instanceof Error ? reason.message : "event_failed",
    }));
    eventResults.push({ id: ev.id, cardId: ev.card_id, type: ev.event_type, ok: result.ok });
  }

  // 4. Claim and process due card decisions/drafts and conversation sorts.
  const { data, error } = await admin.rpc("workflow_claim_reads", { requested_limit: PER_RUN });
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  const claimed = (data ?? []) as { kind: "card" | "sort"; id: string; org_id: string }[];

  const results = [];
  for (const item of claimed) {
    const result = await asSystem(item.org_id, () => (item.kind === "sort" ? sortWorkflowConversation(item.id) : runScheduledCardStep(item.id))).catch(
      (reason: unknown) => ({ ok: false, error: reason instanceof Error ? reason.message : "failed" }),
    );
    // A read that failed shows on the card's trail and in Asmaa's health check.
    if (!result.ok && item.kind === "card") {
      await admin.rpc("workflow_read_failed", { requested_card: item.id, requested_error: result.error ?? "failed" }).then(
        () => null,
        () => null,
      );
    }
    results.push({ kind: item.kind, id: item.id, ok: result.ok, ...(result.ok ? {} : { error: result.error }) });
  }
  return NextResponse.json({ timers: timers ?? null, events: eventResults, read: results });
}
