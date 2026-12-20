# Clerk auth — updated delivery

This delivery includes the public publishable key already entered in your PeerUp-Native 3 copy. No secret key is included. Double-click Start Backend.command, open PeerUp.xcodeproj, choose an iPhone simulator and press Command-R. The launcher derives the backend issuer from the app key even when extracting a clean ZIP without Backend/.env.local.

The live Clerk SDK environment and matching backend issuer were verified in the compiled app. A completed user sign-in has not been tested with your credentials. Native API is responding. Device installation still needs your Apple team and corresponding Clerk native application / associated-domain registration.

The Xcode project includes the official ClerkKit and ClerkKitUI Swift packages, pinned in Package.resolved. Custom native SwiftUI fields use ClerkKit for authentication, verification and password recovery. Clerk session tokens are refreshed by the SDK for authenticated API requests. The backend verifies RS256 signatures, a fixed HTTPS issuer, expiry/not-before/issued-at, session/user claims and authorized parties when present. It never accepts an unsigned client identity or a client-specified coordinator role.

The requested Clerk application is `app_3KW9tXPwlTgSv9vvqyZ8Q5je7hq`. The owner supplied a valid publishable key in the extracted project, and that public configuration is now included. CLI login is only needed to administer/change your Clerk application. The project does not contain invented Clerk keys and no secret key belongs in the iOS bundle.

After signing into the CLI, run from this existing native project (or use **Clerk CLI.command**, which performs these steps):

```sh
clerk init --app app_3KW9tXPwlTgSv9vvqyZ8Q5je7hq
clerk doctor
```

SwiftUI may require manual SDK configuration because CLI scaffolding primarily targets web frameworks. Do not scaffold a Next.js replacement. The native SDK integration is already implemented here.

You can run **Configure Clerk.command** to enter only the public publishable key. It derives the issuer origin, updates Info.plist and creates a new backend configuration if one does not already exist. It never asks for a secret key. It synchronizes only CLERK_ISSUER_URL in an existing backend environment file and preserves other settings.

1. Enable Native API in the Clerk application and register the bundle `com.peerup.student.demo` with your Apple App ID prefix.
2. Set the public **publishable key** in `PeerUp/Info.plist`, under `ClerkPublishableKey`. The key is public; never insert a Clerk secret key here.
3. Create `Backend/.env.local` with `CLERK_ISSUER_URL='https://YOUR-INSTANCE.clerk.accounts.dev'`. This must be your exact HTTPS Frontend API origin. Add `CLERK_AUTHORIZED_PARTIES` as a comma-separated list of permitted origins if tokens use an `azp` claim. Native session tokens without `azp` follow Clerk's documented behavior.
4. Add the `webcredentials:YOUR-FRONTEND-API-HOST` associated domain to your signed device target. Native password and email verification flows can be tested first; passkeys/social callbacks require the corresponding dashboard/capability configuration. Sign in with Apple is available only after its Clerk/Apple configuration; this delivery does not claim it is enabled.
5. Run **Restart Backend.command** to restart this project’s local server with the new configuration (it refuses to stop unrelated processes). You can also stop its terminal with Control-C, then use **Start Backend.command**. It creates an isolated Python environment and installs JWT dependencies when Clerk is configured. Existing local records are preserved; identities are not automatically merged by matching email.
6. Open Xcode and run. Create/sign into the Clerk account, then complete the five-step learning profile. Clerk owns credentials; SQLite owns the tutoring/profile/booking content.

To grant coordinator access to an enrolled account, run `python3 Backend/server.py --promote-clerk-user user_YOUR_CLERK_ID` on the trusted server machine. This is a local administrative action, not an API users can call. The old Create Coordinator.command is for local-account mode only.

The backend fails closed until `CLERK_ISSUER_URL` is configured. Existing local tokens are not accepted in Clerk mode. Password fixtures require explicit `PEERUP_ALLOW_LOCAL_TEST_AUTH=1` in isolated tests.

Deleting an account removes PeerUp records first, then asks Clerk to delete the authenticated identity. If Clerk deletion fails, the UI reports the partial result and supports retry; a minimal deleted-subject tombstone prevents accidental re-enrollment. External Clerk-dashboard deletions do not currently trigger PeerUp cleanup: configure verified Clerk webhooks/retention before public deployment.

Verified locally: the SDK compiles and eight generated-key backend security tests pass. Live account sign-up/sign-in, email delivery and instance settings have not been verified until the owner's CLI login and application configuration are complete.

Official references: [iOS quickstart](https://clerk.com/docs/ios/getting-started/quickstart), [native authentication/session API](https://clerk.com/docs/ios/reference/native-mobile/auth), [JWT verification](https://clerk.com/docs/guides/sessions/manual-jwt-verification).


## Native email/password screens
PeerUp now renders its own SwiftUI sign-in, registration, email-code verification and password recovery screens using ClerkKit. It does not open hosted Clerk pages for these flows. In the Clerk Dashboard, enable **Native API**, email address, password, and email verification code; make email the only required account identifier. Disable required username, phone number, first name and last name (PeerUp collects name and age afterwards). Clerk password rules still apply. If your instance requires an unsupported field, registration displays a configuration error instead of creating a separate local account. No production fallback password authentication is allowed. `PEERUP_ALLOW_LOCAL_TEST_AUTH=1` is reserved for isolated backend integration fixtures; never enable it in deployed environments.

After authentication, PeerUp collects a public profile username, private legal full name and age (13–99), school grade, subjects, learning style, weekly goal and availability across six short steps. The username is a PeerUp profile handle, not another login credential or required Clerk identifier. It is checked for availability before continuing and reserved atomically when the profile is saved. Legal full name and age never appear in public profile responses. Users can edit their choices from the final review; existing accounts are preserved. Native MFA supports authenticator, email and SMS codes according to the account's factors. Google sign-in is presented directly below the native email/password fields and uses ClerkKit’s OAuth flow with the existing callback scheme. The inactive Apple placeholder was removed in the production polish update. Native `clerk.auth.signInWithApple()` is prepared behind `PeerUpAppleSignInEnabled`; leave it off until the Apple entitlement/provider are configured. Release hides social options while that setup is incomplete. See Production-Readiness.md.


## October 17 password and sign-in update

The current PeerUp development instance now enforces an **eight-character minimum**. This was changed through the authenticated Clerk CLI and independently verified through the public Frontend API. Only `auth_password.min_length` changed from 15 to 8; compromised-password checks, device trust and the other existing protections were preserved. Signup and password-reset UI share the same eight-character client validation. Existing longer passwords continue to work.

`Deployment/Clerk/password-policy.json` records the narrow policy patch. To reapply it to this existing instance after signing into the Clerk CLI:

```sh
clerk config patch --app app_3KW9tXPwlTgSv9vvqyZ8Q5je7hq --instance dev --file Deployment/Clerk/password-policy.json
```

Google is already enabled in this instance. The native button calls `signInWithOAuth(provider: .google)`, handles sign-in/sign-up continuation, MFA, cancellation and errors, then uses the existing Clerk-to-PeerUp account synchronization. It does not create a separate PeerUp password. A public profile username is chosen in onboarding after Clerk authentication. The existing callback is `com.peerup.student.demo://callback`. Complete a Google sign-in on your own device to verify account selection and your signed app’s native-domain registration; this update did not log in to a Google account or create a real user. The inactive Apple placeholder is now removed. Apple sign-in code remains hidden pending entitlement/provider setup; Release also hides Google until an equivalent social option is configured.

Official reference: [Clerk native authentication API](https://clerk.com/docs/ios/reference/native-mobile/auth), [social connection redirect configuration](https://clerk.com/docs/ios/guides/configure/auth-strategies/social-connections/overview). Validation is in `Validation/Auth-*`.


Production polish supersedes any earlier note about an inactive Apple button: there is no dead Apple control in the current UI. Email/password remains Clerk-only. The server-address editor has been removed. See Production-Readiness.md for production-key and social-login release steps.
