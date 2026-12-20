# PeerUp stable Internet address

**API URL: https://peerup-api-7153bbe4.prokemal2012.workers.dev**

This address stays the same after restarting the backend or tunnel. Cloudflare
Workers provides the fixed HTTPS entry point and forwards to the current
Cloudflare Quick Tunnel. `Start Internet Backend.command` updates that private
routing configuration automatically after checking the new tunnel. No app
reinstall or new address is needed for ordinary server restarts.

Your Cloudflare dashboard was verified to show **Free, $0, Current plan**. No
payment details, subscription upgrades or paid resources were added. Workers
Free includes 100,000 requests per day across the account, shared with your
other Workers. This proxy uses no KV, D1, R2 or paid compute services. See
[Workers pricing](https://developers.cloudflare.com/workers/platform/pricing/).

The app stores bookings, profiles, messages, uploads and learning progress in
the existing **SQLite database on this Mac**:
`Backend/data/peerup.sqlite`. Clerk handles accounts, passwords and email
verification. The backend also supports PostgreSQL, but PostgreSQL and Firebase
are not the active database in this delivery.

The app now uses the Cloudflare HTTPS proxy you approved. This forwards
requests to the same running backend, with the same
database and Clerk authorization. No accounts or files were migrated or reset.

The current address is recorded in `Deployment/.public-access.json` and in
`PeerUp/Info.plist`. The Xcode project has been updated in place. Rebuild and run
the app once to install this configuration. Existing saved LAN addresses migrate
to the shipped HTTPS endpoint; independently selected HTTPS servers remain.

## Use the app

1. Keep this Mac online with its lid open. The tunnel is running now. The helper
   prevents ordinary idle sleep while it owns the connection; closing the lid,
   disconnecting the Mac or stopping the backend still interrupts access.
2. Open `PeerUp.xcodeproj` and press Command-R to install the updated app.
3. Your iPhone can then use mobile data or another Wi-Fi network for sign-in,
   lessons, AI, booking, profiles and messages.

You can also update an already installed app through **Sunucu bağlantısı** in
settings or the sign-in screen's connection button: paste the public HTTPS
address, test it, then select **Bu adresi kullan**. The app checks that the server
uses the expected Clerk instance before saving it.

## Restart or stop

Double-click `Start Internet Backend.command` when needed. It starts the existing
backend if necessary, verifies Clerk configuration, connects the tunnel, waits
for public health/readiness and anonymous-access checks, then updates the
project's default address. A running tunnel is reused. It does not expose the
database port or require router changes.

Double-click `Stop Internet Access.command` to close the verified tunnel. It
checks the exact executable and loopback origin before signaling it. It does
not reset the database. Closing the tunnel helper with Control-C also stops a
backend that the helper itself started; a pre-existing backend stays running.

The tunnel's internal hostname changes when recreated; the public `workers.dev`
address stays the same. Its routing state is in `Deployment/.stable-access.json`.
The routing file contains account/Worker identifiers and public origins, never
API keys or Clerk credentials. Preserve it when moving the project. The helper
uses the separate `peerup-stable` Wrangler OAuth profile to refresh the route.
If Cloudflare revokes or expires that login, sign in again before restarting;
the helper reports the problem instead of silently switching the app to a
temporary address. `Set Up Stable URL.command` verifies and reactivates the route
for a running tunnel when needed.

If the local tunnel client is missing, reinstall it with:

```sh
python3 Deployment/install_tunnel.py
```

The installer downloads Cloudflare's official macOS release and verifies the
GitHub-published SHA-256 digest. It does not read backend secrets.

## Limits and verification

This is remote access to the Mac, not independent cloud hosting. The Mac remains
the server and must stay online. Cloudflare calls Quick Tunnels a testing and
development feature, gives no uptime guarantee and uses temporary hostnames.
The Worker fixes the address; it does not remove that upstream availability
limit or make the Mac an always-on cloud server. The address remains assigned
while you retain the account, Worker name and account subdomain.
The API uses ordinary HTTP requests, compatible with its lack of SSE support.
See [Cloudflare's Quick Tunnel documentation](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/).

Current audio/video calls use MultipeerConnectivity and local-network discovery;
the HTTPS tunnel does **not** provide a global media relay for calls. Camera,
microphone and local-network permissions continue to apply to that feature.

Public `/health` and `/ready` are reachable, while `/me`, `/people`, `/tutors`,
`/conversations` and coordinator diagnostics reject unauthenticated requests.
The public API fingerprint matches the local backend. `Validation/Internet-*`
records the checks and native build evidence. No live account credentials were
copied into the tunnel configuration. A physical iPhone on cellular data has not
been available for a device test.

The Worker streams bodies, preserves Clerk Authorization and idempotency keys,
disables shared caching and payload logging, rejects arbitrary upstream hosts,
and never follows redirects or retries mutations. Deployment refuses to replace
a Worker without PeerUp's ownership marker. OAuth token output is captured only
in memory with Wrangler's command log disabled. No provider credential is
included in the iOS app.


## October 17 recovery update
The app no longer exposes or edits server addresses. The bundled HTTPS origin is used automatically. The foreground helper now checks public health every 30 seconds; three consecutive failures reconnect the tunnel and repoint the same Worker URL. Intentional stops are not restarted. This improves recovery from expired Quick Tunnels, but does not keep a sleeping or offline Mac available.
