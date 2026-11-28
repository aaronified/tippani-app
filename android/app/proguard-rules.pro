# Release builds are shrunk by R8. WorkManager (the transcription job) opens its Room database by reflection,
# through the generated WorkDatabase_Impl's no-argument constructor; without this rule R8 removes it and the app
# crashes in its startup provider before any screen opens. Debug builds are not shrunk, so only a release build
# shows it.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }
