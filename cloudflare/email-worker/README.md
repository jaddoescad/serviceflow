# Email relay

This authenticated Worker relays the application's outbound messages through your own Cloudflare Email Sending account. Configure a verified sender in both `EMAIL_FROM` and `allowed_sender_addresses` in `wrangler.jsonc`. The placeholder sender cannot be used for delivery.

Set `EMAIL_RELAY_SECRET` with `wrangler secret put`. Set the same value as `CLOUDFLARE_EMAIL_SECRET` in your Supabase Edge Function secrets, and set `CLOUDFLARE_EMAIL_URL` to this Worker's `/send` URL. Never commit these secrets. Use a test recipient you control when verifying delivery.

`POST /send` takes `companyName`, `to`, `subject`, `text`, `html`, optional `replyTo`, headers and base64 attachments. Authorization is `Bearer <EMAIL_RELAY_SECRET>`. The relay returns the provider message ID and does not retry sends automatically.

Run `node --test test/worker.test.mjs` from this directory. Install the pinned Wrangler from `../project-media-worker` to deploy to your own account.
