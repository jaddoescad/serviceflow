import { AsyncLocalStorage } from "node:async_hooks";
import { createClient, type SupabaseClient } from "@supabase/supabase-js";

// Appointment workflows drafting in the background (app/api/workflows/draft):
// no one is signed in, so the drafting code reads and saves with the service
// role, acting for one company. The database lets the service role name the
// company with the x-serviceflow-org header (booking_staff_org). Not a
// "use server" file, so nothing here is callable from the browser.

const system = new AsyncLocalStorage<{ org: string }>();

/** Runs `work` as the background drafter for company `org`. */
export function asSystem<T>(org: string, work: () => Promise<T>): Promise<T> {
  return system.run({ org }, work);
}

/** The company the background drafter is acting for; null for a signed-in request. */
export function systemOrg(): string | null {
  return system.getStore()?.org ?? null;
}

const url = () => process.env.SUPABASE_URL ?? process.env.NEXT_PUBLIC_SUPABASE_URL;

/** The service role, acting for `org` when given. Null until SUPABASE_SERVICE_ROLE_KEY is set. */
export function systemClient(org: string | null = systemOrg()): SupabaseClient | null {
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url() || !key) return null;
  return createClient(url()!, key, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: org ? { "x-serviceflow-org": org } : {} },
  });
}

/** An edge function called as the background drafter (the booking function honours x-serviceflow-org). */
export async function systemEdge<T>(fn: string, body: Record<string, unknown>): Promise<T> {
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  const org = systemOrg();
  if (!key || !org) throw new Error("Background drafting isn't set up");
  const base = process.env.NEXT_PUBLIC_SUPABASE_FUNCTIONS_URL || `${url()}/functions/v1`;
  const response = await fetch(`${base}/${fn}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: key, Authorization: `Bearer ${key}`, "x-serviceflow-org": org },
    body: JSON.stringify(body),
    cache: "no-store",
  });
  const json = (await response.json().catch(() => ({}))) as { error?: string } & T;
  if (!response.ok) throw new Error(json?.error || `${fn} failed (${response.status})`);
  return json as T;
}

// What was said on answered calls, fetched as the background drafter. The quo
// function only takes a manager's session (its service-role check doesn't match
// this key), so the drafter asks Quo itself, with the company's saved key, and
// saves the notes the same way (quo_save_call_notes).

type Dialogue = { content: string; userId: string | null };
type Transcript = { status: string; dialogue: Dialogue[] | null };
type Summary = { status: string; summary: string[] | null; nextSteps: string[] | null };

async function quoNotes<T>(apiKey: string, path: string): Promise<T | null> {
  const response = await fetch(`https://api.quo.com/v1${path}`, {
    headers: { Authorization: apiKey, Accept: "application/json" },
    cache: "no-store",
  }).catch(() => null);
  if (!response || !response.ok) return null;
  const json = (await response.json().catch(() => ({}))) as { data?: T };
  return json.data ?? null;
}

/** A call's summary and transcript ("Us: …" / "Them: …"); null while Quo is still writing them. */
async function callNotes(apiKey: string, callId: string) {
  const id = encodeURIComponent(callId);
  const [transcript, summary] = await Promise.all([
    quoNotes<Transcript>(apiKey, `/call-transcripts/${id}`),
    quoNotes<Summary>(apiKey, `/call-summaries/${id}`),
  ]);
  if (transcript?.status === "in-progress" || summary?.status === "in-progress") return null;
  const lines = (transcript?.dialogue ?? [])
    .filter((line) => line.content?.trim())
    .map((line) => `${line.userId ? "Us" : "Them"}: ${line.content.trim()}`);
  const points = (summary?.summary ?? []).filter(Boolean);
  if (!lines.length && !points.length) return { status: transcript?.status === "failed" ? "failed" : "absent" };
  return {
    status: "completed",
    transcript: lines.length ? lines.join("\n") : null,
    summary: points.length ? points : null,
    nextSteps: (summary?.nextSteps ?? []).filter(Boolean).length ? summary!.nextSteps : null,
  };
}

/** Fetches and keeps up to 5 calls' notes for the company being drafted for; how many were saved. */
export async function systemCallNotes(callIds: string[]): Promise<number> {
  const org = systemOrg();
  const admin = systemClient(null);
  if (!org || !admin || !callIds.length) return 0;
  const { data: connection } = await admin.rpc("quo_connection", { requested_org: org });
  const apiKey = (connection as { apiKey?: string | null } | null)?.apiKey;
  if (!apiKey) return 0;
  let saved = 0;
  for (const callId of callIds.slice(0, 5)) {
    const notes = await callNotes(apiKey, callId).catch(() => null);
    if (!notes) continue;
    const { error } = await admin.rpc("quo_save_call_notes", { requested_org: org, requested_id: callId, requested_notes: notes });
    if (!error) saved++;
  }
  return saved;
}
