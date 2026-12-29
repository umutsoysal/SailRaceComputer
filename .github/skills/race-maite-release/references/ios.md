# iOS and App Store Connect

- Apple app ID `6784929145` · bundle `com.sailrace.sailracecomputer` · team `M4L85LPPKG`
- [TestFlight](https://appstoreconnect.apple.com/apps/6784929145/testflight/ios) · [App Store version](https://appstoreconnect.apple.com/apps/6784929145/distribution/ios/version/inflight) · [Public listing to verify](https://apps.apple.com/app/id6784929145)

## Build

On macOS check Xcode, CocoaPods, automatic signing, distribution access and `ios/ExportOptions.plist`. Keep the App Store Connect method, local export, and Xcode build-number management disabled. Check `ios/Runner/Info.plist` for the display name, bundle name and location prompts. Earlier iOS builds used “Race Mate” and the Makefile tested a literal `Race Mate.ipa`. Align the user-facing name with Race Maite for new builds and update stale filename checks when the exported name changes. Preserve the bundle ID and team.

The helper verifies the exported app's distribution signature, team, bundle, version, number and display name, and matches the archive identity. Use the actual exported IPA. For trust errors check macOS keychain access and the signing chain. Review `Runner.xcarchive/dSYMs` with `xcrun dwarfdump --uuid` against shipped binaries, especially `objective_c.framework`, which once lacked symbols. Retain matching symbols. Record Apple delivery warnings separately from any local recovery.

## Deliver

1. Check TestFlight for the exact marketing version and number. For an authorized new upload, validate the signed archive in Xcode Organizer and distribute to App Store Connect using the correct team and unchanged version numbers, or deliver the verified IPA with Transporter. Use one route. Save the delivery ID, timestamp and warnings in `testflight-receipt.md`. Confirm processing status in App Store Connect. Only assign testers or submit for external beta review when requested.
2. For an App Store draft, open the intended editable iOS version or add the new version if needed. Attach the correct processed build, add What's New for updates, and verify the listing, screenshots, support, privacy, review contact and release mode. See `docs/app-store.md`, `make store-screenshots` and the latest `../releases/ios-*/metadata/en-US/`. Prior copy and availability can be stale. Confirm Apple's own territories and manual, automatic or phased release choice.
3. Review current export compliance, rights, age rating, privacy, background location explanation and optional account access. Earlier notes flagged permission for Chicago courses and CARTO map tiles. Check current code and documented permissions before making any rights declaration. Use a dedicated authorized review login. Test deletion only on a separate disposable account.
4. When authorized for review, add the version to review, inspect the full submission and submit it. Confirm the resulting status and record it in `app-review-status.md`. “Add for Review” alone leaves a draft. For an approved manual release, release only within the user's scope. Verify availability in the intended storefront and check the displayed version before calling it live.
