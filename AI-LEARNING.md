# PeerUp — AI learning and certificates

The main learning tab is now a short loop: pick one topic → take a guided lesson with Pip → ask questions → write answers or take a multiple-choice quiz → review explanations → return to the learning notebook. Apple semantic colors (system blue, green, orange, teal, label and grouped surfaces), native system fonts, SF Symbols, progress indicators, haptics and Reduce Motion support are used.

## AI

OpenRouter is called only from the authenticated backend. The owner's authorized key from a previous project is configured locally in Backend/.env.local and excluded from all ZIPs. Model: nvidia/nemotron-3.5-lightning:free, configurable with OPENROUTER_MODEL. Lessons, lesson conversations, written grading, plans, quizzes and notes call the real service. See Validation for the current verification outcome.

Only the chosen subject/topic, session length, explicitly entered notes, written answers and lesson questions/context are sent after consent. Account names, ages, email and private messages are not sent. Requests use JSON mode with server-side shape/type/length validation, a 120-second provider timeout with durable background jobs and short client polling, a longer native AI request timeout, and 20 generations per account per UTC day. Failed generations count toward the limit. Saved content can be reopened without another model request. AI can be incorrect; the UI asks users to check sources.

AI lessons have 3–5 short sections, worked examples and check questions. A saved lesson conversation supports up to 12 turns and uses the last eight turns as context. Written quizzes have five open-ended questions, each graded 0–2 with specific feedback and an example solution. Rubrics and sample answers stay on the server until grading; completed results are saved and resubmission returns the original result. Quiz generation has an independent AI content-review pass; this improves consistency but does not guarantee accuracy. AI plans update the saved study plan. Quiz answers are withheld until submission and scored on the server. Resubmitting a quiz returns its original result, so it cannot award another completion. An 80% score passes. Personal notes can also be saved without using AI. Learning items, quiz results and ratings are included in account export and deleted with the account.

## Ratings

Only the student in a completed tutoring booking can rate it, from one to five stars. One rating per booking may be updated; duplicate submissions do not inflate the count. Public tutor cards show the mean and count, with a review page. The submission screen explains that the display name, stars and review become visible.

## Certificates

20 distinct written or multiple-choice practice quizzes passed at 80% or higher unlock one PeerUp learning participation certificate. The server determines eligibility and stores the recipient name, issue date, lesson count and a random verification token. A native PDF can be shared or attached to a CV. The certificate explicitly describes participation; it is not an academic diploma, accredited qualification or independent proficiency exam. Issuing/sharing it exposes the certificate name to people with its random verification link. Account deletion invalidates that link.

Verification endpoint: /certificates/verify/TOKEN. The current backend is hosted on the LAN, so online verification is reachable only there. Global verification requires the pending Railway deployment (account trial expired). A sample PDF is watermarked and does not certify a real user.

## Sample people and test account

Three sample profiles — Ada, Deniz and Ece — are labeled “Örnek”. They support labeled sample chats and automatically confirmed test bookings and have no usable passwords. Run Add Sample Users.command on a new local database to add them. They never award real certificates. The Debug welcome screen also offers “Örnek hesabı keşfet · test” to preview the app with explicit example data. This test entry is excluded from Release; sample database profiles are visible and marked in both configurations.

## Run

On this Mac, the network backend is already configured. Open PeerUp.xcodeproj and run on the same network. After extracting a new copy, run Import AI Key.command to privately reuse the authorized previous-project key, or Configure AI.command to enter a key with hidden input. Start Network Backend.command runs the server; if another compatible server is already running, it is reused. Restart that server after changing its environment.

Official references: [OpenRouter API](https://openrouter.ai/docs/api/reference/overview), [JSON/structured responses](https://openrouter.ai/docs/guides/features/structured-outputs), [Apple color guidance](https://developer.apple.com/design/human-interface-guidelines/color).

## Polish and performance

The progress tab includes attempts, weighted accuracy, subject completion and a seven-day practice chart backed by saved quiz results. Teaching conversations do not create certificate credit. The root dock is attached within the navigation content so scroll containers receive the bottom inset. Written answers dismiss the keyboard interactively and have a keyboard Done button. Long notebook/profile/community lists use lazy stacks; the notebook list API returns compact metadata and fetches full content only when opened. Owner/date SQLite indexes support these lookups. No device benchmark or universal performance claim is made.

## Pip and user reset

Pip now uses the graduation-cap crow illustration supplied by the owner. The active local database was reset on 2026-10-11: one real user and dependent application records were removed; three marked sample profiles remain. A private SQLite backup is saved separately under outputs/PeerUp-Private-Backups and excluded from app archives. Clerk provider identities were not deleted; users re-enter PeerUp onboarding on their next sign-in.


## Current interaction fixes — 2026-10-11
Debug and Release builds succeeded. 34 backend/social/learning integration tests passed. Profile cover images use explicit centered viewport bounds. All visible user profiles support chat requests and peer booking. Sample profiles support accepted sample chats and auto-confirmed test bookings, clearly marked as examples. The Debug example account supports local chat and booking without sending unauthorized API calls. AI generation, written grading and lesson replies use background jobs with polling and phase updates rather than a long native HTTP request. Nemotron JSON wrappers are normalized before validation. The backend checks source fingerprints before reusing a listener. A connection diagnostic/address editor is available from account settings and login recovery. The full free-model learning flow has not been reverified in the final build.
