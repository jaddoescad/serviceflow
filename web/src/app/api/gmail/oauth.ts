import type { NextRequest, NextResponse } from "next/server";
import { getHomeOrgId } from "@/lib/auth";
import { settingsHref } from "@/lib/settings-pages";
import { systemClient } from "@/lib/workflow-system";

// Shared by the connect and callback routes. The company connects one mailbox
// (e.g. info@) through its own Google app, whose client ID and secret a manager
// saves in Settings. The refresh token is stored by save_gmail_connection and
// the gmail-sync function uses it to read and send mail.

export const READ_SCOPE = "https://www.googleapis.com/auth/gmail.readonly";
export const SEND_SCOPE = "https://www.googleapis.com/auth/gmail.send";

const STATE_COOKIE = "sf_gmail_state";
const COOKIE_PATH = "/api/gmail";

/** The company's Google app. The secret is read with the service role, server side only. */
export async function gmailClient(): Promise<{ clientId: string; clientSecret: string } | null> {
  const org = await getHomeOrgId();
  const system = org ? systemClient(org) : null;
  if (!org || !system) return null;
  const { data, error } = await system.rpc("gmail_oauth_client", { requested_org: org });
  if (error || !data?.clientId || !data?.clientSecret) return null;
  return { clientId: data.clientId as string, clientSecret: data.clientSecret as string };
}

/** Must match on the authorization request, the code exchange and the Google app's redirect URIs. */
export function redirectUri(request: NextRequest): string {
  return `${request.nextUrl.origin}/api/gmail/callback`;
}

/** Back to the Gmail section of Settings with the outcome. */
export function settingsUrl(request: NextRequest, outcome: "connected" | "error"): URL {
  const [path, hash] = settingsHref("gmail").split("#");
  return new URL(`${path}?gmail=${outcome}${hash ? `#${hash}` : ""}`, request.nextUrl.origin);
}

export function readState(request: NextRequest): string | undefined {
  return request.cookies.get(STATE_COOKIE)?.value;
}

export function setState(request: NextRequest, response: NextResponse, state: string | null) {
  response.cookies.set(STATE_COOKIE, state ?? "", {
    httpOnly: true,
    sameSite: "lax",
    secure: request.nextUrl.protocol === "https:",
    path: COOKIE_PATH,
    maxAge: state ? 600 : 0,
  });
}
