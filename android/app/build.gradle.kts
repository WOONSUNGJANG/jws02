plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

import java.util.Properties

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.jws_alarm"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    lint {
        // Windows에서 lint-cache 파일 잠김으로 릴리즈 빌드가 깨지는 경우가 있어
        // 릴리즈용 vital lint를 비활성화한다.
        checkReleaseBuilds = false
        abortOnError = false
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.jws_alarm"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val storeFilePath = (keystoreProperties["storeFile"] ?: "").toString()
                storeFile = file(storeFilePath)
                storePassword = (keystoreProperties["storePassword"] ?: "").toString()
                keyAlias = (keystoreProperties["keyAlias"] ?: "").toString()
                keyPassword = (keystoreProperties["keyPassword"] ?: "").toString()
            }
        }
    }

    buildTypes {
        release {
            // key.properties가 있으면 정식 릴리즈 키로 서명, 없으면 debug 키로 fallback
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // ML Kit 등 일부 라이브러리가 R8에서 클래스 누락 경고로 실패할 수 있어 규칙 추가.
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // google_mlkit_text_recognition 은 한국어/일본어/중국어 등을 compileOnly 로 잡기 때문에
    // 실제 사용 스크립트는 앱에서 구현 의존성을 추가해야 런타임 크래시가 안 납니다.
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
    // Digital Ink Recognition (handwriting) - Korean/English 모델은 런타임에 다운로드됨
    implementation("com.google.mlkit:digital-ink-recognition:19.0.0")
}

flutter {
    source = "../.."
}
