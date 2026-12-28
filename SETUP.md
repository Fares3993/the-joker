# The Joker: setup (Firebase free plan, no card)

## 1. Firebase console
1. New project. Stay on the Spark (free) plan.
2. Authentication > Sign-in method: enable **Google** only.
3. Firestore Database > Create, in production mode.
4. Firestore > Rules: paste `firebase/firestore.rules`, change `OWNER_EMAIL@gmail.com` to the main admin's Gmail
   **in small letters**, Publish.
5. Project settings > Add app > Android:
   - Package name: `com.theJocker`
   - SHA-1: `6E:02:D0:E5:04:A8:D5:90:FF:A2:FA:17:51:2D:D8:6D:97:7A:65:A9`
6. **After** steps 2 and 5, download `google-services.json` into `app/android/app/`.

## 2. Build
    cd app
    flutter build apk --release --target-platform android-arm,android-arm64

## 3. E-mail alerts (optional)
Follow the first lines of `notify/Code.gs`, then add `--dart-define=NOTIFY_URL=<address>` to the build.

## Releasing an update
1. Raise the number after `+` in `app/pubspec.yaml` (e.g. `1.1.0+2`) and build.
2. Upload the APK to a **public** GitHub repository that holds only APKs: Releases > Draft a new release.
3. Copy the APK's link, then in the app: Updates > paste > Publish. The app downloads and checks it first.

Install a required update on your own phone before publishing it. If a release is bad, Withdraw it.

## Keep safe
`app/android/release.jks` and `app/android/key.properties` are the signing key. Lose them and no phone can
update. Never put them on GitHub.

## Good to know
- Codes change only while the Requests page is open on an admin's phone.
- Deleting a student erases their data; their e-mail stays listed under Authentication until removed there.
- New course content goes under `content/` (already protected). Per-student data added later must also be
  deleted in `admin_delete_user` and given its own rule.
- Free daily limits: 50,000 reads, 20,000 writes.

## Tests
`cd app && flutter test`; `cd firebase/test && npm install && npm test` (needs Java).
