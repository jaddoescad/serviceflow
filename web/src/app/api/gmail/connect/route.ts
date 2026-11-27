import { randomBytes } from "node:crypto";
import { NextResponse, type NextRequest } from "next/server";
import { requireStaff } from "@/lib/auth";
import { READ_SCOPE, SEND_SCOPE, gmailClient, redirectUri, setState, settingsUrl } from "../oauth";

/** Sends a manager to Google to let ServiceFlow read and send the company mailbox. */
export async function GET(request: NextRequest) {
  await requireStaff();
  const client = await gmailClient();
  if (!client) return NextResponse.redirect(settingsUrl(request, "error"));

  const state = randomBytes(32).toString("base64url");
  const google = new URL("https://accounts.google.com/o/oauth2/v2/auth");
  google.search = new URLSearchParams({
    client_id: client.clientId,
    redirect_uri: redirectUri(request),
    response_type: "code",
    scope: `openid email ${READ_SCOPE} ${SEND_SCOPE}`,
    access_type: "offline",
    prompt: "consent select_account",
    state,
  }).toString();

  const response = NextResponse.redirect(google);
  setState(request, response, state);
  return response;
}
