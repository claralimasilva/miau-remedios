
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProps = Properties()
val signingFile = rootProject.file("key.properties")

if (signingFile.exists()) {
    signingFile.inputStream().use { signingProps.load(it) }
}

val combinedAlarmDir = layout.buildDirectory.dir("generated/miauAlarm/res")
val alarmSource = rootProject.file("../android-res/raw")
val combineScript = rootProject.file("../scripts/combinar_alarmes.py")
val generateCombinedAlarm by tasks.registering(Exec::class) {
    val output = combinedAlarmDir.map { it.file("raw/miau_alarme_com_miau.wav") }
    inputs.files(alarmSource.resolve("miau_alerta.wav"), alarmSource.resolve("miau_alarme.wav"), combineScript)
    outputs.file(output)
    doFirst { output.get().asFile.parentFile.mkdirs() }
    commandLine("python3", combineScript.absolutePath, alarmSource.absolutePath, output.get().asFile.absolutePath)
}

android {
    sourceSets.getByName("main").res.srcDir(combinedAlarmDir)
    namespace = "com.example.remedios_da_clara"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.example.remedios_da_clara"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (signingFile.exists()) {
                storeFile = rootProject.file(signingProps.getProperty("storeFile"))
                storePassword = signingProps.getProperty("storePassword")
                keyAlias = signingProps.getProperty("keyAlias")
                keyPassword = signingProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// Generate the combined WAV for both local builds and CI.
tasks.named("preBuild") { dependsOn(generateCombinedAlarm) }
