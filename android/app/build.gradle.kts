plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
}

// ---------------------------------------------------------------------------
// Release versioning
// CI passes -PversionName=<tag without v> and optionally -PversionCode=<n>.
// Local builds fall back to the values below.
// ---------------------------------------------------------------------------
val fallbackVersionName = "2.0.0"

fun deriveVersionCode(name: String): Int {
    val parts = name.substringBefore("-").split(".").mapNotNull { it.toIntOrNull() }
    val major = parts.getOrNull(0) ?: 0
    val minor = parts.getOrNull(1) ?: 0
    val patch = parts.getOrNull(2) ?: 0
    return (major * 10000 + minor * 100 + patch).coerceAtLeast(1)
}

val releaseVersionName: String =
    (project.findProperty("versionName") as String?)?.removePrefix("v")?.trim()
        ?.takeIf { it.isNotEmpty() } ?: fallbackVersionName

val releaseVersionCode: Int =
    (project.findProperty("versionCode") as String?)?.toIntOrNull()
        ?: deriveVersionCode(releaseVersionName)

val releaseKeystoreFile = file("release-keystore.jks")
if (!releaseKeystoreFile.exists()) {
    logger.warn(
        "release-keystore.jks not found: release APKs will be signed with the debug key. " +
            "Set ANDROID_KEYSTORE_BASE64 / ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS / " +
            "ANDROID_KEY_PASSWORD in CI for a production signature."
    )
}

android {
    namespace = "com.aichat.mobile"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.aichat.mobile"
        minSdk = 26
        targetSdk = 35
        versionCode = releaseVersionCode
        versionName = releaseVersionName
    }

    signingConfigs {
        if (releaseKeystoreFile.exists()) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = if (releaseKeystoreFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // Keeps CI builds installable; replace with the release key for production.
                signingConfigs.getByName("debug")
            }
        }
    }

    // Only two ABIs are shipped: modern phones (arm64-v8a) and older 32-bit phones (armeabi-v7a).
    splits {
        abi {
            isEnable = true
            reset()
            include("arm64-v8a", "armeabi-v7a")
            isUniversalApk = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.09.03")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.9.2")
    implementation("androidx.navigation:navigation-compose:2.8.1")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.6")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.6")

    // Room SQLite
    val roomVersion = "2.6.1"
    implementation("androidx.room:room-runtime:$roomVersion")
    implementation("androidx.room:room-ktx:$roomVersion")
    ksp("androidx.room:room-compiler:$roomVersion")

    // Networking & SSE Streaming
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.squareup.okhttp3:okhttp-sse:4.12.0")

    // Encrypted .AIPack ZIP (AES-256)
    implementation("net.lingala.zip4j:zip4j:2.11.5")

    // Android Keystore & Secure Storage
    implementation("androidx.security:security-crypto:1.1.0-alpha06")

    // QR Code Generation & On-Device Translation (Accessibility)
    implementation("com.google.zxing:core:3.5.3")
    implementation("com.google.mlkit:translate:17.0.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.8.1")

    // Background Work (Notifications & Periodic Tasks)
    implementation("androidx.work:work-runtime-ktx:2.9.1")
}
