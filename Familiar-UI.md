# PeerUp interface refresh · 19 November 2026

Updated in place in `PeerUp.xcodeproj`. The deliverable is the native SwiftUI app; no new app folder, ZIP, web replacement, or App Store submission was created.

## Design decisions

PeerUp helps students learn a subject and find someone to work with. Its character is calm, encouraging, and direct. White surfaces and near-black text keep the chrome quiet. One blue identifies actions and selections. Pip and the existing learning-road artwork carry the personality. The recurring signature is a small, clearly labeled next step.

The audit found duplicated home actions, competing blue cards, unlabeled navigation, dense onboarding preferences, repeated tutor-discovery introductions, and decorative card entrances. The refresh addresses those issues:

- **Hick’s law:** Home leads with one course continuation action, or course creation for a new learner. Recent work is limited to three entries with a library link. Focus, community, certificates, and educator entry remain available under “Diğer öğrenme araçları.” Course duration and difficulty are optional expanded settings. Subject onboarding starts with six common choices and an explicit way to show the rest.
- **Jakob’s law:** Five stable, visibly labeled tabs use SF Symbols, a blue selected state, and familiar ordering. Search leads tutor discovery; filters, reset, saved profiles, native Back navigation, and “Profili gör” retain familiar meanings. Independent navigation stacks and keyboard handling are preserved.
- **Guided onboarding:** Pip asks about interests, then a small weekly goal, public username, private legal name and age, availability, and review. A six-step progress bar, persistent Continue action, selected rows, and editable review make the sequence predictable. Back preserves selections. Optional learning preferences are expanded on demand. Clerk remains the account provider.
- **Motion:** Press feedback uses 140 ms easing; short flow changes and disclosures use 240 ms easing. There are no new endless decorative animations. Pip uses the supplied still poses. Reduce Motion, Reduce Transparency, VoiceOver selection traits, and large-content tab previews remain supported.
- **Type and spacing:** System San Francisco typography, consistent spacing, neutral hairlines, smaller nested radii, and a darker blue replace competing decorations. At accessibility sizes, goal choices and the weekly summary stack vertically instead of squeezing text between icons.

The tab dock remains a layout sibling of the production navigation container. Page actions use `BottomActionBar` in their own safe-area inset. The inactive-tab polling guard is preserved.

## Verification

Debug and Release builds passed, along with 2 actual UI interaction tests, 40 compact layout checks, and 63 backend tests. The configured live AI model also created and saved a six-lesson roadmap and a standalone Pip reply using synthetic inputs.

The evidence files live in `Validation/`:

- `Familiar-UI-debug-build.txt` — Debug simulator build.
- `Familiar-UI-release-build.txt` — optimized, unsigned iOS Release build.
- `Familiar-UI-interaction-tests.txt` — actual XCTest interaction checks for onboarding/back/selection/consent and independent tab navigation.
- `Familiar-UI-compact-layout.json` — production MainView checks on iPhone SE (3rd generation), normal and Accessibility 3 text; page bottoms, persistent actions, and the dock.
- `Familiar-UI-backend-tests.txt` — isolated backend regressions.
- `Familiar-UI-public-api.json` — local/public readiness, Clerk protection, matching API fingerprint, and preserved account count.

Screenshots use isolated fictional fixtures. They do not create real accounts, bookings, or messages. The fresh capture list and previews are in `../PeerUp-Current-Screens/README.md`. These UI checks do not constitute App Store review or a physical-device performance benchmark.

The existing backend and Cloudflare connection were restarted. The fixed HTTPS address remains the app’s configured address. This deployment still requires the Mac to stay online with the backend and Internet connection processes running; it is not independent cloud hosting.

## References

The implementation follows Apple’s guidance on [brief, interactive onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding), [purposeful, optional motion](https://developer.apple.com/design/human-interface-guidelines/motion), and [top-level navigation](https://developer.apple.com/design/human-interface-guidelines/navigation-and-search).

Design review used the Unslop skill by Damir Sokolovsky, [@heydamir](https://x.com/heydamir), licensed CC BY 4.0. Existing product artwork, functionality, and the user’s iOS requirements take precedence over the skill’s web examples.
