
import java.util.Properties
import javax.inject.Inject
import org.gradle.api.DefaultTask
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.tasks.InputFile
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProps = Properties()
val signingFile = rootProject.file("key.properties")

if (signingFile.exists()) {
    signingFile.inputStream().use { signingProps.load(it) }
}

// Register generated resources through the AGP Variant API. AGP 9 rejects
// Provider instances in the legacy Android SourceSet API.
abstract class GenerateCombinedAlarmTask : DefaultTask() {
    @get:InputFile
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val meowFile: RegularFileProperty

    @get:InputFile
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val alarmFile: RegularFileProperty

    @get:InputFile
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val combineScript: RegularFileProperty

    @get:OutputDirectory
    abstract val outputDirectory: DirectoryProperty

    @get:Inject
    abstract val execOperations: ExecOperations

    @TaskAction
    fun generate() {
        val output = outputDirectory.file("raw/miau_alarme_com_miau.wav").get().asFile
        output.parentFile.mkdirs()
        val source = meowFile.get().asFile.parentFile
        check(alarmFile.get().asFile.parentFile == source) { "Alarm WAV files must share a directory" }
        execOperations.exec {
            commandLine("python3", combineScript.get().asFile.absolutePath,
                source.absolutePath, output.absolutePath)
        }.assertNormalExitValue()
    }
}

val alarmSource = rootProject.file("../android-res/raw")
val alarmCombineScript = rootProject.file("../scripts/combinar_alarmes.py")

androidComponents {
    onVariants(selector().all()) { variant ->
        val generator = tasks.register<GenerateCombinedAlarmTask>(
            "generate${variant.name.replaceFirstChar { it.uppercaseChar() }}CombinedAlarm"
        ) {
            meowFile.set(alarmSource.resolve("miau_alerta.wav"))
            alarmFile.set(alarmSource.resolve("miau_alarme.wav"))
            combineScript.set(alarmCombineScript)
        }
        // AGP assigns an independent output directory to each variant and
        // wires the resource processing task to its generator automatically.
        variant.sources.res?.addGeneratedSourceDirectory(
            generator, GenerateCombinedAlarmTask::outputDirectory
        )
    }
}

android {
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

