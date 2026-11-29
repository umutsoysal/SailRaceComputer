# Firebase Setup (Auth, Firestore & Analytics)

Race Mate integrates Firebase Core, Firebase Authentication (Email/Password +
Google Sign-In), Cloud Firestore (for the sailor user list, membership tier,
registered boat, and lightweight activity summaries), and Firebase Analytics.

The core GPS race computer stays **offline-first** — authentication is optional,
and profile/boat details are cached locally on-device when offshore.

---

## What Is Wired in Code

- **`lib/main.dart`**: Initializes Firebase, `FirebaseAuthService`,
  `UserProfileStore` (backed by `FirestoreUserProfileBackend`), and
  `AppAnalytics`.
- **`lib/services/auth_service.dart`**: Supports Email/Password sign-in,
  sign-up, password reset, **Google Sign-In** (mobile via `google_sign_in` 7.x
  and Web via `signInWithPopup`), sign-out, and provider-aware account deletion.
- **`lib/services/user_profile_store.dart`**: Persists each authenticated
  sailor under `users/{uid}` in Cloud Firestore (starting with
  `membershipTier: "free"`) and syncs lightweight recorded race summaries under
  `users/{uid}/activities/{activityId}` when online.
- **`lib/screens/profile_screen.dart`**: Sailor Profile UI displaying
  membership level (`Free`), registered boat management, recorded activities
  summary/list, and Google + Email auth.
- **`firestore.rules` & `firestore.indexes.json`**: Strict owner-only Firestore
  Security Rules locking `membershipTier` to `'free'` on creation, preventing
  client tier tampering, and blocking client listing of `users` (protecting user
  emails while letting project admins view/export the user list in Firebase
  Console or via Admin SDK).
- **`firebase.json`**: Configured for project `race-maite` with Auth providers
  (`emailPassword` + `googleSignIn`) and Firestore rules.

---

## Backend Setup Checklist for Project `race-maite`

### 1. Enable Authentication Providers (Email/Password + Google Sign-In)

Either deploy the Auth block in `firebase.json`:

```bash
npx -y firebase-tools@latest deploy --only auth --project race-maite
```

Or enable both providers in the Firebase Console:
**Authentication → Sign-in method → Enable Email/Password and Google**.

### 2. Platform OAuth Config for Google Sign-In

1. **Android** (`com.sailrace.sail_race_computer`):
   - Add your debug and release **SHA-1** (and SHA-256) fingerprints in
     **Firebase Console → Project Settings → Your Android app**.
   - Re-download `android/app/google-services.json` (confirm `oauth_client` is
     populated) or re-run `flutterfire configure`.
2. **iOS** (`com.sailrace.sailracecomputer`):
   - After enabling Google Sign-In in Firebase Console, re-download
     `ios/Runner/GoogleService-Info.plist` (it will now contain `CLIENT_ID` and
     `REVERSED_CLIENT_ID`).
   - Add `CFBundleURLTypes` with `REVERSED_CLIENT_ID` to `ios/Runner/Info.plist`:
     ```xml
     <key>CFBundleURLTypes</key>
     <array>
       <dict>
         <key>CFBundleTypeRole</key>
         <string>Editor</string>
         <key>CFBundleURLSchemes</key>
         <array>
           <string>YOUR_REVERSED_CLIENT_ID_FROM_PLIST</string>
         </array>
       </dict>
     </array>
     ```
   - Also run `cd ios && pod install` after adding `cloud_firestore` and
     `google_sign_in`.
3. **Web** (optional, if running on Chrome with Firebase):
   - Re-run `flutterfire configure --platforms=android,ios,web` so
     `lib/firebase_options.dart` includes Web credentials.
   - Ensure `localhost` (without protocol or port) is listed under
     **Authentication → Settings → Authorized domains**.

### 3. Enable & Provision Cloud Firestore + Deploy Rules

Cloud Firestore API is currently disabled on `race-maite`:

1. Enable the Cloud Firestore API in Google Cloud Console:
   https://console.developers.google.com/apis/api/firestore.googleapis.com/overview?project=race-maite
2. Create the default Firestore database (e.g. in `nam5` or `us-central1`):
   ```bash
   npx -y firebase-tools@latest firestore:databases:create "(default)" \
     --location=nam5 --project race-maite
   ```
   *(Or create it in Firebase Console → Build → Firestore Database → Create database.)*
3. Deploy the security rules and indexes from this repo:
   ```bash
   npx -y firebase-tools@latest deploy --only firestore --project race-maite
   ```

### 4. Viewing Your User List

Once users sign in via Email or Google:
- **Firebase Console → Authentication → Users** shows every registered account
  and provider.
- **Firebase Console → Firestore Database → `users`** shows each sailor's
  structured record: `email`, `displayName`, `providerIds`, `membershipTier`
  (`free`), `boat` (name, class, sail number, home club, rating),
  `recordedActivityCount`, `createdAt`, and `lastSignInAt`.

---

## Current Analytics Events

The code intentionally avoids sending raw course names, boat names, emails, or
GPX payloads as analytics event parameters. Current events are:

- `tab_selected`
- `library_opened`
- `course_saved`
- `race_started`
- `race_finished`
- `login`
- `sign_up`
- `boat_registered`
