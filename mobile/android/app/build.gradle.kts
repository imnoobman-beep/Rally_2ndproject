import java.security.MessageDigest
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
}

// Flutter passes --dart-define values as a comma-separated base64 list.
val kakaoNativeKey = (findProperty("dart-defines") as? String).orEmpty()
    .split(",")
    .mapNotNull { encoded ->
        runCatching { String(Base64.getDecoder().decode(encoded), Charsets.UTF_8) }.getOrNull()
    }
    .firstOrNull { it.startsWith("RALLY_KAKAO_NATIVE_KEY=") }
    ?.substringAfter("=")
    .orEmpty()

android {
    namespace = "com.example.rally_mobile"
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.rally_mobile"
        manifestPlaceholders["rallyKakaoScheme"] = "kakao" +
            (kakaoNativeKey.ifBlank { "unconfigured" })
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

    val teamPassword = providers.environmentVariable("RALLY_TEAM_PASSWORD").orNull
    // Explicit opt-in for local phone demos only; production/team releases retain team signing.
    val localDemoSigning = providers.environmentVariable("RALLY_LOCAL_DEMO_SIGNING").orNull == "true"
    signingConfigs {
        if (!teamPassword.isNullOrEmpty()) {
            create("team") {
                storeFile = file(System.getProperty("user.home") + "/.android/rally-team/team.p12")
                storePassword = teamPassword
                keyAlias = "rally-team"
                keyPassword = teamPassword
                storeType = "PKCS12"
            }
        }
    }
    buildTypes {
        release {
            // ONNX Runtime uses JNI class/member lookups that must survive R8.
            proguardFiles("proguard-rules.pro")
            signingConfig = if (localDemoSigning) signingConfigs.getByName("debug")
                else signingConfigs.findByName("team")
        }
    }
    tasks.matching { it.name == "preReleaseBuild" }.configureEach {
        doFirst {
            check(localDemoSigning || !teamPassword.isNullOrEmpty()) {
                "Set RALLY_TEAM_PASSWORD for a team release, or explicitly enable local demo signing"
            }
            check(file("google-services.json").isFile) { "Firebase configuration missing" }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.20.0")
    implementation("com.navercorp.nid:oauth:6.0.0")
}

flutter {
    source = "../.."
}

// Update these digests only when intentionally replacing the validated model files.
val poseDigests = mapOf(
    "pose_lite.onnx" to "19e393280641b5d21b5eb9e3b09efa080a3b3879881fc71cb587ade51bce695e",
    "pose.onnx" to "d915658e4394251b8846d8ba6bcfcb267e3dfc002cf6bf4cac65258dc28ddcf6"
)
val verifyPoseModels by tasks.registering {
    val assetsDir = layout.projectDirectory.dir("src/main/assets")
    inputs.files(poseDigests.keys.map { assetsDir.file(it) })
    doLast {
        poseDigests.forEach { (name, expected) ->
            val bytes = assetsDir.file(name).asFile.readBytes()
            val actual = MessageDigest.getInstance("SHA-256")
                .digest(bytes).joinToString("") { "%02x".format(it) }
            check(actual == expected) { "Invalid ONNX asset: $name. Restore the original binary before building." }
        }
    }
}
tasks.named("preBuild") { dependsOn(verifyPoseModels) }
