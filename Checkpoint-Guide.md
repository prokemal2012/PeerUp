# Learning checkpoints and special levels

Updated 26 October 2026 in the existing native project and backend.

Each course unit has optional special levels and a completion summary:

1. **Hatırlama molası** — opens after the first half of the unit's lessons are passed. Up to six interleaved questions revisit those concepts.
2. **Ustalık sınaması** — opens after all lessons in the unit are passed. Up to twelve questions mix the unit's concepts.
3. **Bilgi sandığı** — opens the saved lesson takeaways and links back to each completed lesson.
4. **Bölüm finali** — opens after the unit's real lessons are complete. Shows the lesson count, planned content duration and takeaways, with a way back to the road or to create a new topic.

The question count depends on available distinct questions in the unit. These levels reuse already verified course questions and their explanations, so opening a checkpoint does not call the AI provider. Option order is rotated deterministically. A revision hash protects against submitting answers for changed content.

The active road contains unfinished lessons only. The nearest lesson is largest; future lessons recede up the authored road centerline. Completing a lesson removes its node, brings the next lesson forward and enlarges it. The saved lesson and result stay available in “Tamamlanan dersler”. The first lesson uses book artwork; the final actual lesson uses the finish flag and still opens the real lesson, including its required practice. There is no extra finish node at the start.

“Özel seviyeler” expands to the review, mastery and treasure buttons. After the core lessons are complete, the unit collapses to a completion card with access to its summary, special levels and review history. These optional exercises never block core progression.

Titles and actions appear only when a road button is tapped. Tapping outside dismisses the popover. Locked stops explain the exact prerequisite. Lesson, completion, lock, target, crown, treasure and finish-flag artwork comes from the user's supplied button sheet.

## Persistence and compatibility

The authenticated API returns `checkpoints` alongside the existing course fields. Optional practice is scored on the backend and stores the best result in `course_checkpoint_results`; retries cannot erase a better score. It does not inflate lesson, certificate or leaderboard credit. Course owners alone can access their checkpoints. Account deletion cascades through the new table, and account exports include the results.

- `GET /courses/{course}/checkpoints/{unit}/{review|mastery}` — questions without answers and a revision hash.
- `POST` to the same path plus `/submit` — revision and answers; returns scoring and explanations.
- `GET /courses/{course}/checkpoints/{unit}/{treasure|finish}` — authentic unit summaries and lesson links.

The table is created additively on backend startup. Existing courses, units, progress, accounts, uploads and private configuration are preserved. Optional stops do not prevent continuing the main course into another generated unit.

## Verification

- Native simulator Debug and unsigned iOS Release builds: passed.
- Nineteen backend tests: passed, including authorization, locking, answer redaction, stale submissions, retry persistence, export/deletion, existing course progression and startup compatibility.
- Latest road refinement: sixteen production MainView checks on iPhone SE, normal and Accessibility 3 text, covering 0/2/3/5/6 passed lessons, a road theme, mastery and results. See `Validation/Road-Refinement-compact-layout.json`.
- Thirteen native in-app checks cover ordering, preserved history, final-lesson flag identity, perspective sizes, full artwork bounds, white-interior compositing and atlas-neighbor removal. Animated production MainView probes on both iPhone sizes confirm that the completed node disappears, the next node enlarges and moves forward, and the button remains clear of the dock.
- Course value equality includes progress, so updates to an existing course ID redraw immediately. Returning from a lesson fetches fresh progress before reflow.
- Focused XCTest cases were added, but Xcode beta’s local simulator test-runner service could not connect. The app itself launches through simctl; the in-app checks and layout probes run there instead.
- All 86 bundled artwork frames load through the native asset catalog.

Logs and native layout reports are in `Validation/`. Current captures and App Store artwork replace the existing files in `../PeerUp-Current-Screens/`. These checks confirm the changes above; they are not App Store review approval.
