# Release builds are shrunk by R8. WorkManager (the transcription job) opens its Room database by reflection,
# through the generated WorkDatabase_Impl's no-argument constructor; without this rule R8 removes it and the app
# crashes in its startup provider before any screen opens. Debug builds are not shrunk, so only a release build
# shows it.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }

# sherpa-onnx (Tippani's own speech model). Its native library finds these classes and their fields and methods by name
# (JNI), so R8 must not rename or remove them. The AAR carries no rules of its own.
-keep class com.k2fsa.sherpa.onnx.** { *; }
