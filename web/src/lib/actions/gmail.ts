"use server";

import { staffRead, staffWrite } from "./rpc";

/** The company's Gmail mailbox: the Google app it connects through and the sync's state. Managers only. */
export type GmailSettings = {
  clientId: string | null;
  hasSecret: boolean;
  email: string | null;
  connected: boolean;
  status: "setup" | "connected" | "error";
  lastError: string | null;
  connectedAt: string | null;
  syncedAt: string | null;
  /** The last 90 days have been brought in. */
  backfillDone: boolean;
  /** Emails synced from Gmail so far. */
  emails: number;
};

export async function getGmailSettings(): Promise<GmailSettings> {
  return staffRead<GmailSettings>("get_gmail_settings");
}

/** Saves the Google app's client ID and secret. A blank secret keeps the saved one. */
export async function saveGmailClient(input: { clientId: string; clientSecret: string }) {
  return staffWrite(
    "save_gmail_client",
    { requested_client_id: input.clientId, requested_client_secret: input.clientSecret || null },
    ["/settings"],
  );
}

/** Stops syncing; emails already synced stay. */
export async function disconnectGmail() {
  return staffWrite("disconnect_gmail", {}, ["/settings"]);
}
