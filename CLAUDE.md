# The Joker

- Reply to the owner in Egyptian Arabic. The app itself has no Arabic text.
- Updates have two steps, and the second needs the owner's explicit go-ahead for that update:
  1. Prepare: make the change, raise `version` in `app/pubspec.yaml`, run the tests, commit locally, build the APK
     and send it to the owner to try. Do not push to any branch and do not run `./release.sh`.
  2. Only when the owner says to upload it: push `main`, run `./release.sh "What is new"`, then give the share link:
     https://raw.githubusercontent.com/Fares3993/the-joker/apk/The-Joker.apk
- Uploading offers the version to every student at once, as optional. Only the owner makes it required, in the app (Updates).
- Building needs `app/android/release.jks`, `app/android/key.properties` and `app/android/app/google-services.json`.
  They are not in this public repo: ask the owner for them, never commit them, never create a new key.
- A change to `firebase/firestore.rules` only takes effect when the owner pastes it in the Firebase console.
  Keep their e-mail out of the file.
