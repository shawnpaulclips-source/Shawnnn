plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.shawnpaul.godhand"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.shawnpaul.godhand"
        minSdk = 32
        targetSdk = 32
        versionCode = 3
        versionName = "0.3.0"
        ndk { abiFilters += "arm64-v8a" }
    }
    buildTypes {
        release {
            // Debuggable code runs far slower on the headset. Same key as debug builds, so either installs over the other.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
    androidResources { noCompress += listOf("br", "") }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    lint { disable += "ExpiredTargetSdkVersion"; checkReleaseBuilds = false }
}

val spatial = "0.15.0"
dependencies {
    implementation("com.meta.spatial:meta-spatial-sdk:$spatial")
    implementation("com.meta.spatial:meta-spatial-sdk-toolkit:$spatial")
    implementation("com.meta.spatial:meta-spatial-sdk-vr:$spatial")
    implementation("org.brotli:dec:0.1.2")
    testImplementation("junit:junit:4.13.2")
}
