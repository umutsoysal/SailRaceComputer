# Google Play

- App package `com.sailrace.sail_race_computer` · [Production](https://play.google.com/console/u/0/developers/5770012782471972916/app/4975832058456545598/tracks/4697775982644080348?tab=releaseDashboard) · [Bundle library](https://play.google.com/console/u/0/developers/5770012782471972916/app/4975832058456545598/bundle-explorer-selector) · [Publishing overview](https://play.google.com/console/u/0/developers/5770012782471972916/app/4975832058456545598/publishing)
- [Public listing](https://play.google.com/store/apps/details?id=com.sailrace.sail_race_computer) · [Product site](https://umutsoysal.github.io/race-mate/)

## Build

Check JDK 17+, Android SDK and release signing. Gradle reads `android/key.properties` or the four environment variables in `android/app/build.gradle.kts`. An incomplete set silently falls back to debug signing. Check availability without printing values. Keep the existing upload key.

The shared helper builds the AAB and runs `VerifyBundle.java` against the project's cached AAPT2 and protobuf jars. It checks the packaged label, package, version, and the signer of every payload entry outside META-INF against the upload certificate used by Play-accepted build 9. If a key changed, confirm the upload certificate in Play App integrity independently before updating the pin. The Play app signing certificate can differ. If tooling changes, inspect the AAB manifest with bundletool and verify all payload signatures and signer identity before proceeding. Keep any mapping files and native symbols needed for crash reports.

## Deliver

1. Inspect existing drafts, bundle codes, internal testing and production. For draft work select the requested track, resume the intended draft or create one, attach the exact verified AAB from the library or upload it once, and confirm the code and version after processing. A tester APK cannot serve as the production bundle.
2. Add localized release notes and save. Review errors, warnings, target API, devices, symbols and release preview. Reuse current listing assets when appropriate. Check `../releases/google-play/` for English copy, screenshots, data safety and reviewer instructions. Verify in-app account deletion and the linked [web instructions](https://umutsoysal.github.io/race-mate/support.html#delete).
3. Preserve current distribution settings unless asked to change them. The original production launch was free, all available countries including Rest of World, with adults 18+ as the intended audience and email-only mobile sign-in. The content rating is a separate field. Check current rollout percentage, countries and managed publishing. For testing, check the tester group and opt-in availability separately.
4. When authorized, complete the requested rollout or review steps. Inspect the full Publishing overview change list before sending. Verify the server confirmation and resulting state. Pending checks, in review, ready to publish and active production are distinct. With managed publishing enabled, publication may still require a separate action after approval.
5. For live status, confirm the precise production build and rollout fraction, then check the public listing. An existing Install button alone cannot identify the latest build. Record results in `play-receipt.md`.
