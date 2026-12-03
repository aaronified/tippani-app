import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// sherpa-onnx (Apache-2.0) runs Tippani's own speech model (ADR-0051, ADR-0052). Its AAR is 52 MB with four CPU types and is
// not in git: this task downloads the pinned release into libs/ (git-ignored) and checks its SHA-256, before anything
// that uses it is built. To move to another release change both lines and measure again.
val sherpaVersion = "2.0.3"
val sherpaSha256 = "4c766e2e74c9d33d595338c21fe3b305c73ba45d47e96a235675c33142a2ec50"
val sherpaAar = layout.projectDirectory.file("libs/sherpa-onnx-$sherpaVersion.aar").asFile

fun sha256Of(file: File): String =
    MessageDigest.getInstance("SHA-256").also { md ->
        file.inputStream().use { input ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                md.update(buffer, 0, n)
            }
        }
    }.digest().joinToString("") { "%02x".format(it) }

val fetchSherpaOnnx = tasks.register("fetchSherpaOnnx") {
    description = "Downloads the pinned sherpa-onnx AAR into android/app/libs and checks its SHA-256."
    outputs.file(sherpaAar)
    doLast {
        if (sherpaAar.isFile && sha256Of(sherpaAar) == sherpaSha256) return@doLast
        sherpaAar.parentFile.mkdirs()
        val part = File(sherpaAar.path + ".part")
        val url = "https://github.com/k2-fsa/sherpa-onnx/releases/download/v$sherpaVersion/sherpa-onnx-$sherpaVersion.aar"
        var attempt = 0
        while (true) {
            attempt++
            try {
                URI(url).toURL().openStream().use { input -> part.outputStream().use { input.copyTo(it) } }
                break
            } catch (e: java.io.IOException) {
                if (attempt >= 3) throw GradleException("Could not download $url: ${e.message}", e)
            }
        }
        val got = sha256Of(part)
        if (got != sherpaSha256) {
            part.delete()
            throw GradleException("sherpa-onnx AAR has SHA-256 $got, expected $sherpaSha256")
        }
        sherpaAar.delete()
        part.renameTo(sherpaAar)
    }
}

android {
    namespace = "io.github.aaronified.tippani"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // ota_update's own build needs core library desugaring of the app (the update installer)
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.aaronified.tippani"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // Flutter shrinks release builds with R8; these are the keep rules the libraries do not carry.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

// The speech engine adds about 33 MB for arm64, more for each other CPU type. The release APK keeps arm64-v8a only: the 32-bit and x86_64 builds of Flutter,
// sherpa-onnx and the other native libraries are left out (ADR-0052). It is done here, per variant, because Flutter's own plugin
// resets abiFilters from the --target-platform it is given (all three, for a plain release build). Debug keeps every type the
// build asks for, so the emulator (x86_64) can run the model.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // The native player (see src/main/kotlin/io/github/aaronified/tippani/listen/README.md).
    val media3 = "1.8.0"
    implementation("androidx.media3:media3-exoplayer:$media3")
    implementation("androidx.media3:media3-exoplayer-hls:$media3")
    implementation("androidx.media3:media3-session:$media3")
    implementation("androidx.media3:media3-common:$media3")
    implementation("androidx.media3:media3-datasource-okhttp:$media3")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("com.google.guava:guava:33.4.0-android")
    // The transcription job (charging and battery constraints). 2.10.1 is from January 2025.
    implementation("androidx.work:work-runtime-ktx:2.10.1")

    // Tippani's own speech model. The AAR is fetched by fetchSherpaOnnx; it holds the Kotlin classes and the native
    // libraries (sherpa-onnx and the onnxruntime it bundles).
    implementation(files(sherpaAar).builtBy(fetchSherpaOnnx))

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.9.0")
    testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
    // Android's own org.json is a stub on the JVM.
    testImplementation("org.json:json:20240303")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
