# The Joker

- Reply to the owner in Egyptian Arabic. The app itself has no Arabic text.
- Every update the owner asks for ends with a release: raise `version` in `app/pubspec.yaml`, run the tests,
  commit, push, run `./release.sh "What is new"`, then give the owner the share link:
  https://raw.githubusercontent.com/Fares3993/the-joker/apk/The-Joker.apk
- The owner decides in the app (Updates) whether a version is optional or required. Never publish it for them.
- Building needs `app/android/release.jks`, `app/android/key.properties` and `app/android/app/google-services.json`.
  They are not in this public repo: ask the owner for them, never commit them, never create a new key.
- A change to `firebase/firestore.rules` only takes effect when the owner pastes it in the Firebase console.
  Keep their e-mail out of the file.
