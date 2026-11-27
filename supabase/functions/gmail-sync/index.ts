import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

// Reads each connected company's Gmail into its conversations. Runs every
// minute from pg_cron with the same bearer secret as send-messages. First the
// mailbox's new mail since the last run (Gmail's history), then a page of the
// first 90-day read until it's done. Storing and matching to customers is
// gmail_store's job; this only fetches and cleans up each email.

type Target = {
  orgId: string;
  email: string;
  clientId: string;
  clientSecret: string;
  refreshToken: string;
  historyId: string | null;
  backfillPage: string | null;
  backfillDone: boolean;
};

type History = {
  history?: { id: string; messagesAdded?: { message: { id: string; labelIds?: string[] } }[] }[];
  historyId?: string;
  nextPageToken?: string;
};

type Header = { name: string; value: string };
type Part = { mimeType?: string; body?: { data?: string; size?: number }; parts?: Part[]; headers?: Header[]; filename?: string };
type GmailMessage = { id: string; threadId: string; labelIds?: string[]; internalDate?: string; payload?: Part };

type Stored = {
  id: string;
  threadId: string;
  messageId: string | null;
  from: string;
  fromName: string | null;
  to: string[];
  cc: string[];
  subject: string | null;
  body: string;
  at: string;
  automated: boolean;
};

const API = "https://gmail.googleapis.com/gmail/v1/users/me";
// Gmail limits how much one mailbox can be read per minute, so each run reads a
// little, paced, and stops early when Gmail says to slow down: the next run
// carries on from there. The first 90-day read takes a while; new mail is
// read first every run so it never waits behind it.
const MAX_FETCH = 40;
const PAUSE_MS = 250;
const PAGE = 20;
// Newsletters and notifications aren't conversations; skipping them up front saves the reading allowance.
const SKIP_LABELS = ["DRAFT", "SPAM", "TRASH", "CHAT", "CATEGORY_PROMOTIONS", "CATEGORY_SOCIAL", "CATEGORY_UPDATES", "CATEGORY_FORUMS"];
const BACKFILL_QUERY =
  "newer_than:90d -in:chats -in:drafts -in:spam -in:trash -category:promotions -category:social -category:updates -category:forums";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const cronSecret = Deno.env.get("MESSAGES_CRON_SECRET");
  if (!supabaseUrl || !serviceRoleKey || !cronSecret) return json({ error: "Missing gmail-sync environment" }, 500);
  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (token !== cronSecret) return json({ error: "Unauthorized" }, 401);

  const supabase = createClient(supabaseUrl, serviceRoleKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await supabase.rpc("gmail_sync_targets");
  if (error) return json({ error: error.message }, 500);
  const results: Record<string, unknown> = {};
  for (const target of (data ?? []) as Target[]) {
    try {
      results[target.orgId] = await syncMailbox(supabase, target);
    } catch (reason) {
      const message = reason instanceof Error ? reason.message : String(reason);
      const revoked = reason instanceof GoogleError && reason.revoked;
      await supabase.rpc("gmail_sync_progress", {
        requested_org: target.orgId,
        requested_history_id: null,
        requested_backfill_page: target.backfillPage,
        requested_backfill_done: target.backfillDone,
        requested_error: revoked ? "Gmail disconnected: connect it again in Settings › Messaging › Gmail." : message,
        requested_revoked: revoked,
      });
      results[target.orgId] = { error: message };
    }
  }
  return json(results);
});

class GoogleError extends Error {
  constructor(message: string, readonly status: number, readonly revoked = false) {
    super(message);
  }
  /** Gmail asking us to slow down: not a failure, the next run carries on. */
  get throttled() {
    return this.status === 429 || (this.status === 403 && /quota|rate ?limit/i.test(this.message));
  }
}

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function syncMailbox(supabase: SupabaseClient, target: Target) {
  const access = await accessToken(target);
  const get = async <T>(path: string): Promise<T> => {
    const response = await fetch(`${API}${path}`, { headers: { Authorization: `Bearer ${access}` } });
    if (!response.ok) {
      const text = await response.text();
      throw new GoogleError(`Gmail ${response.status}: ${text.slice(0, 300)}`, response.status, response.status === 401);
    }
    return (await response.json()) as T;
  };

  // Already stored: no need to read again (a page re-read after a slow-down).
  const stored = async (ids: string[]): Promise<Set<string>> => {
    if (!ids.length) return new Set();
    const { data, error } = await supabase
      .from("conversation_messages")
      .select("provider_message_id")
      .eq("org_id", target.orgId)
      .in("provider_message_id", ids.map((id) => `gmail:${id}`));
    if (error) throw new Error(`Checking emails: ${error.message}`);
    return new Set((data ?? []).map((row: { provider_message_id: string }) => row.provider_message_id.slice(6)));
  };

  let budget = MAX_FETCH;
  let throttled = false;
  const items: Stored[] = [];
  /** Reads these emails in order; false if it had to stop before the end. */
  const read = async (ids: string[]): Promise<boolean> => {
    const have = await stored(ids);
    for (const id of ids) {
      if (have.has(id)) continue;
      if (budget <= 0 || throttled) return false;
      budget -= 1;
      try {
        const item = clean(await get<GmailMessage>(`/messages/${id}?format=full`));
        if (item) items.push(item);
      } catch (reason) {
        if (reason instanceof GoogleError && reason.status === 404) continue; // deleted since
        if (reason instanceof GoogleError && reason.throttled) {
          throttled = true;
          return false;
        }
        throw reason;
      }
      await sleep(PAUSE_MS);
    }
    return true;
  };

  let historyId = target.historyId;
  let backfillPage = target.backfillPage;
  let backfillDone = target.backfillDone;

  try {
    if (!historyId) {
      // Start the cursor before the first read, so nothing falls between them.
      historyId = (await get<{ historyId: string }>("/profile")).historyId;
    } else {
      // New mail since the last run, history entry by entry; the cursor moves past an entry once it's read.
      const start: string = historyId;
      let page: string | undefined;
      try {
        outer: do {
          const history: History = await get<History>(`/history?startHistoryId=${encodeURIComponent(start)}&historyTypes=messageAdded&maxResults=100${page ? `&pageToken=${page}` : ""}`);
          for (const entry of history.history ?? []) {
            const ids = (entry.messagesAdded ?? [])
              .filter((added) => !(added.message.labelIds ?? []).some((label) => SKIP_LABELS.includes(label)))
              .map((added) => added.message.id);
            if (!(await read(ids))) break outer;
            historyId = entry.id;
          }
          page = history.nextPageToken;
          if (!page && history.historyId) historyId = history.historyId;
        } while (page);
      } catch (reason) {
        // The cursor is too old (the sync was off for days): read the 90 days again; what's stored is skipped.
        if (reason instanceof GoogleError && reason.status === 404) {
          historyId = (await get<{ historyId: string }>("/profile")).historyId;
          backfillDone = false;
          backfillPage = null;
        } else {
          throw reason;
        }
      }
    }

    // Then the 90-day read, a page at a time; a page is only passed once all of it is read.
    while (!backfillDone && budget > 0 && !throttled) {
      const list = await get<{ messages?: { id: string }[]; nextPageToken?: string }>(
        `/messages?q=${encodeURIComponent(BACKFILL_QUERY)}&maxResults=${PAGE}${backfillPage ? `&pageToken=${backfillPage}` : ""}`,
      );
      if (!(await read((list.messages ?? []).map((message) => message.id)))) break;
      backfillPage = list.nextPageToken ?? null;
      backfillDone = !list.nextPageToken;
    }
  } catch (reason) {
    if (!(reason instanceof GoogleError && reason.throttled)) throw reason;
    throttled = true;
  }

  let saved = 0;
  for (let index = 0; index < items.length; index += 25) {
    const { data, error } = await supabase.rpc("gmail_store", { requested_org: target.orgId, requested_messages: items.slice(index, index + 25) });
    if (error) throw new Error(`Saving emails: ${error.message}`);
    saved += Number(data ?? 0);
  }
  const { error } = await supabase.rpc("gmail_sync_progress", {
    requested_org: target.orgId,
    requested_history_id: historyId,
    requested_backfill_page: backfillPage,
    requested_backfill_done: backfillDone,
    requested_error: null,
    requested_revoked: false,
  });
  if (error) throw new Error(error.message);
  return { read: items.length, stored: saved, backfillDone, throttled };
}

async function accessToken(target: Target): Promise<string> {
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: target.clientId,
      client_secret: target.clientSecret,
      refresh_token: target.refreshToken,
      grant_type: "refresh_token",
    }),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok || !body.access_token) {
    const code = String(body.error ?? response.status);
    throw new GoogleError(`Google sign-in failed: ${code}`, response.status, code === "invalid_grant" || code === "unauthorized_client");
  }
  return body.access_token as string;
}

/** One email as ServiceFlow stores it, or null for what isn't mail to keep (drafts, chats, spam). */
function clean(message: GmailMessage): Stored | null {
  const labels = message.labelIds ?? [];
  if (labels.some((label) => label === "DRAFT" || label === "SPAM" || label === "TRASH" || label === "CHAT")) return null;
  const headers = new Map((message.payload?.headers ?? []).map((header) => [header.name.toLowerCase(), header.value]));
  const from = addresses(headers.get("from") ?? "")[0];
  if (!from) return null;
  const fromName = (headers.get("from") ?? "").replace(/<[^>]*>/g, "").replace(/"/g, "").trim() || null;
  const automated =
    headers.has("list-unsubscribe") ||
    headers.has("list-id") ||
    /^(bulk|list|junk)$/i.test(headers.get("precedence") ?? "") ||
    (headers.has("auto-submitted") && !/^no$/i.test(headers.get("auto-submitted") ?? "")) ||
    /^(no-?reply|do-?not-?reply|notifications?|notify|mailer-daemon|postmaster|bounces?)[@+.-]/i.test(from) ||
    labels.some((label) => ["CATEGORY_PROMOTIONS", "CATEGORY_SOCIAL", "CATEGORY_UPDATES", "CATEGORY_FORUMS"].includes(label));
  const text = bodyText(message.payload);
  return {
    id: message.id,
    threadId: message.threadId,
    messageId: headers.get("message-id") ?? null,
    from,
    fromName: fromName && fromName !== from ? fromName : null,
    to: addresses(headers.get("to") ?? ""),
    cc: addresses(headers.get("cc") ?? ""),
    subject: headers.get("subject") ?? null,
    body: withoutQuotedReply(text).slice(0, 20000),
    at: new Date(Number(message.internalDate ?? Date.now())).toISOString(),
    automated,
  };
}

function addresses(value: string): string[] {
  return [...value.matchAll(/[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g)].map((match) => match[0].toLowerCase());
}

/** The plain text of an email: its text part, or its HTML part without the markup. */
function bodyText(payload: Part | undefined): string {
  if (!payload) return "";
  const plain = findPart(payload, "text/plain");
  if (plain?.body?.data) return decode(plain.body.data).replace(/\r\n/g, "\n").trim();
  const html = findPart(payload, "text/html");
  if (html?.body?.data) return htmlToText(decode(html.body.data));
  return "";
}

function findPart(part: Part, type: string): Part | null {
  if (part.mimeType === type && part.body?.data && !part.filename) return part;
  for (const child of part.parts ?? []) {
    const found = findPart(child, type);
    if (found) return found;
  }
  return null;
}

function decode(data: string): string {
  const binary = atob(data.replace(/-/g, "+").replace(/_/g, "/"));
  return new TextDecoder().decode(Uint8Array.from(binary, (char) => char.charCodeAt(0)));
}

function htmlToText(html: string): string {
  return html
    .replace(/<(style|script|head)[\s\S]*?<\/\1>/gi, "")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|div|li|tr|h[1-6])>/gi, "\n")
    .replace(/<[^>]+>/g, "")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/[ \t]+\n/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

/** What they wrote, without the earlier emails quoted under it. */
function withoutQuotedReply(text: string): string {
  const lines = text.split("\n");
  const cut = lines.findIndex(
    (line, index) =>
      /^On .{4,200}wrote:\s*$/.test(line.trim()) ||
      (/^On .{4,200}$/.test(line.trim()) && /wrote:\s*$/.test(lines[index + 1]?.trim() ?? "")) ||
      /^-{2,}\s*Original Message\s*-{2,}/i.test(line.trim()) ||
      (/^From:\s/.test(line.trim()) && /^(Sent|Date):\s/.test(lines[index + 1]?.trim() ?? "")) ||
      /^_{10,}$/.test(line.trim()),
  );
  const kept = (cut >= 0 ? lines.slice(0, cut) : lines).filter((line) => !line.startsWith(">"));
  return kept.join("\n").replace(/\n{3,}/g, "\n\n").trim();
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}
