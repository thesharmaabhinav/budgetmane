import com.android.build.api.artifact.SingleArtifact
import com.android.build.api.variant.FilterConfiguration
import java.util.Properties
import javax.xml.parsers.DocumentBuilderFactory
import org.w3c.dom.Element

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Flavors that opt into the `src/sms/` source set. Epic 3 adds a flavor here when it
// wires `src/sms/`; READ_SMS in any other flavor's release manifest fails the build.
val smsFlavors = setOf<String>()

// Release signing (AD-13, ported from GymMane). The release workflow writes
// `android/key.properties` from GitHub Secrets, with the keystore outside the workspace;
// it is gitignored and never committed. Without it, release builds keep the debug key
// (local builds and build.yml).
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        // UTF-8, not the ISO-8859-1 stream default: CI writes the file as UTF-8.
        keystorePropertiesFile.reader(Charsets.UTF_8).use { load(it) }
    }
}

fun keystoreProperty(name: String): String =
    keystoreProperties.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("${keystorePropertiesFile.path} has no $name")

// Per-ABI versionCode = flutter.versionCode * 10 + abi (AD-13, GymMane's codes). Flutter's
// own `abi * 1000 + code` override is off (`force-version-code-ignoring-abi` in
// gradle.properties); universal (non-split) outputs keep flutter.versionCode.
val abiCodes = mapOf("armeabi-v7a" to 1, "arm64-v8a" to 2, "x86_64" to 3)

android {
    namespace = "com.budgetmane.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.budgetmane.app"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // One distribution flavor. `src/sms/` is not wired into any source set yet (Epic 3).
    // A flavor opts into `src/sms/` (and so into READ_SMS) by being listed in `smsFlavors`.
    flavorDimensions += "distribution"
    productFlavors {
        create("fdroid") {
            dimension = "distribution"
        }
    }

    // F-Droid rejects the Google-encrypted dependency metadata block.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                val keystore = file(keystoreProperty("storeFile"))
                if (!keystore.isFile) {
                    throw GradleException(
                        "Release keystore ${keystore.path} (storeFile in " +
                            "${keystorePropertiesFile.path}) does not exist",
                    )
                }
                storeFile = keystore
                storePassword = keystoreProperty("storePassword")
                keyAlias = keystoreProperty("keyAlias")
                keyPassword = keystoreProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// AD-10: every release build checks its merged manifest. It fails if the manifest asks for
// INTERNET, or for READ_SMS (or another SMS permission) when its flavor has not opted into
// `src/sms/`.
abstract class CheckReleaseManifestTask : DefaultTask() {
    @get:InputFile
    abstract val mergedManifest: RegularFileProperty

    @get:OutputFile
    abstract val checkedManifest: RegularFileProperty

    @get:Input
    abstract val variantName: Property<String>

    @get:Input
    abstract val smsOptedIn: Property<Boolean>

    // The SMS permission family; only flavors in `smsFlavors` may declare any of it.
    private val smsPermissions = setOf(
        "android.permission.READ_SMS",
        "android.permission.RECEIVE_SMS",
        "android.permission.SEND_SMS",
        "android.permission.RECEIVE_MMS",
        "android.permission.RECEIVE_WAP_PUSH",
    )

    @TaskAction
    fun check() {
        val manifest = mergedManifest.get().asFile
        val document = DocumentBuilderFactory.newInstance()
            .apply { isNamespaceAware = true }
            .newDocumentBuilder()
            .parse(manifest)
        val permissions = listOf("uses-permission", "uses-permission-sdk-23").flatMap { tag ->
            val nodes = document.getElementsByTagName(tag)
            (0 until nodes.length).map {
                (nodes.item(it) as Element)
                    .getAttributeNS("http://schemas.android.com/apk/res/android", "name")
            }
        }
        val application = document.getElementsByTagName("application").item(0) as Element?
        val allowBackup = application
            ?.getAttributeNS("http://schemas.android.com/apk/res/android", "allowBackup")
        val forbidden = buildList {
            if (allowBackup != "false") {
                add("<application> without android:allowBackup=\"false\" (Auto Backup must stay off)")
            }
            if ("android.permission.INTERNET" in permissions) {
                add("android.permission.INTERNET (AD-10: no release build may use the network)")
            }
            if (!smsOptedIn.get()) {
                permissions.filter { it in smsPermissions }.forEach {
                    add("$it (the flavor is not listed in smsFlavors)")
                }
            }
        }
        if (forbidden.isNotEmpty()) {
            throw GradleException(
                "The merged ${variantName.get()} manifest declares forbidden permissions:\n" +
                    forbidden.joinToString("\n") { "  - $it" } +
                    "\nManifest: ${manifest.path}",
            )
        }
        manifest.copyTo(checkedManifest.get().asFile, overwrite = true)
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        val check = tasks.register<CheckReleaseManifestTask>(
            "verify${variant.name.replaceFirstChar { it.uppercase() }}Permissions",
        ) {
            variantName.set(variant.name)
            smsOptedIn.set(variant.productFlavors.any { (_, flavor) -> flavor in smsFlavors })
        }
        variant.artifacts.use(check)
            .wiredWithFiles(
                CheckReleaseManifestTask::mergedManifest,
                CheckReleaseManifestTask::checkedManifest,
            )
            .toTransform(SingleArtifact.MERGED_MANIFEST)
    }

    // Split APKs (`--split-per-abi`) get flutter.versionCode * 10 + abi.
    onVariants { variant ->
        variant.outputs.forEach { output ->
            val abi = output.filters
                .find { it.filterType == FilterConfiguration.FilterType.ABI }
                ?.identifier
            val abiCode = abiCodes[abi]
            if (abiCode != null) {
                output.versionCode.set(flutter.versionCode * 10 + abiCode)
            }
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
