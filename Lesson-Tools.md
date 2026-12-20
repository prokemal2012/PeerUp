# Subject tools and lesson notation · 20 November 2026

Current UI and model verification supersede this initial report: see [Learning-Polish.md](Learning-Polish.md). The limitations below describe the earlier Lightning model.

The maintained native app is `PeerUp.xcodeproj`. This update preserves accounts, completed work, the crow artwork, Clerk authentication, and the existing backend database. No replacement project or ZIP was created.

## What changed

Lessons, quizzes, worked solutions, feedback and Pip messages use a shared rich text renderer. Fractions, roots, exponents, subscripts and chemical equations are native mathematical notation. Short formulas sit in the text; standalone equations have their own horizontal scroll area so long expressions remain reachable. Malformed or unsupported notation falls back to readable text. Fenced programming examples are selectable monospaced text and are never executed.

A single contextual tool entry appears in lessons and practice questions. It opens a scrollable workspace with a visible Done action and keyboard dismissal:

- **Mathematics:** Explore `y = ax² + bx + c` with three coefficient controls and an offline graph. Lesson equations can be copied. Desmos opens in an in-app Safari sheet, where a copied equation can be pasted. It is the real public calculator, requires internet, and does not automatically receive the learner's question or account data. Automatic Desmos API prefill was not added.
- **Physics:** Convert length, time, mass, speed and temperature on the device. Celsius, Fahrenheit and Kelvin include their offsets. Nonfinite values and temperatures below absolute zero are rejected.
- **Chemistry:** Select any of the first twenty elements to inspect its symbol, atomic number and neutral proton/electron counts. Formula examples use actual subscripts. This is a starter reference, not the full periodic table.
- **Languages:** Edit a phrase and listen at normal or slower speed using installed system speech voices. Stop cancels playback. No microphone is opened and pronunciation is not graded.
- **Other subjects:** Save a reflection into the existing private notes library, with saving and error states. This action does not send the note to AI.

The backend asks for mathematical notation and more subject-specific reasoning. A bounded presentation pass recognizes ordinary equations when the model ignores that formatting request. It preserves existing LaTeX, code fences, answer choices and values; it does not execute or solve the text. The JSON decoder preserves common LaTeX backslashes without corrupting JSON line breaks. The existing independent course review, bounded arithmetic checks, hidden answer keys, completion criteria and certificates remain in effect.

The native renderer uses pinned [SwiftMath 1.7.3](https://github.com/mgriebling/SwiftMath), with its MIT license included in the app bundle. Equations render without a web view or internet connection. Inline equation images have a bounded 2 MB cache; the small graph uses 251 sampled points. [Desmos's API documentation](https://www.desmos.com/api/v1.11/docs/index.html) describes its separate API-key integration. Element symbols and atomic numbers follow the [IUPAC periodic table](https://iupac.org/what-we-do/periodic-table-of-elements/).

## Verification and limits

- Debug simulator build and unsigned Release build for real iOS devices passed. A standard build also passes without command-line architecture overrides: Debug now uses the selected device architecture consistently with Swift packages. Device installation still uses the owner's normal Xcode signing team.
- Five native parser, conversion and rendering tests passed. Fractions have real vertical layout; roots, subscripts and chemical equations render with nonempty bounds.
- Two UI interaction tests passed: editing the converter recalculates its result and the graph tool opens Desmos. A further test waits for the real calculator controls to finish loading; its screenshot is included.
- Sixteen production `MainView` layout checks passed on a compact iPhone at normal and Accessibility 3 text sizes. They cover lesson content, subject sheets, long sections and Pip, including reachable page bottoms and reserved action/dock space.
- Seventy-nine affected backend tests passed, covering teaching depth, independent review, quizzes, written work, ownership, answer-key privacy, AI jobs, retry behavior and notation.

The live free-model test did **not** pass consistently. `nvidia/nemotron-3.5-lightning:free` sometimes produced insufficiently detailed sections or invalid question choices, even after a repair attempt. Those responses were rejected by the existing quality gate; no unverified material was accepted. The requested model was retained and no paid fallback was enabled. Saved courses and progress remain intact when preparation needs a retry. See `Validation/Lesson-Tools-live-ai.json` for the recorded failure; successful builds and deterministic tests should not be read as proof that every provider response will succeed.

The local backend was restarted and the existing Cloudflare connection restored. The app retains its stable HTTPS address. This setup still requires the Mac and its backend/tunnel processes to remain online. `Validation/Lesson-Tools-public-api.json` records readiness, current-code fingerprints, authentication checks and the preserved account count.

Screenshots are actual native captures with fictional fixtures in `../PeerUp-Current-Screens`. The four-screen preview is `Lesson-Tools-Preview.jpg`; `lesson-desmos.png` is the actual external calculator loaded in the app. Existing accounts were not used for screenshots. Physical-device audio, App Store review and a general performance benchmark were not part of this verification.
