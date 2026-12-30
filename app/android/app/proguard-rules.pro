# Merging these classes puts code for Android 12 where older phones run it: making the small copy of a
# video closed the app there (LogSessionId). tool/try_song.dart shows it on an Android 11 emulator.
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
