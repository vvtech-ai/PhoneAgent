plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val inviteEnvironment = System.getenv("PHONEAGENT_ANDROID_ENV") ?: "dev"
require(inviteEnvironment in setOf("dev", "test", "pro")) { "Invalid invitation build environment" }
val publicApplicationId = providers.gradleProperty("phoneagent.applicationId").orElse("org.example.phoneagent").get()
val inviteHost = providers.gradleProperty("phoneagent.inviteHost").orElse("invite.example.invalid").get()
val inviteScheme = providers.gradleProperty("phoneagent.inviteScheme").orElse("phoneagent-demo").get()

android {
    namespace = "com.vvtech.aiassistant"
    // Preserve the approved Android API baseline across Flutter SDK upgrades.
    compileSdk = 35
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    packaging {
        // Vendor packed ELF files must remain byte-identical to the approved SDK.
        jniLibs.keepDebugSymbols += setOf("**/libaliyunaf.so", "**/libfacedevice.so",
            "**/libAPSE_8.0.0.so", "**/libAPSE_J.so", "**/libtoyger.so", "**/libzkfv_tj.so",
            "**/libvvCryptoJni.so", "**/libvvCryptoModuleAndroid.so", "**/libway.so",
            "**/libdataweway.so", "**/libSdkHelper_weway.so", "**/libSdkHelper_weway-x86.so")
    }

    defaultConfig {
        applicationId = publicApplicationId
        manifestPlaceholders["appDisplayName"] = "PhoneAgent"
        manifestPlaceholders["inviteHost"] = inviteHost
        manifestPlaceholders["inviteScheme"] = inviteScheme
        minSdk = 26
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
        }
        release {
            // Production signing and legacy-data migration are a later gate.
            signingConfig = null
        }
    }
}

// Flutter 3.32 copies build types into plugin libraries. Set the application
// variant ID directly so applicationIdSuffix cannot leak into library variants.
androidComponents {
    onVariants(selector().all()) { variant ->
        if (variant.buildType == "debug" || variant.buildType == "profile") {
            variant.applicationId.set("$publicApplicationId.demo")
        }
    }
}

apply(from = rootProject.file("trusted-caller.gradle"))

flutter {
    source = "../.."
}

dependencies {
    // Android-only payment dependency; never registered as a shared Flutter plugin.
    implementation("com.alipay.sdk:alipaysdk-android:15.8.42")
    testImplementation("junit:junit:4.13.2")
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation(fileTree("libs/identity") { include("*.aar") })
    implementation(fileTree("libs/trusted_caller") { include("*.aar") })
    implementation(files("libs/trusted_caller/runtime/sdk.jar"))
    implementation("com.google.android.material:material:1.9.0")
    // Same third-party versions as the approved v65 Android SDK integration.
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.alibaba:fastjson:2.0.31")
    // Fixed Android reference: SDK floating identity/avatars call Glide directly.
    implementation("com.github.bumptech.glide:glide:4.15.0")
    annotationProcessor("com.github.bumptech.glide:compiler:4.15.0")
}

val checkLicensedSdks = tasks.register("checkLicensedSdks") {
    doLast {
        val missing = listOf("identity", "trusted_caller").filter {
            fileTree("libs/$it") { include("*.aar") }.isEmpty
        }
        if (missing.isNotEmpty() || !file("libs/trusted_caller/runtime/sdk.jar").isFile) {
            throw GradleException("请按 README 提供获授权的实人认证和可信来电 SDK。")
        }
    }
}
tasks.matching { it.name == "preBuild" }.configureEach { dependsOn(checkLicensedSdks) }
