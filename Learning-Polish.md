# Learning workspace polish · 20 November 2026

This update keeps the native app and backend in the existing `PeerUp-Native` project. It brings the lesson tools into the same visual system as the rest of PeerUp and changes the default AI model after live verification. Existing accounts, progress, uploaded media, private configuration and crow artwork remain intact.

## Interface and interactions

The direction is calm, encouraging learning: paper-like white surfaces, near-black text, one blue, system typography and static Pip poses. The audit found sparse tool layouts, uneven grouping, oversized navigation, competing actions and low-contrast secondary text. The changes follow the existing brand rather than introducing a new visual style.

The five-tab bar now has smaller consistent SF Symbols, more readable labels, a subtle selected-icon background and a quieter material surface. It still reserves actual height as a sibling of navigation content. Switching tabs preserves each navigation stack. Retapping the current tab returns to its root. Keyboard dismissal, large-content previews, selection semantics, Reduce Motion, Reduce Transparency and the inactive-tab polling guard remain supported.

Lessons begin with a shorter header and the teaching content. Goals and objectives share one disclosure. Existing saved algebra expressions now render together, including negative and decimal values, rather than mixing plain text with a typeset fragment. Equation parsing is bounded and the legacy-expression parser is cached.

The subject workspace has three clear areas: **Keşfet**, **Hatırla**, and **Notlar**. Static Pip artwork, spacing, control shapes and text roles match the surrounding app. A quiet persistent return row uses `BottomActionBar` within the page's safe-area inset; it does not compete with the tool's own primary action.

- **Recall cards:** Course cards use that lesson's taught checks and explanations. They do not expose private quiz answer keys. Reveal and next-card actions, progress and state are retained while changing tool tabs. A general reflection deck is available when lesson-specific material is unavailable.
- **Lesson notes:** Every subject can save notes into the existing private library. The save button stays in the bottom action area while writing. Text and save state survive tool-tab changes. Busy/success/error states prevent repeated taps; leaving an unsaved draft offers a custom keep/discard sheet. Notes are not automatically sent to AI.
- **Graphs:** Presets, coefficient controls, visible root markers and an explanation connect the equation to the plotted shape. Linear, constant, two-root, double-root and no-real-root cases are handled. The existing real Desmos calculator remains available in an in-app browser, with explicit equation copying.
- **Conversions:** Input and result are grouped together. Unit names are readable, results can be copied, invalid values have contextual feedback and large/small results use scientific notation. Swap reverses the conversion while preserving the physical quantity.
- **Chemistry:** Element search accepts names, symbols or atomic numbers, with an actual empty state and clear reset action. Selecting an element updates its details. The reference intentionally covers the first twenty elements.
- **Languages:** Example phrases, normal/slow selection and one play/stop control form a coherent listening area. Existing system speech is used; this does not record or grade pronunciation.

New interactions use short press feedback and purposeful fades. Pip remains still. The graph uses bounded sampling and the recall tools need no AI request or new backend service.

## Free AI and reliability

The default is now `nvidia/nemotron-3.5-super-vl:free`. It passed all six synthetic math/science checks in the current model comparison. Two other current free candidates were not usable in that check; the comparison report records those failures without assuming their cause.

Course outlines, lesson material and their independent review now have strict provider output contracts with required fields and array sizes. The independent correctness/depth checks still run afterwards. Known structural aliases are normalized without inventing answers. User-visible failures are concise and preserve saved work instead of showing internal schema instructions.

Every provider request restricts prompt, completion and per-request pricing to zero. Paid model IDs are rejected before sending a request, and no paid fallback is configured. The [OpenRouter provider-routing documentation](https://openrouter.ai/docs/guides/routing/provider-selection#max-price) documents the price ceiling; the [structured-output documentation](https://openrouter.ai/docs/guides/features/structured-outputs) describes the separate schema contract. Neither removes the need for server validation or free-provider availability checks.

The actual configured free model created a six-step roadmap, prepared and independently reviewed a lesson with four teaching sections and five quiz questions, then answered Pip's follow-up. Separate live checks passed for the AI planner, independently reviewed quiz and note summarization. These checks used fictional inputs in temporary databases. Real accounts were not reset or used for testing. The first verified lesson preparation/review took about 47 seconds; this is a single live check, not a latency guarantee. Existing prepared lessons remain cached.

## Verification

Current evidence is in `Validation/`:

- `Learning-Polish-backend-tests.txt` — 83 isolated backend tests, including free-only routing, schema context cleanup, ownership, notes, grading, job retries and launcher compatibility.
- `Learning-Polish-final-native-tests.txt` — the consolidated native rendering/conversion tests and interaction flows for search, recall, notes/draft protection, inverse conversion, graph presets, real Desmos, retapping and independent navigation.
- `Learning-Polish-note-footer-test.txt` — final note save, custom draft protection and return flow after pinning the save button.
- `Learning-Polish-compact-layout.json` — production `MainView` checks on a compact iPhone at normal and Accessibility 3 sizes, including existing pages and the actual generated lesson.
- `Learning-Polish-debug-build.txt`, `Learning-Polish-release-build.txt` — standard Debug and unsigned iOS device Release builds.
- `Learning-Polish-model-comparison.json`, `Learning-Polish-live-ai.json`, `Learning-Polish-study-smoke.json` — real free-model checks and timings.
- `Learning-Polish-public-api.json` — local/public readiness, matching code fingerprints, the current model, Clerk protection and the preserved account count.

The backend and public connection are running with the stable URL already configured in the app. This deployment still requires the Mac to remain online. Device signing uses the existing Xcode team. Physical-device audio and App Store review are outside these checks; passing tests is not a guarantee that every model response or network request will succeed.

Fresh actual native screenshots replace the affected files in `../PeerUp-Current-Screens`. The preview combines real screens with fictional sample content; `lesson-live.png` shows material returned by the verified model.

The design review follows Apple's [tab-bar guidance](https://developer.apple.com/design/human-interface-guidelines/tab-bars) and uses the Unslop skill by Damir Sokolovsky, [@heydamir](https://x.com/heydamir), licensed CC BY 4.0. User requirements for native iOS controls, existing branding, static Pip artwork and accessible touch targets take precedence over the skill's web examples.
