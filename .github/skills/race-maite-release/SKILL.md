---
name: race-maite-release
description: Build, sign, archive, upload and track Race Maite releases for Android on Google Play and iOS on TestFlight or the App Store. Use for SailRaceComputer release preparation, version bumps, store drafts, review submissions and publication checks on either or both platforms.
---

# Race Maite releases

Use the requested platforms and stop at the requested stage. A request to prepare builds ends locally. Adding a release to a named store can include uploading the binary and saving a draft. Separate tester distribution, submitting for review and releasing to the public. For status questions, read the live store state without changing it. When “release” leaves the destination or public rollout unclear, do useful local work and clarify the consequential choice before acting.

## Identify the release

Work from the root of this Flutter repository, where `app_version.json` and `pubspec.yaml` live. The local archive is `../releases/`. The product website is a separate repository. Confirm the branch, working tree, untracked inputs, `app_version.json`, `Makefile`, `docs/release.md` and any available platform receipts. Historical receipts can predate approval. Check current store records before allocating numbers for delivery. Preserve user edits and any unarchived outputs in `build/`. Use the intended source including relevant uncommitted work. Record the base commit and relevant changes for reproducibility.

For Android read [Google Play](references/android.md). For iOS read [App Store Connect](references/ios.md). For both, use both guides. Previous store settings are context, never standing authorization. Do not transfer approvals, audience, territory, credentials or release mode between stores.

## Version once

Run `make -s version version-check`. Reconcile with all Play tracks and uploaded bundles, TestFlight builds, App Store versions and local archives. Reuse an existing verified upload when resuming. Never reuse an uploaded build number for different bytes. Choose the requested public version or the next patch for a routine new version when appropriate. Report the choice. Honor prepared numbers if still unused. When store access is unavailable, label proposed numbers provisional.

- Both platforms, new version — `make version-release-patch` (or `-minor` or `-major`) advances marketing and both counters.
- Same marketing version — use `make version-android` or `make version-ios` for each new binary as needed.
- One platform, new version — advance shared marketing with `make version-patch` or the relevant level and increment only the target counter. Check how the shared version affects the next release on the other platform.

If counters lag, bring each targeted counter above its highest used value. Re-read the files after interruption before retrying. `make version-sync` regenerates the pubspec version from `app_version.json`. The suffix is the higher counter. Always build with the platform's own number. `make ship-*` also bumps versions and runs broad CI, which omits a signed IPA.

## Build and archive

Run the repository helper from the Flutter project root. Use `android`, `ios` or `both`.

```sh
helper=".github/skills/race-maite-release/scripts/release.py"
python3 "$helper" both
python3 "$helper" both --build
```

The first command previews current numbers, commands, paths and conflicts. Use the second only for a requested local build after checking version and signing. It runs lockfile-enforced dependency resolution, Flutter analysis and tests, builds production entry points sequentially, verifies signed artifacts and creates `../releases/<platform>-<version>-<number>/` with metadata, a local receipt, SHA-256 sums and the iOS archive where applicable. It never bumps versions or uploads. If one platform is blocked or already finished, continue independently with the other. Inspect partial directories before resuming. Avoid overwriting previous releases.

To check a trusted local package against the current source version, run `python3 "$helper" android --verify path/to/file.aab` or `python3 "$helper" ios --verify path/to/file.ipa`. For older packages use matching release metadata in an isolated checkout. Investigate verification failures before delivery. Confirm runtime behavior separately, especially offline GPS, screen lock, GPX export and optional email sign-in. Record untested scenarios.

## Add and verify releases

Write concise store notes from the actual delta since each platform's last release. Use **Race Maite** in new copy. Check app access, privacy, support links, permissions and screenshots against shipped behavior. Use only authorized review credentials in the store's private access fields. Keep secrets, signing material and private contacts out of logs, archives and source control.

Use the existing authenticated store session or configured publisher tools. Immediately before any external change, match the account, app ID, version, build, destination, audience, pending changes and publication mode to the user's authorization. Ask only for missing decisions or required confirmations. A review submission with automatic publishing can go live without a later click. Stop on unverified declarations or unrelated pending changes that would also be submitted. If a request times out, inspect the remote state before retrying. Never create a second upload or submission to resolve uncertainty.

Record confirmed milestones with timestamps, links and outstanding warnings in a platform receipt alongside the package. Add final notes and receipts to the checksum manifest and run `shasum -a 256 -c SHA256SUMS.txt` there. Report each platform's exact state, artifact, store link and any blocker. Verify the public product page before announcing availability.

Only create a GitHub Release when requested. Use the intended committed source, `make -s version-tag` and `./tool/dartw.sh tool/verify_release_version.dart "$tag"`. Check existing tags and release runs, push only the intended tag and verify the resulting assets. The tag workflow publishes GitHub assets including unsigned iOS output. It does not submit to either mobile store.
