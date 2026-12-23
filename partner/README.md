# HireHelper Partner app

The app for registered service professionals (electricians, plumbers,
cleaners, etc.) -- see your job queue, accept or decline offered jobs,
start/complete a job with the customer's start code, chat with the
customer, and manage your profile, wallet and referrals. Customers use
the separate `mobile/` app at the repo root instead.

This is a deliberately separate Flutter app (own package name
`com.easi7.hirehelper.partner`, own Play Store listing) rather than a
role inside the customer app -- that's what Urban Company's real
Customer/Partner split looks like, and it means each app's UI stays
focused on one audience instead of branching everywhere by role. Talks
to the same JSON API under `/api/v1` as the customer app and the website
(`app/Controllers/Api/*` in the repo root) -- same database, same
business rules, just a different front door.

**Verification status**: this was built in an environment with no
Android SDK or Xcode, so a real device/emulator build and run hasn't
happened. What *has* been verified, with the actual Flutter 3.27 stable
SDK: `flutter pub get` resolves every dependency cleanly, `flutter
analyze` reports zero issues, and `flutter test` passes. The native
`android/` and `ios/` project folders here are the real output of
`flutter create`, already generated and committed -- you don't need to
run that yourself. What's unverified is specifically the native build
step (Gradle/Android, CocoaPods/iOS) and anything that only shows up at
runtime on a device.

## One-time setup

```bash
# 1. Install the Flutter SDK if you haven't: https://flutter.dev/docs/get-started/install
flutter --version

# 2. Install dependencies
cd partner
flutter pub get

# 3. Confirm your SDK/toolchain agrees with what's here
flutter analyze
flutter test

# 4. The real test: run it for real, on an emulator/device or for web
flutter run
```

## Point it at your backend

Edit `lib/config.dart`:

```dart
const String apiBaseUrl = 'https://hire.easi7.in/api/v1';
```

This is already set to your deployed backend. Change it only if the
domain changes, or to `http://10.0.2.2:8000/api/v1` for an Android
emulator talking to a `php -S` instance on your own machine (`10.0.2.2`
is the emulator's alias for your computer's `localhost`).

## Location permission

Already wired in on both platforms -- `android/app/src/main/AndroidManifest.xml`
has `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` and `INTERNET`, and
`ios/Runner/Info.plist` has `NSLocationWhenInUseUsageDescription`. This
app uses it for the periodic location-ping while a job is in progress
(`lib/screens/provider/booking_detail_screen.dart`), so the customer app
can show "your professional is about X km away."

## Setting up phone login (Firebase)

Email+password login/registration always works. Phone-OTP login
(`lib/firebase_phone_auth.dart`, `lib/screens/phone_login_screen.dart`,
backend at `app/Core/FirebaseAuth.php` + `Api\AuthController::phoneVerify`)
is optional and quietly disables itself (the "Continue with phone" screen
just shows a message instead of a form) until you set it up:

1. **Create a Firebase project** at https://console.firebase.google.com
   (free to create) and **upgrade it to the Blaze plan** -- Phone Auth
   doesn't send real SMS on the free Spark plan, even though Blaze is
   still pay-as-you-go and phone verification has its own free monthly
   quota on top of that. You can reuse the same Firebase project as the
   customer app, or create a second one -- either works.
2. In Authentication -> Sign-in method, enable **Phone**.
3. In Project Settings -> General -> Your apps, add an Android app with
   package name `com.easi7.hirehelper.partner` (and an iOS app with
   bundle ID `com.easi7.hirehelperPartner` if you're building for iOS --
   see `ios/Runner.xcodeproj/project.pbxproj` for the exact
   `PRODUCT_BUNDLE_IDENTIFIER`). You'll also need to add your
   debug/release keystore's SHA-1 and SHA-256 fingerprints here
   (`keytool -list -v -keystore ...`) -- Phone Auth on Android verifies
   against these.
4. Download the generated **`google-services.json`** and place it at
   `android/app/google-services.json` (for iOS, `GoogleService-Info.plist`
   at `ios/Runner/GoogleService-Info.plist`, added to the Xcode project
   via Xcode itself so it's bundled). Both are gitignored -- this repo
   and I never hold or generate these for you, since they're your own
   project's credentials.
5. Copy the **Web API key** shown on that same Project Settings page
   into `config/config.php`'s `firebase.web_api_key` on the *backend*
   (not this app) -- that's what `App\Core\FirebaseAuth` uses to verify
   ID tokens server-side. See `config/config.sample.php`. If the
   customer app already set this up against the same Firebase project,
   there's nothing more to do here.
6. Rebuild the app (`flutter run`, or a fresh CI build). `firebaseReady`
   flips to true once `Firebase.initializeApp()` succeeds, and "Continue
   with phone" starts working.

Without a `google-services.json`, the app (including CI builds) still
builds and runs fine -- `android/app/build.gradle` only applies the
`google-services` Gradle plugin when that file exists.

## Building a release APK automatically (GitHub Actions)

`.github/workflows/android-build-partner.yml` builds a real, installable
Android APK (and an `.aab` for the Play Store) on every push that
touches `partner/**`, and on demand from the Actions tab ("Run
workflow"). You don't need Android Studio or a local SDK for this --
GitHub's runner has both. Download the result from the workflow run's
"Artifacts" section (`hirehelper-partner-release-apk`), or, when the
build was triggered by pushing a tag like `partner-android-v1.0.0`, from
that tag's GitHub Release.

Without any secrets configured, it still builds and signs with Flutter's
debug key -- installable on a device for testing, but **not** acceptable
for the Play Store (Google requires every release to be signed with the
same key every time, and the debug key isn't private to you). To get a
real, Play-Store-ready signed APK, add four repository secrets once.

### Signing Android releases in CI

This app needs its **own** keystore, separate from the customer app's --
they're different packages (`com.easi7.hirehelper.partner` vs
`com.easi7.hirehelper`), and Google requires one consistent signing key
per app.

1. **Generate a keystore** (do this once, on your own machine, and back
   the resulting file up somewhere safe -- losing it means you can never
   publish an update to an app already on the Play Store under the same
   package name):
   ```bash
   keytool -genkey -v -keystore hirehelper-partner-release.jks \
     -keyalg RSA -keysize 2048 -validity 10000 -alias hirehelperpartner
   ```
   It'll ask for a keystore password, your name/org details, and a key
   password (you can reuse the keystore password for both).

2. **Base64-encode it** so it can travel as a text secret:
   ```bash
   base64 -i hirehelper-partner-release.jks | tr -d '\n' > hirehelper-partner-release.b64
   ```

3. **Add four secrets** at `github.com/<your-org>/<repo>/settings/secrets/actions`:
   | Secret name | Value |
   |---|---|
   | `PARTNER_ANDROID_KEYSTORE_BASE64` | the entire contents of `hirehelper-partner-release.b64` |
   | `PARTNER_ANDROID_KEYSTORE_PASSWORD` | the keystore password from step 1 |
   | `PARTNER_ANDROID_KEY_ALIAS` | `hirehelperpartner` (or whatever alias you used) |
   | `PARTNER_ANDROID_KEY_PASSWORD` | the key password from step 1 |

4. Re-run the workflow (push again, or "Run workflow" manually). The
   APK/AAB it produces is now signed with your real release key.

This repo and I never generate or hold that keystore for you -- it's
your production signing identity, so it has to come from your own
machine and your own GitHub secrets, not committed to git or pasted into
chat.

### Building locally instead

```bash
flutter build apk --release       # a single installable .apk
flutter build appbundle --release # .aab, for Play Console upload
```

This picks up the same `android/key.properties` + keystore if you create
one locally (same format as the CI secrets above, as a file instead):
```
storeFile=/absolute/path/to/hirehelper-partner-release.jks
storePassword=...
keyAlias=hirehelperpartner
keyPassword=...
```

Before uploading to Play Console, you still separately need a **second**
Play Console app listing (this is a different app from the customer
one), its own app icon/screenshots, and the same Privacy Policy/Terms
URLs the website already has (see `mobile/README.md`'s equivalent
section -- none of that is specific to this app).

## Folder structure

```
lib/
  config.dart            API base URL
  api_client.dart        Bearer-token HTTP client (singleton, holds the
                          logged-in session in memory + shared_preferences)
  firebase_phone_auth.dart  Optional phone-OTP login (see above)
  widgets.dart            Shared bits: status badges, loading/error wrapper
  main.dart               Splash screen, routes to login or the job list
  screens/
    login_screen.dart, register_screen.dart, phone_login_screen.dart
    notifications_screen.dart, wallet_screen.dart, support_screen.dart
    provider/
      provider_jobs_screen.dart    Job list + availability toggle (home screen)
      provider_profile_screen.dart Bio, experience, rating
      booking_detail_screen.dart   Accept/decline, start/complete a job,
                                   location-ping, chat
```
