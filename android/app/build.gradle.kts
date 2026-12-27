// <-- ДОБАВЬ ЭТИ ДВЕ СТРОКИ ИМПОРТА В САМОМ НАЧАЛЕ -->
import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Создаем объект для хранения свойств из файла key.properties
val keyProperties = Properties()
// Указываем путь к файлу. rootProject.file() ищет файл в папке /android
val keyPropertiesFile = rootProject.file("key.properties")
// Проверяем, существует ли файл, чтобы сборка не падала, если его нет
if (keyPropertiesFile.exists()) {
    // Если файл есть, загружаем из него данные
    keyProperties.load(FileInputStream(keyPropertiesFile))
}

android {
    // Убедись, что здесь твое пространство имен
    namespace = "com.pixelka.ai"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // 👇👇 ДОБАВЛЕНО: Включаем Desugaring (нужно для уведомлений) 👇👇
        isCoreLibraryDesugaringEnabled = true
    }

    signingConfigs {
        // Создаем конфигурацию подписи с именем "release"
        create("release") {
            keyAlias = keyProperties["keyAlias"] as String?
            keyPassword = keyProperties["keyPassword"] as String?
            // Проверяем, что путь к файлу ключа не пустой
            if (keyProperties["storeFile"] != null) {
                 storeFile = file(keyProperties["storeFile"] as String)
            }
            storePassword = keyProperties["storePassword"] as String?
        }
    }

    defaultConfig {
        // Убедись, что здесь твой ID приложения
        applicationId = "com.pixelka.ai"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Указываем, что для релиза нужно использовать нашу конфигурацию подписи "release"
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // === ВАЖНО: Добавляем зависимость для отслеживания установок (Install Referrer) ===
    implementation("com.android.installreferrer:installreferrer:2.2")

    // Обновляем нативный Yandex Mobile Ads SDK до 8.8.1 поверх 8.8.0 из Flutter-плагина
    implementation("com.yandex.android:mobileads:8.8.1")

    // 👇👇 ДОБАВЛЕНО: Библиотека для Desugaring (нужно для уведомлений) 👇👇
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}