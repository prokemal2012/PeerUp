# PeerUp — App Store preparation

Updated 17 October 2026. The existing project remains `PeerUp.xcodeproj` in this folder. This is a tested native development delivery, **not an App Store approval or a claim that submission is ready**.

## Changes delivered

- Removed every in-app server-address button, editor and connection sheet. Previously saved hosts no longer override the shipped API. Release accepts only a bundled HTTPS origin. Authenticated requests cannot follow a redirect to another origin or downgrade to HTTP.
- Removed repeated OpenRouter/AI consent switches from course creation, lesson chat, written quizzes, practice feedback and educator applications. Signup terms now explain the AI service. General terms acceptance does not grant sharing permission: the first AI request presents a separate, explicit decision, remembered per account on this device. Dismissal, decline, cancellation and account switching do not grant permission. Privacy settings can withdraw it. Saved lessons, tutoring and bookings remain available without AI permission.
- Gated every native AI job, including automatic lesson preparation, behind the same permission path. Backend per-request consent validation remains intact. The app does not agree to OpenRouter's consumer terms on a user's behalf.
- Refined learning-path creation with clearer hierarchy, goal suggestions, input limits, retry states and a persistent create action. Revised AI chat with distinct message bubbles, contextual prompts, draft-preserving errors, send states and an accessible composer. Refined privacy/data export with loading and success states.
- Standard Apple system fonts, system blue, neutral surfaces, SF Symbols, small selection feedback, short transitions and safe-area material footers. Reduce Motion and Reduce Transparency are respected. The supplied crow/icon artwork is preserved; Pip is not animated.
- Removed the inactive Apple login placeholder. Native Apple authentication code is prepared through ClerkKit, but intentionally stays hidden until `PeerUpAppleSignInEnabled` is enabled after Apple/Clerk setup. Release hides Google as well while this equivalent social option is unconfigured; email/password through Clerk remains available. Debug retains the working Google entry for development verification.
- Corrected the launcher fingerprint check to include lesson recaps; it now recognizes and reuses the current backend. Added tunnel monitoring: three consecutive health failures trigger reconnection to the same stable Worker URL. An intentional stop stays stopped.
- Expanded the privacy manifest to include linked learning interactions and other functional data, including private age. No tracking or Firebase Analytics was enabled.

## Verified evidence

See `Validation/Production-Polish-*` for actual results. Native Debug and unsigned iPhone Release compile. Geometry checks use the production `MainView` on iPhone SE, normal and Accessibility 3 text sizes, not only screenshot wrappers. Native consent lifecycle/security checks use isolated fixture identifiers; backend integration tests use temporary databases. Real accounts, uploads and backups were not reset.

Live verification checks the stable HTTPS API, database readiness and rejection of anonymous account access. A synthetic OpenRouter request returned visible text from the requested `nvidia/nemotron-3.5-lightning:free` model with reasoning disabled. That small request took about 51 seconds; the free provider's latency and capacity are external limitations, not an app performance benchmark.

Screenshots are refreshed in `../PeerUp-Current-Screens`. `Production-Polish-Preview.jpg` shows real simulator captures of the revised screens.

## Still required before public submission

1. **Production Clerk instance.** The bundled publishable key is still `pk_test_…`. Supply the production *publishable* key and enable the same Native API, email verification and password policy there. Do not put a Clerk secret key in the app. The eight-character minimum was verified for the current development instance; production must be configured separately. Test signup, email verification, password recovery, sign-out, re-login and deletion end to end on physical devices.
2. **Reliable backend hosting.** The fixed HTTPS Worker currently forwards to SQLite/backend on this Mac. It is repaired and monitored, but it stops being available if the Mac, power or Internet connection stops. Move the service/database to infrastructure you can keep available for users and App Review, with backups and a tested restore/deletion policy. No paid service or subscription was created in this update.
3. **Published policy and support.** Provide the operating entity/name, a real support contact, service regions/age policy, a public privacy-policy URL and support URL, plus an explicit backup retention/deletion schedule. Finalize the in-app privacy text to match those decisions. The current draft intentionally does not invent these details or promise automatic third-party data deletion.
4. **Community operations.** Report/block/admin tools exist, but public launch still needs an implemented objectionable-content filtering policy, a staffed moderation process and published contact information. Test handling of reports and timely action. A report button alone does not satisfy every user-generated-content requirement.
5. **Apple login, if social login ships.** Configure the Apple App ID/capability and production Clerk Apple provider first; add `com.apple.developer.applesignin = [Default]` to the device entitlement, then enable `PeerUpAppleSignInEnabled`. Test with real Apple and Google accounts. Until then Release contains email/password login rather than a nonfunctional Apple button.
6. **Signing and App Store Connect.** Use the intended enrolled Apple Developer team, confirm the final bundle identifier, create a signed archive, validate it in Organizer, provide review access, complete age rating and App Privacy labels from actual data flows, and run TestFlight on real devices. Unsigned compilation does not validate provisioning or distribution entitlements.
7. **Calls and availability claims.** Current voice/video transport is for the same local network while both apps are open. A global media relay and background-call integration are not implemented. Do not describe this build as worldwide FaceTime-equivalent calling; test the advertised supported behavior on two devices.

## Apple references

- [Data use and third-party AI permission — 5.1.2](https://developer.apple.com/app-store/review/guidelines/#data-use-and-sharing)
- [Privacy policy, control and deletion — 5.1.1](https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage)
- [Social login alternatives — 4.8](https://developer.apple.com/app-store/review/guidelines/#login-services)
- [User-generated content — 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content)
- [Account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/)

Apple makes the final review decision. Neither these changes nor a local checklist can guarantee approval.
