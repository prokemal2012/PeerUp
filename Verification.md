# Current production polish verification

See `Validation/Production-Polish-*` and [Production-Readiness.md](Production-Readiness.md) for the latest builds, native security checks, compact production-container layout results, live API/AI checks and remaining submission blockers. Current screens replace old captures in place. Earlier sections below are historical evidence and may describe controls superseded by this update.

## 2026-10-17 — Eight-character passwords, Google sign-in and custom logout

The authenticated Clerk CLI changed only the current development instance’s `auth_password.min_length` from 15 to 8. A second configuration pull and the public Frontend API confirm the new minimum; all other password settings are unchanged. Google is enabled, and the app uses the pinned ClerkKit OAuth API, its existing URL callback and normal session/profile synchronization. Apple is an explicitly disabled placeholder. No Google account was signed in and no real account was created or reset.

Signup and password reset share eight-character client validation and a visible requirement indicator. Logout now presents a custom translucent backdrop and white card with contextual still Pip art, account details, persistent actions, busy/error states and cancellation. A failed Clerk sign-out keeps the dialog and reports the error instead of dismissing it as success. Normal and accessibility layouts are checked with the production MainView container; reports, screenshots and builds are recorded in Validation/Auth-*.

## 2026-10-17 — Lesson Recap and still Pip artwork

Lesson Recap adds tutor drafts, revision-safe publishing, learner homework checks and follow-up notes to completed bookings. Ten recap tests, seven existing server tests, fifteen social regression tests and eight native HTTP/JSON checks pass. The live backend uses the new source fingerprint at the unchanged stable URL, its recap tables are present, and all three checked private endpoints reject anonymous requests. An online backup preceded migration; existing account and booking counts are preserved.

The final mascot uses the user's unmodified 18-pose sheet. The native asset audit loads every pose and confirms the animation runtime is absent. Rive and its vector rig are removed. Debug and unsigned device Release builds compile. Ten production MainView layout checks pass on a 375×667 iPhone SE, including Accessibility 3 text, editor publishing, the sibling dock and actual content bottoms. Native cache and stable-URL checks also pass. Two focused UI-button tests compiled, but the Xcode test runner could not connect to the simulator Instruments service, so those tap tests did not execute. The successful production layout and native HTTP checks are separate from that limitation. Details are in Validation/Recap-ui-tests.txt.

See Lesson-Recap-and-Pip.md and Validation/Recap-* for details. Screenshots use fixtures; physical-device calls, production email delivery and App Store distribution were not re-tested by this change.

## 2026-10-17 — Stable Cloudflare address

The maintained native app now uses https://peerup-api-7153bbe4.prokemal2012.workers.dev.
Cloudflare's dashboard confirmed the existing account is on Free ($0). A small
streaming Worker forwards to the verified Mac tunnel without moving SQLite,
copying account data or changing Clerk. No billing upgrade was made. Seven
Python helper/security checks, four Worker proxy checks and all nine native
endpoint checks passed. Debug and unsigned iPhone Release builds passed.
A full tunnel restart changed its upstream hostname while retaining the public
URL; health/readiness returned 200 and five private endpoints returned 401.
See Validation/Stable-* and Internet-Access.md. The Mac must remain online;
this fixes the address rather than providing independent cloud hosting or a
global voice/video relay. Physical cellular-device testing remains unavailable.

## 2026-10-16 — Public HTTPS access

With explicit user approval for Cloudflare, the same Clerk-protected Mac backend
is reachable through a running Quick Tunnel. The native project uses that HTTPS
origin, and saved LAN defaults migrate while custom remote settings remain.
SQLite remains the active database on the Mac; no records were moved or reset.
Public liveness/readiness passed, and five private routes rejected anonymous
requests with 401. Three helper tests and nine native HTTPS/configuration checks
passed. Debug and unsigned iPhone Release builds passed. The public URL and
evidence are recorded in Validation/Internet-*; Internet-Access.md explains the
start/stop commands. The Mac must remain online, tunnel hostnames are temporary,
and audio/video media still requires the local network. A physical cellular
iPhone was not available for testing; independent cloud hosting was not created.

## 2026-10-16 — Lightweight app and runtime

The device Release bundle is 31% smaller and the maintained backend dependency
directory is 60% smaller. The unused ClerkKitUI product and optional Google SDK
tree were removed from normal builds. Image preparation uses a serial background
actor, downloads/thumbnails coalesce, cache budgets adapt to constrained devices,
memory warnings trim retained assets, tutor discovery loads on demand and inbox
polls publish only changes. Clerk remains the authentication provider.

The Linux image built and passed 100/100 sample HTTP requests at concurrency 8
under a 128 MiB hard limit and one CPU, with 43.7 MiB peak process RSS. 131 core
tests passed without optional SDKs, 99 PostgreSQL checks passed, and all 10
optional verification checks passed before those dependencies were removed from
the maintained environment. Debug/device Release builds passed. Nine native
cache/image checks and 17 native messaging checks passed through the installed
app. Xcode's XCTest service could not connect; no XCTest runtime pass is claimed.
Eight compact iPhone production MainView geometry/scroll/footer checks passed
at normal and Accessibility 3 text sizes. Current compact captures were replaced
in place. All 43 existing tables matched the pre-update private backup after
restarting the local-network backend. See Performance.md and Validation/Lightweight-*.

## 2026-10-16 — Backend performance and recovery

The maintained backend now uses Uvicorn with bounded admission/execution, reusable
database leases, bulk directory/inbox/session queries, new lookup indexes,
short-lived verified-JWT and permission-checked media caches, compact gzip JSON,
and database-backed AI job leases with heartbeat, bounded recovery and atomic
result publication. SQLite retains FULL write durability. OpenRouter HTTPS
connections are reused and provider outages have a circuit breaker. The native
API contract and requested model remain compatible.

156 SQLite tests and 109 distinct PostgreSQL contract/recovery tests passed.
Three final production-transport checks passed, as did four targeted AI
transport/cache checks after making the HTTP client lazy-loaded for owner CLI
compatibility. The production HTTP load check completed 100/100 requests with
eight clients, about 261 requests/second and 49.5 ms p95 on the development Mac.
The synthetic directory median improved from 59.2 to 6.9 ms and leaderboard from
62.5 to 1.2 ms. These measurements exclude external authentication/model/network
delay and are not a free-host capacity or uptime guarantee.

A consistent private backup was created in the existing backups directory.
Hashes and counts of all 42 pre-update tables matched after the local server
restart. Clerk remains active and both process health and database readiness
passed. No account reset or public cloud deployment occurred. The Docker engine
was unavailable, so the Linux image build remains unverified; pinned deployment
files and a read-only CI workflow are prepared. Live AI availability, global
call relay and hosted long-duration soak/restore testing were not performed.

See Backend-Infrastructure.md and Validation/Backend-infrastructure-results.json
for commands, measurements, evidence and operating limits. No native navigation
or UI files changed in this update.

## 2026-10-15 — Firebase hosting/database only

Clerk retains native email-code verification. Removed Firebase phone screens, mobile Auth/Analytics packages, push registration, phone URL callbacks and analytics settings. Hosting configuration explicitly disables phone verification even with a Firebase Project ID present. Existing database tables, account records and private config are preserved. The Phone provider remains disabled in Console. Public hosting is still pending owner CLI login and Blaze billing; no cloud account migration was performed. Debug simulator and unsigned Release device builds passed, along with 133 backend tests and 12 production MainView layout checks (regular/compact, default/accessibility3 text).

## 2026-10-15 — Clerk email / Firebase project connection

Imported the actual iOS configuration for Firebase project `peerupdevelopment` (bundle `com.peerup.student.demo`) and registered the app callback scheme. Clerk remains the only account provider and directly delivers/verifies email codes in native fields. Deployment now requires only database and OpenRouter secrets; no Resend sender/key or Clerk email webhook is required. No account records were changed. See `Firebase-Setup.md` for verified console status and remaining setup.

# Deeper lessons and Firebase/Resend preparation — October 15, 2026

New course lessons require a versioned teaching structure: three measurable objectives, four to six distinct explanatory sections with recall prompts and answers, at least two worked examples, guided practice, misconception correction, a new-context transfer exercise and a recap. New material targets 20–30 minutes. Short or repetitive output is rejected; known root-level provider aliases are normalized without inventing missing content. Draft quiz choices may reach the independent reviewer, but the final strict validation rejects duplicates or incomplete teaching before anything is saved or delivered. A live synthetic Nemotron check passed with four sections (2,266 explanation characters), two examples and five reviewed questions. Standalone AI lessons also request six to eight full sections and an independent review. Existing saved lessons remain compatible and are not overwritten or re-scored.

Native lesson cards include recall-answer reveals, independent example steps, written transfer practice, video/tutor links and a page-level action footer. The verification screen provides actual Clerk email-code calls and Firebase phone-code fields. Clerk remains the PeerUp identity provider. Firebase phone tokens must pass the Admin SDK's signature/project/revocation checks, show a phone-provider sign-in within ten minutes and contain a valid E.164 number. Server consent, bounded attempts, unique phone ownership, private export and account-deletion cleanup are implemented. Auxiliary Firebase identity deletion uses a durable retry outbox. Missing provider configuration is shown as unavailable, never simulated as success in production.

A raw-body Svix-verified Clerk email.created webhook delivers email through Resend using an event idempotency key. Messages already delivered by Clerk and expired events are skipped. No OTP/email body is stored. Firebase Analytics Core has explicit opt-in, denied ad consent, no advertiser-ID dependency, disabled automatic screen reporting/IDFV, a typed event allowlist and reset on logout/deletion. It does not receive names, account IDs, ages, contact information, course topics, chat text or answers as event parameters.

Cloud Run uses PostgreSQL rather than temporary SQLite; the tested adapter preserves bound queries, ordering, media and write serialization. Firebase Hosting rewrites to that service. Owner-run deployment imports an allowlist of source files, attaches Cloud SQL and Secret Manager, and keeps one CPU-allocated instance for the existing background AI jobs. A one-time migration copies a read-only SQLite snapshot into an empty PostgreSQL destination, checks counts and refuses to overwrite data. No real account migration/reset was performed. The existing local backend was restarted in Clerk mode on the LAN; anonymous verification requests return 401.

Debug/Release simulator builds passed, as did 131 SQLite/backend tests, 117 PostgreSQL regression checks, the isolated migration check, and 28 production-container layout checks on iPhone 16 and compact iPhone SE with normal/accessibility3 text. Native first-viewport and bottom captures were refreshed in place. The scroll probe now correctly includes adjusted navigation insets when identifying short-but-scrollable content. See Validation/Firebase-results.json and Current-Preview.jpg.

Firebase/Resend are not publicly activated: the owner chose to create a new project and must supply its real iOS plist, verified sender and provider secrets, then authenticate their CLI and enable billing. Firebase-Setup.md has the exact commands and account steps. Real email/SMS/APNs/reCAPTCHA, Analytics dashboard delivery, a new cloud container/deployment and physical devices were not tested without those accounts. XCUITest touch execution was not repeated. Current facts above supersede earlier delivery notes. No ZIP or versioned app folder was created.

---

# Icon-only bottom navigation — October 15, 2026

The shared bottom bar now follows the supplied reference: an edge-to-edge white material surface, five evenly spaced near-black SF Symbols, filled active symbols where available and a tiny blue selection dot. Visible captions and colored selection containers are removed. Each button retains its Turkish VoiceOver label, selected trait, 50-point minimum tap height and a large-content-viewer label. Selection feedback respects Reduce Motion; Reduce Transparency uses an opaque system background.

The bar reserves 54 points as a sibling of the production navigation content, with its background extending through the system bottom safe area. Independent tab paths, keyboard hiding and inactive-tab polling guards are preserved. Persistent page actions remain in their page-level bottom insets.

Debug and Release simulator builds passed. All 44 production-container geometry/scroll checks passed across iPhone 16 and iPhone SE (3rd generation), default and accessibility3 text. Coverage includes all five root tabs, cover saving, profile editing, course creation, educator submission, settings and chat. Native screenshots were reviewed. Evidence is in Validation/Dock-results.json. Touch-driven XCUITest execution and physical devices were not rerun for this visual-only change. No account, backend or icon changes were made.

---

# Skeleton loading, cached previews, chat and blur dock — October 15, 2026

The account startup panel is replaced by an actual SwiftUI home skeleton. Skeletons also cover first-load tutor cards, course cards, inbox rows, chat messages and the learning notebook. A single gentle opacity animation drives each skeleton group; it and the refined progress arc pause for inactive tabs/background scenes and respect reduced motion. Determinate bars animate actual progress only.

A returning Clerk user's display name and learning aggregates can appear from a protected local startup cache while the backend verifies and reloads their account. This cache stores only displayName, weeklyGoal, completedSessions, updatedAt, completedPractices and accuracy. It cannot construct an AppData session, grant roles or unlock actions. It is scoped by a hash of backend URL and Clerk identity, expires after 24 hours, keeps at most eight small files, excludes backups and uses iOS file protection. Logout, account deletion, expiry, enrollment-required responses, backend changes and explicit cache clearing discard previews. No messages, email, age, private notes, applications or credentials enter this cache. It is read only after Clerk restores an identity. Existing valid in-memory data stays visible during refresh; eligible cached learning summaries can render before revalidation.

Chats have a compact profile header, full-size call tap targets, day separators, grouped timestamps, quieter incoming bubbles, accurate server-acknowledged send labels, a single input surface and an expandable photo/voice attachment tray. Existing draft preservation, safe retries, history pagination and consent are retained. Inbox rows share one coherent list surface and reuse already loaded conversations while refreshing. Cached conversations remain memory-only, and message/call endpoints still bypass the response cache.

The bottom bar now uses a full-width ultra-thin system material, with an opaque accessibility fallback. Its outer rounded container, outline, shadow and selected-icon container are removed. It remains a layout sibling, reserving space for content and yielding for the keyboard. The camera/voice transport remains local-network and foreground only; this UI revision does not change call connectivity.

Debug and Release simulator builds passed, along with 27 cache checks, 17 native messaging checks and all 85 production-container layout checks (normal and accessibility3 text, iPhone 16 and iPhone SE). Current evidence is recorded in Validation/Loading-results.json. Screenshots are native Debug fixtures in the existing current-screens folder. Live Clerk sign-in and physical calls were not repeated; no real accounts, server configuration or app icon were changed. The existing project is updated in place without a new ZIP.

---

# Custom controls, caching and messaging — October 15, 2026

Shared PeerUp controls now draw forms, sections, switches, steppers, selection sheets, search, calendar/time selection, progress, text-editor surfaces, action buttons, disclosure rows and empty/error states. Settings is rebuilt with custom cards and working account, learning, privacy, messaging, reduced-motion and cache controls. Native text entry, secure fields, navigation, photo selection, sharing and permission prompts retain their iOS behavior. SF system text, blue accents, near-black labels and neutral surfaces are consistent throughout. The supplied app icon and real account records are unchanged.

Read caching is memory-only, bounded to 8 MB/160 entries, scoped by account and server, and invalidated by writes, account changes and explicit clearing. Allowed metadata reads expire after 10–30 seconds and media after five minutes. Pull-to-refresh bypasses cached responses. Concurrent reads share a request. Messaging, calls, AI jobs and exports bypass this cache. Decoded images have a separate bounded cache and avatars are downsampled. Authentication no longer holds the whole app on its loading screen while the tutor directory finishes loading.

DMs have per-conversation sending state, optimistic bubbles, retryable failed messages, navigation-preserved drafts, voice-recording review, older-history pagination, scoped errors and foreground-only polling. New text typed during delivery is preserved. Client message IDs make retries safe after a lost response. The inbox fetches only the latest message per thread while preserving loaded history. Revisions prevent older reads from replacing newer writes. Blocking purges the peer's conversation, draft and media cache. Calls retain the existing local-network, foreground implementation.

Current evidence is in Validation/Custom-results.json: Debug/Release builds, 96 isolated backend regression test invocations, 15 cache/transport checks, 17 native messaging integration checks, and 57 production-container layout checks across iPhone 16 and iPhone SE (3rd generation), regular and accessibility3 text. The native messaging check uses the production APIClient/AppStore/SocialStore and two disposable accounts on a separate temporary database at port 8788. It verifies consent, delivery, retries, polling, failure retention, draft preservation and blocking, then deletes its accounts. It does not use real credentials.

The cache benchmark uses a synthetic URLProtocol with a 40 ms response delay: 20 sequential reads need 20 network calls when explicitly fresh, versus one when cached. This proves request reduction, not physical-device startup speed. Physical camera/microphone calls, live Clerk sign-in and XCUITest touch execution were not re-verified. The earlier Xcode Instruments service limitation still applies. Native layout probes and actual client/server messaging checks passed.

The canonical backend was restarted and checked healthy with Clerk auth and nvidia/nemotron-3.5-lightning:free. It is available on the Mac's local network; this revision does not add a public deployment. Current screenshots are updated in place. No app copy or ZIP was created.

---

# Scroll, actions and ratings - October 15, 2026

This is the current revision in the same PeerUp-Native folder. Debug app/UI-test compilation and Release simulator compilation passed. All 81 backend regression tests passed. Thirty-three native page/state fixtures passed 45 geometry/scroll checks across iPhone 16 and iPhone SE (3rd generation), with normal and accessibility3 text sizes. The checks run inside the production MainView container, move real native scroll views to their content boundary, verify final content and primary-action positions above the dock, and save native screenshots. They use isolated sample data and do not mutate real accounts.

The dock now reserves physical layout space as a sibling of the navigation stacks. Persistent page actions use bottom safe-area insets. Hidden tabs retain paths and stop polling; the dock yields space while typing. Cover selection saves directly, profile editing retains its draft, course creation explains missing requirements, educator submission has a persistent button and visible validation, and photo upload errors are surfaced. Ratings now show an accurate full distribution, filtering/sorting of recent reviews, and completed-session review composition with loading, empty, failure and success states. Rating availability refreshes completed sessions when entering the page. API tests cover ownership, completed-session eligibility, updates without duplicate votes, and aggregates beyond the 30-review display limit.

Native UI touch regression tests were added and compile, but execution could not start because Xcode's Instruments device service failed to connect on both the existing and a fresh simulator. The 45 native geometry checks and screenshot inspection passed; end-to-end taps, hardware keyboard interaction and physical-device behavior are not claimed as tested. See Validation/Layout-results.json and Layout-geometry-results.json for evidence. The currently running local backend was restarted with the updated ratings endpoint and its health check passed.

Current-Preview.jpg and the current screenshots folder's Layout-Preview.jpg show the refreshed screens. No ZIP or new versioned app folder was created. User configuration, databases and the supplied app icon are preserved.

---

# Current project and icon - October 15, 2026

The supplied crow icon is installed in AppIcon.appiconset as an opaque 1024 x 1024 RGB asset. Its original opaque artwork is preserved. Debug and Release simulator builds passed after the final icon change; logs are in Validation/Icon-debug-build.txt and Validation/Icon-release-build.txt. Only PeerUp-Native remains as an Xcode project. Old app folders and delivery archives were removed; private state from retired copies was moved to the existing private backup folder. Active accounts and configuration were preserved. Future changes update this project in place without new ZIPs.

---

Final delivery: Debug and Release simulator builds passed. All 162 current native page/state captures are present. Eighty backend integration checks passed; both isolated live model flows passed. User records and credentials were preserved.

# Guided teaching verification - October 14, 2026

Current results supersede historical sections below. Native Debug and Release builds and the final backend test count are recorded in Validation/Teaching-results.json. The integration suite checks cached lesson generation, ownership, locks, zero-question completion rejection, personal-data exports/deletion, educator consent/expiry/single-use, hidden keys, immutable answers, four-criterion normalization, retries, coordinator overrides and provider deadlines. No real accounts were reset or promoted.

Live isolated OpenRouter samples passed after removing unsupported output settings, splitting course generation into saved roadmaps and smaller lesson jobs, and normalizing equivalent rubric objects without changing scores. The course check produced six roadmap steps and a prepared five-question guided lesson; re-opening returned cached material. The educator check returned a four-criterion positive recommendation and retained pending status for coordinator approval. Test submissions used private temporary databases and were removed. These checks demonstrate the API paths; they do not guarantee AI factual accuracy or free-provider availability.

The new screen gallery includes guided teaching, harder practice, educator demonstration/recommendation, loading and failure states. Screens are isolated fixtures, not evidence of real credential sign-in or physical calls. Every captured page is listed in Screenshot-Inventory.md. The refreshed source archive excludes credentials, account databases and private uploads. Existing user progress remains intact.

No global deployment, App Store submission, payment collection, new live credential/email test, physical two-device media test or comparative performance benchmark is claimed. The backend serves this Mac’s local network. Coordinator approval grants platform tutoring access, not an accredited professional credential.

---

# Seasonal revision verification - October 13, 2026

62 backend checks passed on temporary records. Added next-section ownership, completion prerequisite, repeated extension, preserved unit/badge counts, retry deduplication and the exact asynchronous generation endpoint. All ten banner presets round-trip, and existing custom-photo ownership/privacy tests pass. Native uploaded JPEGs are resized to 1024 pixels maximum, rendered opaque at scale 1 and re-encoded without source metadata. Custom cover drafts remain intact until a replacement is selected.

Ten roadmap themes use cached local artwork. Trail and node coordinates share a single equation, producing a continuous centerline at section seams. Lesson names/actions are native popovers, which dismiss on outside taps; no text is shown beneath nodes. Sections can continue without a fixed count limit, subject to completed practices, daily AI quota and provider availability. New sections do not erase prior completion or awards. Ten profile-cover themes contain no Pip/crow artwork, with native photo upload available as an alternative. No accounts were reset.

The final native screenshot set covers the updated seasonal states and all existing pages. The app's debug preview fixtures remain isolated; they are not live accounts or proof of physical calls. Current release evidence supersedes the historical notes below. Global hosting, real credential/email verification, end-to-end hardware media, physical video playback and comparative performance measurements remain unverified.

## Final seasonal and dock delivery

Debug and Release simulator builds both passed after the final dock/icon refinement. All 147 native page/state captures were refreshed, with current root-tab states captured again after the icon change. Backend integration tests remain 62 passing, and the existing server health endpoint confirms Clerk authentication and configured nvidia/nemotron-3.5-lightning:free AI. The white dock has minimum 58-point button hit areas, explicit labels/VoiceOver selected traits, Reduce Motion support and a reserved safe-area height. Per-tab NavigationStack paths remain intact. Current results are in Validation/Seasonal-results.json; the complete gallery inventory is in Screenshot-Inventory.md.

---

# Current verification - October 13, 2026

Debug and Release simulator builds passed after the crow roadmap/profile refinements. Sixty backend integration checks passed against temporary test databases. The two banner tests cover all preset saves, legacy payload compatibility, invalid-value rollback, uploaded covers and public aggregate privacy. Course tests cover locks, ownership, hidden answer keys, retry/idempotency, export/deletion, awards and the fix preventing failed course practices from receiving completion/certificate credit.

The backend was restarted from this project without resetting user data. It serves the existing Clerk-only API on this Mac’s local network. No global deployment is claimed. The deployment source bundle was refreshed without credentials. Keys and account databases are excluded from the delivery archive.

Only Pip remains. Three new generated images are locally bundled: the six-node shield atlas, ten achievement shields and winding blue landscape. Atlas cells are cropped/cached once. Animations cancel when the scene becomes inactive and respect Reduce Motion. Four selectable banner presets and uploaded covers retain centered image bounds. Profiles show actual server-aggregated course/practice counts; lesson goals, answers, private notes, age, real name and email remain private. Screenshot data is explicitly isolated sample data and never writes to real accounts.

The earlier anonymous OpenRouter sample generation and independent review succeeded with nvidia/nemotron-3.5-lightning:free. Numeric questions additionally receive bounded independent arithmetic checks. This does not certify all AI facts or free-provider availability. Authenticated real-account AI jobs and physical video playback were not exercised in this revision. Real Clerk credential sign-in/email verification, two-device camera/microphone calls and performance benchmarks remain unverified. Calls are foreground and local-network only; there is no Internet relay, CallKit, push or payment collection. Physical installation needs the owner’s Apple signing team; no App Store submission was made.

Historical checks below describe earlier builds; current results above govern this delivery.

---

# Verification

Verified locally on October 10–11, 2026 with Xcode 27 beta and an iPhone 16 / iOS 18.6 simulator.

- Debug and Release native SwiftUI builds succeeded with simulator signing enabled. Release excludes the screenshot and smoke-test fixtures.
- Thirteen HTTP integration tests passed on a temporary SQLite database. Coverage includes authentication and roles; tutor approval and availability synchronization; booking overlap/transactional acceptance/idempotency; completion after scheduled end; plans, private notes, reports, blocks, export and account deletion; rich profiles, image ownership and visibility; earned-only badges; opt-in leaderboard; DM consent, attachments and participant authorization; call acceptance, secret visibility, conflict and end signaling.
- Twenty-eight direct native checks passed against an isolated backend on port 8791: register, Keychain, snapshot decode, profile edit, plan create/duration/step, goal, login and rejected invalid login, discovery ranking/filter/reasons/saved tutor, social-profile decode, photo upload/round trip, rich-profile save, photo badge award, DM request/send/accept, call signaling, account deletion and token removal.
- The smoke check uses the compiled app’s URLSession client, Codable models, native image encoding and Keychain. It does not substitute a web interface for native behavior. Fake accounts were removed after the checks.
- Native screenshot captures cover page types and major state variants. Review data is explicitly injected only with a Debug launch argument and never writes to the real backend. Scrollable pages show their first viewport.

XCTest contract tests are included. On this host, Xcode’s instrumentation could not attach to the installed iOS 18.6 runtime; that XCTest run did not pass or finish. Direct native smoke checks were used instead. Comparative frame-rate, memory and launch-time benchmarks were not measured.

Call signaling and authorization passed the integration checks. Foreground same-local-network voice/video transport compiles, but end-to-end microphone/camera capture and playback on two physical iPhones was not tested. Internet relay, background calling, CallKit and push invitations are not implemented. Do not infer physical media validation from a call screenshot or signaling result.

Physical installation requires the owner’s Apple signing team. Public hosting and App Store submission were not performed. School SSO, email ownership verification, payments, push and a live AI model remain unconfigured. Coordinator approval is a review decision rather than automated identity verification. A school pilot needs its own consent, moderation, hosting and retention configuration.

Use normal signed Simulator builds. On this host, build products belong under `/private/tmp` because file-provider metadata in the Documents folder can interfere with code signing. No claim of exhaustive bug removal is made.

## Clerk integration and backend startup revision

- Official ClerkKit and ClerkKitUI were resolved and compiled in the native app. Publishable-key setup and owner CLI login remain pending; no live Clerk signup, email delivery, callback or authenticated production session was verified.
- Six Clerk backend tests passed with generated RSA keys: session claim/signature checks, wrong algorithm/signature/issuer/expiry/party rejection, active-session requirements, idempotent profile enrollment, coordinator privilege rejection, terms enforcement, disabled local authentication in Clerk mode, and retryable deletion with re-enrollment prevention.
- Thirteen local-mode backend regression tests passed after adding Clerk support. These tests protect existing booking and social behavior; they are not proof of live Clerk authentication.
- Repaired Docker module packaging, added JWT requirements, and improved the executable Mac launcher for existing-server detection and visible startup errors. Docker itself was not run on this host.
- Native system fonts, material tab chrome, dashboard progress ring and onboarding authentication flow were refined. No measured performance benchmark is claimed.

87 native page/state screenshots were captured; key onboarding, dashboard, profile, achievement, message, application and recovery layouts were visually reviewed. The screenshot fixtures never write to the real backend and are excluded from Release.

The crow revision adds private identity round trips, unique-handle reservation/conflict rollback, age and duration validation, public-profile privacy and goal-preference synchronization checks. The native smoke report includes full-name/age, username/learning preferences and goal synchronization.

## Auth-fixed delivery · October 11

The public Clerk key was imported from the owner-configured PeerUp-Native 3 copy. The native SDK loaded the live Clerk environment, and all five direct compiled-app connection checks passed: public configuration, SDK load, backend health, Clerk mode, and identical issuer. This confirms connectivity/configuration, not a completed user signup/sign-in or email verification. Six additional launcher configuration tests passed; six JWT tests and thirteen local-account backend regressions passed. The backend launcher derives its issuer from the native publishable key on a fresh extraction, rejects conflicting environments and detects stale servers using another issuer. Configure Clerk now updates the issuer while preserving other environment settings. Native startup has a bounded loading period and a retry view for connection failures.

LAN revision: native Debug build succeeded, five compiled-app Clerk/LAN connection checks passed, thirteen backend tests and six cloud-start validation tests passed. Both current LAN IP and local hostname health endpoints responded with Clerk mode; anonymous /me returned 401. A separate physical device was not used to test Wi-Fi/firewall reachability. Docker daemon was unavailable; no container build or global deployment was verified. Railway rejected project creation due to an expired trial.

AI revision: Debug/Release builds succeeded, 35 compiled-app checks passed, including live OpenRouter plan/quiz/note generation, hidden answer decoding, server quiz scoring and native PDF creation. Thirteen learning HTTP tests (including inherited regressions), thirteen social/backend regressions and six Clerk checks passed. Only fake test data was sent for live AI verification. Keys remain backend-only and excluded from archives. Certificate and rating authorization, idempotency, privacy and deletion were exercised. The sample certificate is visibly marked; no real user certificate was issued during tests.

Fourteen final learning HTTP checks passed, including read-only sample booking/message rejection. Twelve updated AI page/state screenshots and the native sample PDF were captured and visually reviewed.


## Current Pip delivery — 2026-10-11
Debug and Release simulator builds succeeded with the provided mascot, written quizzes, lesson conversations and new progress view. Nineteen backend integration tests passed. A subsequent live native run passed its first 29 checks but stopped at a quiz reviewer response wrapper; that wrapper handling was corrected. The final requested model is nvidia/nemotron-3.5-lightning:free; the entire live learning flow has not been rerun with that model. Prior 35-check results above apply to the previous build/model, not this final delivery.


## Current interaction fixes — 2026-10-11
Debug and Release builds succeeded. 34 backend/social/learning integration tests passed. Profile cover images use explicit centered viewport bounds. All visible user profiles support chat requests and peer booking. Sample profiles support accepted sample chats and auto-confirmed test bookings, clearly marked as examples. The Debug example account supports local chat and booking without sending unauthorized API calls. AI generation, written grading and lesson replies use background jobs with polling and phase updates rather than a long native HTTP request. Nemotron JSON wrappers are normalized before validation. The backend checks source fingerprints before reusing a listener. A connection diagnostic/address editor is available from account settings and login recovery. The full free-model learning flow has not been reverified in the final build.

## Native Clerk fields — October 11, 2026
Custom SwiftUI email/password sign-in, signup, verification code, password reset and MFA code flows now call ClerkKit directly. No hosted login page is opened for these email/password flows. Profile setup follows an authenticated Clerk session; username input was removed from signup, onboarding and the profile editor. Enrollment ignores a submitted separate username. Production local password fallback is disabled. Debug and Release simulator builds passed; 42 backend tests passed (including eight Clerk security tests). Screenshots use isolated visual fixtures, not completed live logins. Live email delivery, real credential sign-in and MFA have not been exercised with user credentials. Social buttons are not included because providers were not verified. Backend /health responds in Clerk mode over the LAN. The previously reported live Nemotron generation failure is not claimed resolved by this auth update.

## Learning UI and call polish — October 11, 2026
Home, navigation, onboarding, primary actions, progress and tutor-discovery accents were refined. Call layouts now use a full video stage with native AVCaptureVideoPreviewLayer self-preview and a dedicated voice screen. Camera off/on and front/back switching update capture on its serial queue. Camera availability and privacy errors remain explicit. Voice defaults to receiver/Bluetooth rather than speaker; the speaker button changes the actual AVAudioSession output override. Remote camera-off state is sent only to authenticated MCSession participants. Local preview avoids JPEG round-trips through SwiftUI. Call acceptance opens the screen; outgoing calls open on acceptance. Permission dialogs no longer trigger call termination. End is idempotent.
Backend call invitation/acceptance/room-secret/end integration test passed. No backend source changes were needed. Real camera capture, audio routing and two-device media transmission have not been exercised on physical devices in this delivery. Simulator visual fixtures do not imply a live connection. Local-network foreground limits are unchanged.

## Refined Pip experience — October 13, 2026
The interrupted blue/study-tools changes were retained and their native compiler errors were repaired. Backend tests passed: 45 including bookmarks, focus pause/resume, clock capping, ownership, idempotence, export and deletion. Main app navigation now uses native TabView with independent stacks. Intro/onboarding uses five functional profile steps following Clerk authentication, speech bubbles, neutral near-black backgrounds and blue actions. New crow poses are cached once; timed animations cancel when inactive and are replaced by static poses under Reduce Motion. Original assets and all existing user records are preserved. Full physical-device accessibility, hardware media and live credential checks are not claimed.

Final verification: Debug and Release simulator builds passed. Sixteen new native page captures were generated and the welcome, subject/identity onboarding, home, library, active focus and neutral voice-call layouts were visually inspected. Captures are isolated visual fixtures, not proof of a completed real login or connected call.

## Light learning paths delivery - October 13, 2026
Debug and Release simulator builds passed. 57 backend tests passed, covering course ownership, ordering, hidden answers, failed/successful retries, idempotent completion credit, variable question counts, arithmetic correction, rejection of incomplete/unverified reviews, badge awards, export and cascading deletion, alongside existing learning/social/Clerk checks. Live anonymous sample provider responses produced four lessons and twelve questions; review and independent arithmetic checks were inspected. No real Clerk login or account-writing live AI job was performed. Video resource URLs were checked against their publishers; physical-device embedded playback was not exercised. Tutor reservation uses the existing tested booking API; no payment collection was added. All original user records are preserved.
