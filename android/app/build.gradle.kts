import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// `--dart-define`/`--dart-define-from-file` 값은 Flutter 가 base64 로 묶어 dart-defines 프로퍼티로 넘겨준다.
// Dart 코드와 manifest 가 같은 카카오 앱 키를 쓰도록 여기서 풀어 읽는다.
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.map { String(Base64.getDecoder().decode(it)) }
        ?.mapNotNull { entry ->
            val parts = entry.split("=", limit = 2)
            if (parts.size == 2) parts[0] to parts[1] else null
        }
        ?.toMap()
        ?: emptyMap()

// 업로드 키 정보. 저장소에 올리지 않으며, android/key.properties.example 을 복사해서 만든다.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.reader(Charsets.UTF_8).use { load(it) }
}

android {
    namespace = "com.onharu.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications 의 예약 알림이 java.time 을 쓰므로 desugaring 이 필요합니다.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Play 업로드 후에는 바꿀 수 없고, Kakao Developers 의 Android 플랫폼 등록값과 같아야 합니다.
        applicationId = "com.onharu.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 카카오계정 로그인 후 앱으로 돌아오는 스킴(kakao{네이티브 앱 키}://oauth)에 쓴다.
        manifestPlaceholders["kakaoNativeAppKey"] = dartDefines["KAKAO_NATIVE_APP_KEY"] ?: ""
    }

    signingConfigs {
        if (!keystoreProperties.isEmpty) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // key.properties 가 없는 PC 에서도 `flutter run --release` 는 되도록 디버그 키로 서명한다.
            // 스토어에 올릴 파일은 tool/build_release.sh 로 만들고, 이 스크립트는 업로드 키가 없으면 멈춘다.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    testImplementation("junit:junit:4.13.2")
    // 단위 테스트의 android.jar 에는 org.json 이 비어 있어 따로 넣는다.
    testImplementation("org.json:json:20250517")
}
