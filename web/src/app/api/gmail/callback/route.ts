import { NextResponse, type NextRequest } from "next/server";
import { requireStaff } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import { READ_SCOPE, SEND_SCOPE, gmailClient, readState, redirectUri, setState, settingsUrl } from "../oauth";

type TokenResponse = { refresh_token?: string; scope?: string; id_token?: string };

/** The mailbox Google signed into; the token came straight from Google over TLS. */
function emailFromIdToken(idToken: string | undefined): string | null {
  try {
    const payload = JSON.parse(Buffer.from(idToken?.split(".")[1] ?? "", "base64url").toString("utf8"));
    return typeof payload.email === "string" ? payload.email : null;
  } catch {
    return null;
  }
}

async function exchangeCode(request: NextRequest, code: string): Promise<TokenResponse | null> {
  const client = await gmailClient();
  if (!client) return null;
  try {
    const response = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        code,
        client_id: client.clientId,
        client_secret: client.clientSecret,
        redirect_uri: redirectUri(request),
        grant_type: "authorization_code",
      }),
      cache: "no-store",
    });
    return response.ok ? ((await response.json()) as TokenResponse) : null;
  } catch {
    return null;
  }
}

/** Google returns here after the manager allows (or refuses) mailbox access. */
export async function GET(request: NextRequest) {
  await requireStaff();
  const params = request.nextUrl.searchParams;
  const expected = readState(request);
  const code = params.get("code");

  async function connect(): Promise<boolean> {
    if (!expected || params.get("state") !== expected || !code) return false;
    const tokens = await exchangeCode(request, code);
    // Both permissions can be unticked on Google's screen; sync and sending need them.
    const granted = tokens?.scope?.split(" ") ?? [];
    if (!tokens?.refresh_token || !granted.includes(READ_SCOPE) || !granted.includes(SEND_SCOPE)) return false;
    const email = emailFromIdToken(tokens.id_token);
    if (!email) return false;
    const supabase = await createClient();
    const { error } = await supabase.rpc("save_gmail_connection", {
      requested_refresh_token: tokens.refresh_token,
      requested_email: email,
    });
    return !error;
  }

  const response = NextResponse.redirect(settingsUrl(request, (await connect()) ? "connected" : "error"));
  setState(request, response, null);
  return response;
}
