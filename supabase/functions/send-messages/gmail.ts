import { loadAttachments, renderHtml } from "./email.ts";

// Customer emails through the company's own Gmail (Settings › Messaging ›
// Gmail): they come from the company's address, sit in its Sent folder, and a
// reply joins the customer's email thread. The gmail-sync function skips the
// Sent copy: it's stored here with provider id gmail:<id>.

export type GmailAccount = { email: string; clientId: string; clientSecret: string; refreshToken: string };
export type GmailThread = { threadId: string | null; messageId: string | null; subject: string | null };

export type GmailMessage = {
  id: string;
  to: string | null;
  companyName: string;
  attachments: { url: string; name: string | null; contentType: string | null }[];
  gmail: GmailAccount;
  thread: GmailThread | null;
};

type Outcome = { status: "sent" | "failed" | "skipped"; error?: string; providerId?: string };

/** Google refused the mailbox's token: the email relay can still send. */
export class GmailSignInError extends Error {}

const tokens = new Map<string, Promise<string>>();

function accessToken(account: GmailAccount): Promise<string> {
  const key = `${account.clientId}:${account.refreshToken.slice(-12)}`;
  if (!tokens.has(key)) {
    tokens.set(
      key,
      (async () => {
        const response = await fetch("https://oauth2.googleapis.com/token", {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded" },
          body: new URLSearchParams({
            client_id: account.clientId,
            client_secret: account.clientSecret,
            refresh_token: account.refreshToken,
            grant_type: "refresh_token",
          }),
        });
        const body = await response.json().catch(() => ({}));
        if (!response.ok || !body.access_token) throw new GmailSignInError(`Gmail sign-in failed: ${body.error ?? response.status}`);
        return body.access_token as string;
      })(),
    );
  }
  const pending = tokens.get(key)!;
  pending.catch(() => tokens.delete(key));
  return pending;
}

const bare = (subject: string | null | undefined) => (subject ?? "").replace(/^((re|fwd?)\s*:\s*)+/i, "").trim().toLowerCase();

/** RFC 2047 for a header that isn't plain ASCII. */
function header(value: string): string {
  // deno-lint-ignore no-control-regex
  return /^[\x20-\x7e]*$/.test(value) ? value : `=?UTF-8?B?${base64(new TextEncoder().encode(value))}?=`;
}

function base64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 8192) binary += String.fromCharCode(...bytes.subarray(i, i + 8192));
  return btoa(binary);
}

/** Base64 in 76-character lines, as MIME wants it. */
function wrapped(bytes: Uint8Array): string {
  return base64(bytes).replace(/.{1,76}/g, "$&\r\n");
}

export async function sendGmail(
  message: GmailMessage,
  subject: string,
  body: string,
  button?: { url: string; label: string },
): Promise<Outcome> {
  if (!message.to) return { status: "skipped", error: "Customer has no email address." };
  const access = await accessToken(message.gmail);

  // A reply on the same subject joins their thread; anything else starts one.
  const thread = message.thread?.threadId && (!subject || bare(subject) === bare(message.thread.subject)) ? message.thread : null;
  const title = subject || (thread?.subject ? `Re: ${thread.subject.replace(/^((re|fwd?)\s*:\s*)+/i, "")}` : message.companyName);

  const encoder = new TextEncoder();
  const mixed = `mixed_${crypto.randomUUID()}`;
  const alternative = `alt_${crypto.randomUUID()}`;
  const fromName = message.companyName.replace(/["\\\r\n]/g, "");
  const lines = [
    `From: ${header(fromName)} <${message.gmail.email}>`,
    `To: ${message.to}`,
    `Subject: ${header(title)}`,
    "MIME-Version: 1.0",
  ];
  if (thread?.messageId) {
    lines.push(`In-Reply-To: ${thread.messageId}`, `References: ${thread.messageId}`);
  }
  const attachments = await loadAttachments(message.attachments ?? []);
  lines.push(`Content-Type: multipart/mixed; boundary="${mixed}"`, "", `--${mixed}`);
  lines.push(`Content-Type: multipart/alternative; boundary="${alternative}"`, "");
  lines.push(`--${alternative}`, "Content-Type: text/plain; charset=UTF-8", "Content-Transfer-Encoding: base64", "", wrapped(encoder.encode(body)));
  lines.push(
    `--${alternative}`,
    "Content-Type: text/html; charset=UTF-8",
    "Content-Transfer-Encoding: base64",
    "",
    wrapped(encoder.encode(renderHtml(message.companyName, body, button))),
  );
  lines.push(`--${alternative}--`);
  for (const file of attachments) {
    const name = file.filename.replace(/["\\\r\n]/g, "");
    lines.push(
      `--${mixed}`,
      `Content-Type: ${file.type}; name="${header(name)}"`,
      `Content-Disposition: attachment; filename="${header(name)}"`,
      "Content-Transfer-Encoding: base64",
      "",
      file.content.replace(/.{1,76}/g, "$&\r\n"),
    );
  }
  lines.push(`--${mixed}--`, "");
  const mime = lines.join("\r\n");

  // Multipart upload: the message as written, plus the thread it joins.
  const related = `rel_${crypto.randomUUID()}`;
  const payload = [
    `--${related}`,
    "Content-Type: application/json; charset=UTF-8",
    "",
    JSON.stringify(thread?.threadId ? { threadId: thread.threadId } : {}),
    `--${related}`,
    "Content-Type: message/rfc822",
    "",
    mime,
    `--${related}--`,
    "",
  ].join("\r\n");
  const response = await fetch("https://gmail.googleapis.com/upload/gmail/v1/users/me/messages/send?uploadType=multipart", {
    method: "POST",
    headers: { Authorization: `Bearer ${access}`, "Content-Type": `multipart/related; boundary=${related}` },
    body: payload,
  });
  const result = await response.json().catch(() => ({}));
  if (response.status === 401) throw new GmailSignInError("Gmail refused the sign-in.");
  if (!response.ok || typeof result?.id !== "string") {
    return { status: "failed", error: `Gmail ${response.status}: ${result?.error?.message ?? "not sent"}` };
  }
  return { status: "sent", providerId: `gmail:${result.id}` };
}
