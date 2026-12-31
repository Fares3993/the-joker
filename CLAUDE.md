# The Joker

- Reply to the owner in Egyptian Arabic. The app itself has no Arabic text, except the dedication they gave (`lib/dedication.dart`; fonts cut down to its letters).
- Updates have two steps, and the second needs the owner's explicit go-ahead for that update:
  1. Prepare: make the change, raise `version` in `app/pubspec.yaml`, run the tests, commit locally, build the APK
     and send it to the owner to try. Do not push to any branch and do not run `./release.sh`.
  2. Only when the owner says to upload it: push `main`, run `./release.sh "What is new"`, then give the share link:
     https://raw.githubusercontent.com/Fares3993/the-joker/apk/The-Joker.apk
- Uploading offers the version to every student at once, as optional. Only the owner makes it required, in the app (Updates).
- Version names: 1.1.2, 1.1.3, 1.1.4, ... now (raise the last number by one); from version 2 on they read 2.01, 2.02, ... Write those as `2.0.1`, `2.0.2` in pubspec;
  `./release.sh --name` prints the shown name. Pass it as `--build-name` when building a trial APK.
- Building needs `app/android/release.jks`, `app/android/key.properties` and `app/android/app/google-services.json`.
  They are not in this public repo: ask the owner for them, never commit them, never create a new key.
- A change to `firebase/firestore.rules` only takes effect when the owner pastes it in the Firebase console.
  Keep their e-mail out of the file.
- Course content belongs under `content/<level 1-12>/...` in Firestore: the rules let a student read only the levels
  an admin opened (`users/{uid}.levels`, level 1 when unset). Level names and pictures are in `app/lib/student.dart`.
- Videos of a lecture: `lib/listen.dart` writes the words on the admin's phone (models downloaded once, addresses checked by `flutter test tool/download_check.dart`), `lib/script.dart`
  holds the lines and their times, `lib/scene.dart` plays them, with the real video or drawn people (`lib/cartoon.dart`, `cartoon` in the scene). The scene is in `content/<level>/lectures/<n>` under
  `scenes`, the video itself in 900 KB pieces in `content/<level>/media/<id>_<piece>`. The app never records the student.

## Grades paper and holes
`app/lib/paper.dart` draws the teacher's paper (`record.jpg`, 1024x1536) with the grades written on it. Holes are
`sheets/{uid}_{level}.lectures.{n}.holes.{id} = {points, at: [x, y, ...]}` in paper pixels; points come off the lecture total.
Pictures: `assets/images/holes/{kind}_{size}.webp`, kind 1-5 picked from the place, so it is the same on every phone.
At most 50 points (`mostHoles`) can go from one lecture; holes of 0 points are no longer made (the owner removed them), but old papers may have one. Only admins make or remove holes (hidden for students, and refused by the rules).

## Downloading an update
`UpdateDownload.instance` (`app/lib/update.dart`) belongs to the app, not to a screen: closing the sheet does not stop it.
It keeps `updates/{sha256}.part` and goes on with a Range request after a cut or after the app was closed.
Real check against GitHub: `flutter test tool/update_check.dart`.

## Version numbers
No part ever reaches 10 below version 2: 1.1.9, then 1.2.0 ... 1.2.9, then 1.3.0. From version 2: 2.01, 2.02. `release.sh` refuses anything else.

## Lecture grades page
One screen without scrolling (`_view` in `sheet.dart`). Grades and notes are typed on the paper itself (`PaperEdit`); the page moves up
above the keyboard. A new hole shows at once (`_making`) and goes away again if the server refuses it. An admin taps a hole to remove it.

## Performance (songs)
The second part of a lecture. The same pages as Conversation with `song: true`; saved in `content/<level>/lectures/<n>` under `songs`.
`lib/song.dart` takes the singing out of the music on the admin's phone (called straight from sherpa-onnx's C library: check the structs
against `c-api.h` when that package changes). The music file is kept in the same `media` pieces, after those of the video, and plays in
place of the video's sound in the lines the student sings. `who` 2: both together. No line has a singer (`who` -1) until the students choose; that stays on their phone.
`lib/places.dart`: the cartoon's places and small things, picked from the words of each line; an admin can choose another (`place` in the line).

## Try it on Android before a release
Code that only runs on a phone (video, sound, `Videos.kt`, sherpa) must be run in a release build on an emulator before it is offered: unit tests
do not see it, and a debug build hides what R8 breaks. `EMULATOR=1 flutter build apk --release --target-platform android-x64 -t tool/try_song.dart`
prepares `files/song.mp4` with the models in `files/speech` and logs `TRY` lines. Without KVM it is slow: use a clip of 9 seconds.

## Ranking
`ranking` without a level adds all levels up (`ranks/{level}`). Students see the first three places and their own; admins see every student,
those without points last. The honor board (a tab of the student, with Levels and Dedication) is the top three of all levels together.

## Levels page
Admins edit or delete a level with a long press. A deleted level stays 30 days in `settings/levels` under `deleted` (`withoutLevel`, `withLevelBack`
in `course.dart`); its lectures, media and grades are never removed from the server. Save the whole course map, or that list is lost.

## The Joker (cards with sounds)
The third part of a lecture (`lib/joker.dart`): one picture with numbered cards, saved in the lecture doc as `joker.page` = {picture, spots, sounds};
`picture` and each sound are files in `media` (`fetchMedia`). `lib/picture.dart` gives the picture the colours of the grades page and finds the
cards by itself: dark round badges, the framed paper under each, the number read with the shapes in `lib/digits.dart`. An admin can correct a number
or draw a card by hand. Sound files are chosen with `Sounds.kt`.

## Lecture page
`lib/skills.dart`: one card for each part of a lecture (`Skill`), with a drawn picture of what happens in it. A new part needs a name, a line and a picture there.

## Cartoon people
`looks` in `lib/cartoon.dart`; scenes keep positions in that list, so only add at the end. `flutter test tool/people_sheet.dart` draws all of them in `build/people.png`.

## Lines under a video
A tapped word plays and the video goes on from there (`say(goOn: true)`); the loudspeaker of a line, with the video stopped, says only that line.
`WholeList` (`lib/whole.dart`): the owner does not want lines cut by the video. A line that no longer fits shrinks away, and the list always stops with a whole line on top.

## Puzzle
`lib/puzzle.dart`. An admin writes words in any lecture and `makePuzzle` hides them (a third across, a third down, a third diagonal, each word once); saved in the lecture doc as `puzzle.page` = {rows, words, made}.
Level 1 lecture 1 has the puzzle of the book (`_puzzles`) until an admin saves another. Words in `_drawn` show their picture, `assets/images/puzzle/<word>.webp`.
Found words stay on the phone (`saveParts`).

## Dedication
One screen, never scrolling (the owner asked): drawn 390 wide and scaled in `lib/dedication.dart`. The owner chose the medal with laurel out of five designs. A student sees it by itself only once, the first time they get in (`DedicationWelcome`: 25 seconds, a button from the tenth; `celebrate` with level 0 remembers it).

## Sounds and voice
`lib/sounds.dart` and `Voice.kt`: small sounds from `res/raw` (made for this app, follow the ringer) and English words said by the phone's own text-to-speech, without internet. One button turns
both off (kept on the phone); the speaker on a card always works. An English word is never said before it is shown. Try it on an emulator with `tool/try_voice.dart`.

## Hard words
`lib/hard.dart`: in Joker Rush a student says "Not yet" or "I knew it" after each answer. A missed word comes back 5-12 cards later and is kept on the phone (`saveSingers('hard-<uid>')`, all lectures
together) until it was known twice. `RushScreen.hard` practices them: from Joker Rush for one lecture, from the student's first page for all. No answer: nothing is written down.

## Opening
`lib/opening.dart`: when the app starts a curtain opens on the first page, once `Gate` sets `stageReady` (4 seconds at the latest). Tests of other things turn it off (`showOpening`).

## Certificate
`lib/certificate.dart`: `CertificateScreen`, from the congratulations of a finished level. The stage design was chosen by the owner out of five. Saved to photos or sent through `Device.certificate` (students cannot take screenshots). Its date is the first day this phone congratulated them.

## Song names
Students write the two singers' names in a song; kept on the phone (`saveSingers`), an empty one falls back to the admin's.

## Joker Rush
The fourth part of a lecture (`lib/rush.dart`): words with their Arabic meaning in the lecture doc as `rush.page` = {words: [{en, ar}], all, made}. 3 seconds to answer, then the answer
shows by itself; no grades. Order and language are random each time, never alternating (the owner asked for no pattern).
Every word has its turn before any comes again: the words already asked stay on the phone for each person and lecture (`saveSingers('rush-...')`), so the next visit goes on with the others. The pages are playing cards that turn over (chosen by the owner out of five designs), on a loose pile of ten that gets lower and then is replaced by ten more. No number of cards or words is shown to the player (the owner asked).
The questions are in both languages, so Arabic is allowed there.
The admin writes both languages; the app never guesses a meaning (the owner asked). `all` is what the admin wrote; `words`, for students, leaves out what any
lecture before it has, in all levels, in the order of the course. `tidyRush` puts every lecture right after a change of words, levels or lecture counts.

## Without internet
`_fetchLectures` in `offline.dart` puts the record and every lecture of a student's open levels on the phone after the status is read, at most every 6 hours, so pages work before they were ever opened. Videos and sounds are not fetched ahead.
