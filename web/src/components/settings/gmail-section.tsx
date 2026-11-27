"use client";

import { useEffect, useState, useTransition } from "react";
import { disconnectGmail, saveGmailClient, type GmailSettings } from "@/lib/actions/gmail";
import { Button, Field, Input, StatusText, buttonClassName } from "@/components/ui";
import { SaveStatus, SettingsSection } from "./settings-section";
import { settingsHref } from "@/lib/settings-pages";

const CONNECT_URL = "/api/gmail/connect";

function ago(at: string | null): string | null {
  if (!at) return null;
  const minutes = Math.round((Date.now() - new Date(at).getTime()) / 60000);
  if (minutes < 1) return "just now";
  if (minutes < 60) return `${minutes} min ago`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `${hours} h ago`;
  return new Date(at).toLocaleDateString(undefined, { month: "short", day: "numeric" });
}

/** The company mailbox: emails sent and received there show in Communication, and customer emails go out from it. */
export function GmailSection({
  settings,
  redirectUri,
  result,
}: {
  settings: GmailSettings;
  /** What the Google app's "Authorized redirect URIs" must list. */
  redirectUri: string;
  /** Outcome passed back by the OAuth callback. */
  result: "connected" | "error" | null;
}) {
  const [clientId, setClientId] = useState(settings.clientId ?? "");
  const [clientSecret, setClientSecret] = useState("");
  const [editing, setEditing] = useState(!settings.clientId || !settings.hasSecret);
  const [status, setStatus] = useState<{ error?: string; message?: string }>(
    result === "connected"
      ? { message: "Gmail connected. The last 90 days are coming in now." }
      : result === "error"
        ? { error: "Gmail wasn't connected. Allow both permissions on Google's screen and try again." }
        : {},
  );
  const [pending, startTransition] = useTransition();

  // Drop the one-time ?gmail= flag so a reload doesn't repeat it.
  useEffect(() => {
    if (result) window.history.replaceState(null, "", settingsHref("gmail"));
  }, [result]);

  function save() {
    startTransition(async () => {
      setStatus({});
      const outcome = await saveGmailClient({ clientId, clientSecret });
      if (!outcome.ok) return setStatus({ error: outcome.error ?? "Could not save." });
      setClientSecret("");
      setEditing(false);
      setStatus({ message: "Saved. Now connect the mailbox." });
    });
  }

  function disconnect() {
    startTransition(async () => {
      setStatus({});
      const outcome = await disconnectGmail();
      if (!outcome.ok) setStatus({ error: outcome.error ?? "Could not disconnect." });
    });
  }

  const ready = Boolean(settings.clientId && settings.hasSecret) && !editing;
  const tone = settings.status === "error" ? "bad" : settings.connected ? "good" : "neutral";
  const label = settings.status === "error" ? "Not syncing" : settings.connected ? "Connected" : "Not connected";

  return (
    <SettingsSection
      id="gmail"
      title="Gmail"
      description="Emails sent and received in the company mailbox show in Communication beside texts and calls, on the contact and the deal. Customer emails go out from it too."
      footer={
        <>
          <SaveStatus error={status.error} message={status.message} />
          <div className="ml-auto flex gap-2">
            {editing ? (
              <>
                {settings.clientId && settings.hasSecret ? (
                  <Button variant="ghost" disabled={pending} onClick={() => setEditing(false)}>
                    Cancel
                  </Button>
                ) : null}
                <Button disabled={pending || !clientId.trim()} onClick={save}>
                  Save
                </Button>
              </>
            ) : settings.connected ? (
              <>
                {settings.status === "error" ? (
                  <a href={CONNECT_URL} className={buttonClassName({ variant: "secondary" })}>
                    Reconnect
                  </a>
                ) : null}
                <Button variant="ghost" disabled={pending} onClick={disconnect}>
                  Disconnect
                </Button>
              </>
            ) : ready ? (
              <a href={CONNECT_URL} className={buttonClassName({ variant: "primary" })}>
                Connect Gmail
              </a>
            ) : null}
          </div>
        </>
      }
    >
      {settings.connected ? (
        <div className="space-y-1">
          <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
            <span className="text-[13px] font-medium text-[var(--color-heading)]">{settings.email}</span>
            <StatusText tone={tone}>{label}</StatusText>
          </div>
          {settings.lastError ? <p className="text-[13px] text-[var(--color-bad)]">{settings.lastError}</p> : null}
          <p className="text-[13px] text-[var(--color-muted)]">
            {settings.emails.toLocaleString()} {settings.emails === 1 ? "email" : "emails"} synced
            {settings.backfillDone ? "" : " · bringing in the last 90 days…"}
            {settings.syncedAt ? ` · checked ${ago(settings.syncedAt)}` : ""}
          </p>
        </div>
      ) : null}

      {editing ? (
        <div className="space-y-3">
          <p className="text-[13px] text-[var(--color-muted)]">
            The company&apos;s Google app (Google Cloud › Google Auth Platform › Clients). Its authorized redirect URI
            must be <code className="select-all text-[var(--color-text)]">{redirectUri}</code>.
          </p>
          <Field label="Client ID">
            <Input
              value={clientId}
              onChange={(event) => setClientId(event.target.value)}
              placeholder="…apps.googleusercontent.com"
              autoComplete="off"
              spellCheck={false}
            />
          </Field>
          <Field label="Client secret">
            <Input
              type="password"
              value={clientSecret}
              onChange={(event) => setClientSecret(event.target.value)}
              placeholder={settings.hasSecret ? "Saved. Paste a new one to replace it." : "GOCSPX-…"}
              autoComplete="off"
              spellCheck={false}
            />
          </Field>
        </div>
      ) : !settings.connected ? (
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-[13px] text-[var(--color-muted)]">
          <span>Google app saved. Connect the mailbox customers write to.</span>
          <button type="button" className="underline" onClick={() => setEditing(true)}>
            Change app
          </button>
        </div>
      ) : (
        <button type="button" className="mt-2 text-[13px] text-[var(--color-muted)] underline" onClick={() => setEditing(true)}>
          Change Google app
        </button>
      )}
    </SettingsSection>
  );
}
