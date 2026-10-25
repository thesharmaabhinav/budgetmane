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

// Flavors that opt into the `src/notify/` source set (AD-9 Flavors): the notification
// listener, its manifest (service + SENDTO smsto <queries>) and the `budgetmane/sms`
// channels. It is the one source of `BuildConfig.HAS_NOTIFY`; Dart keeps no flavor list.
// Every other flavor compiles `src/noNotify/` and must not declare the listener.
val notifyFlavors = setOf("fdroid")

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
        // The pubspec build number (`+N`), read by About over `budgetmane/platform`.
        // `versionCode` is replaced per ABI below (`code × 10 + abi`), so it is not it.
        buildConfigField("int", "BUILD_NUMBER", flutter.versionCode.toString())
    }

    buildFeatures {
        buildConfig = true
    }

    // One distribution flavor. A flavor opts into `src/notify/` by being listed in
    // `notifyFlavors`; no flavor ever declares an SMS permission (AD-10).
    flavorDimensions += "distribution"
    productFlavors {
        create("fdroid") {
            dimension = "distribution"
        }
    }
    productFlavors.configureEach {
        buildConfigField("boolean", "HAS_NOTIFY", (name in notifyFlavors).toString())
    }

    // `src/notify/` (listener, store, channels, manifest) for notify flavors, and the
    // no-op `FlavorChannels` in `src/noNotify/` for the rest. A source set has one
    // manifest, so a notify flavor's manifest is `src/notify/AndroidManifest.xml`.
    sourceSets {
        productFlavors.forEach { flavor ->
            getByName(flavor.name) {
                if (flavor.name in notifyFlavors) {
                    java.srcDir("src/notify/kotlin")
                    manifest.srcFile("src/notify/AndroidManifest.xml")
                } else {
                    java.srcDir("src/noNotify/kotlin")
                }
            }
        }
        // The Story 3.8 spike trigger (`DebugHooks`) is compiled only into debug variants
        // of notify flavors; profile and release get the no-op.
        val buildTypeNames = buildTypes.map { it.name }.toSet() + setOf("debug", "profile", "release")
        notifyFlavors.forEach { flavor ->
            buildTypeNames.forEach { type ->
                maybeCreate(flavor + type.replaceFirstChar { it.uppercase() }).java.srcDir(
                    if (type == "debug") "src/notifyDebug/kotlin" else "src/notifyNonDebug/kotlin",
                )
            }
        }
    }

    // The Kotlin JVM tests (AD-13) read the shared sender vector at the repo root.
    testOptions {
        unitTests.all { test ->
            val vector = rootProject.file("../test/fixtures/sender_normalisation.yaml")
            // An input, so editing the vector re-runs the tests.
            test.inputs.file(vector)
            test.systemProperty("budgetmane.senderVector", vector.absolutePath)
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

// AD-10: every release build checks its merged manifest (`verify<Variant>Permissions`).
// It fails when the manifest:
//   - asks for INTERNET or any SMS permission;
//   - lacks allowBackup="false", dataExtractionRules or fullBackupContent, or a
//     referenced XML file lacks an explicit <exclude> for every domain in every mode;
//   - declares a notification listener in a flavor outside `notifyFlavors`;
//   - is in `notifyFlavors` and lacks the SENDTO smsto <queries> entry.
abstract class CheckReleaseManifestTask : DefaultTask() {
    @get:InputFile
    abstract val mergedManifest: RegularFileProperty

    @get:OutputFile
    abstract val checkedManifest: RegularFileProperty

    @get:Input
    abstract val variantName: Property<String>

    @get:Input
    abstract val notifyOptedIn: Property<Boolean>

    // The variant's res directories, where `@xml/...` references resolve.
    @get:InputFiles
    abstract val resDirectories: ConfigurableFileCollection

    private val androidNs = "http://schemas.android.com/apk/res/android"

    private val smsPermissions = setOf(
        "android.permission.READ_SMS",
        "android.permission.RECEIVE_SMS",
        "android.permission.SEND_SMS",
        "android.permission.RECEIVE_MMS",
        "android.permission.RECEIVE_WAP_PUSH",
    )

    // Every backup domain; each mode must exclude all of them.
    private val backupDomains = setOf(
        "root", "file", "database", "sharedpref", "external",
        "device_root", "device_file", "device_database", "device_sharedpref",
    )

    private val extractionModes =
        listOf("cloud-backup", "device-transfer", "cross-platform-transfer")

    private fun parse(file: File) = DocumentBuilderFactory.newInstance()
        .apply { isNamespaceAware = true }
        .newDocumentBuilder()
        .parse(file)

    private fun Element.children(tag: String): List<Element> =
        (0 until childNodes.length).map { childNodes.item(it) }
            .filterIsInstance<Element>()
            .filter { it.tagName == tag }

    private fun Element.androidAttr(name: String): String? =
        getAttributeNS(androidNs, name).takeIf { it.isNotEmpty() }

    // Domains excluded with path "." directly under [section].
    private fun excludedDomains(section: Element): Set<String> =
        section.children("exclude")
            .filter { it.getAttribute("path") == "." }
            .map { it.getAttribute("domain") }
            .toSet()

    // Problems with the `@xml/...` file [reference] named by android:[attribute].
    private fun checkBackupXml(
        attribute: String,
        reference: String?,
        check: (Element) -> List<String>,
    ): List<String> {
        if (reference == null) return listOf("<application> without android:$attribute")
        val name = reference.removePrefix("@xml/")
        if (name == reference) {
            return listOf("android:$attribute=\"$reference\" is not an @xml/ resource")
        }
        val files = resDirectories.files
            .map { File(it, "xml/$name.xml") }
            .filter { it.isFile }
        if (files.isEmpty()) return listOf("android:$attribute: res/xml/$name.xml not found")
        return files.flatMap { file ->
            check(parse(file).documentElement).map { "${file.path}: $it" }
        }
    }

    @TaskAction
    fun check() {
        val manifest = mergedManifest.get().asFile
        val root = parse(manifest).documentElement
        val permissions = listOf("uses-permission", "uses-permission-sdk-23").flatMap { tag ->
            root.children(tag).mapNotNull { it.androidAttr("name") }
        }
        val application = root.children("application").firstOrNull()
        val listeners = application?.children("service").orEmpty().filter { service ->
            service.androidAttr("permission") ==
                "android.permission.BIND_NOTIFICATION_LISTENER_SERVICE" ||
                service.children("intent-filter").any { filter ->
                    filter.children("action").any {
                        it.androidAttr("name") ==
                            "android.service.notification.NotificationListenerService"
                    }
                }
        }
        // <intent><action SENDTO/><data scheme="smsto"/></intent>: it makes the default
        // SMS app visible. A query for the SMS_DELIVER receiver does not (protected
        // broadcast; Story 3.8 spike).
        val hasSendToQuery = root.children("queries").any { queries ->
            queries.children("intent").any { intent ->
                intent.children("action").any {
                    it.androidAttr("name") == "android.intent.action.SENDTO"
                } && intent.children("data").any { it.androidAttr("scheme") == "smsto" }
            }
        }
        val problems = buildList {
            if ("android.permission.INTERNET" in permissions) {
                add("android.permission.INTERNET (AD-10: no release build may use the network)")
            }
            permissions.filter { it in smsPermissions }.forEach {
                add("$it (AD-10: no build may declare an SMS permission)")
            }
            if (application?.androidAttr("allowBackup") != "false") {
                add("<application> without android:allowBackup=\"false\" (Auto Backup must stay off)")
            }
            val rulesRef = application?.androidAttr("dataExtractionRules")
            addAll(
                checkBackupXml("dataExtractionRules", rulesRef) { rules ->
                    extractionModes.flatMap { mode ->
                        val sections = rules.children(mode)
                        if (sections.isEmpty()) {
                            listOf("no <$mode> section (a missing section enables that mode)")
                        } else {
                            sections.flatMap { section ->
                                (backupDomains - excludedDomains(section)).map {
                                    "<$mode> has no <exclude domain=\"$it\" path=\".\"/>"
                                }
                            }
                        }
                    }
                },
            )
            val fullRef = application?.androidAttr("fullBackupContent")
            addAll(
                checkBackupXml("fullBackupContent", fullRef) { rules ->
                    (backupDomains - excludedDomains(rules)).map {
                        "<full-backup-content> has no <exclude domain=\"$it\" path=\".\"/>"
                    }
                },
            )
            if (!notifyOptedIn.get()) {
                listeners.forEach {
                    add(
                        "notification listener ${it.androidAttr("name")} " +
                            "(the flavor is not listed in notifyFlavors)",
                    )
                }
            } else if (!hasSendToQuery) {
                add(
                    "no <queries> entry for android.intent.action.SENDTO with scheme smsto " +
                        "(getDefaultSmsPackage() returns null on API 30+ without it)",
                )
            }
        }
        if (problems.isNotEmpty()) {
            throw GradleException(
                "The merged ${variantName.get()} manifest breaks AD-10:\n" +
                    problems.joinToString("\n") { "  - $it" } +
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
            notifyOptedIn.set(
                variant.productFlavors.any { (_, flavor) -> flavor in notifyFlavors },
            )
            variant.sources.res?.all?.let { resDirectories.from(it) }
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

dependencies {
    // NotificationCompat.MessagingStyle and NotificationManagerCompat (AD-9). Pinned with
    // `strictly`: 1.19+ needs compileSdk 37.
    implementation("androidx.core:core") {
        version {
            strictly("1.18.0")
        }
    }
    // Kotlin JVM tests only (AD-13): JUnit and a YAML reader for the shared vector.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.yaml:snakeyaml:2.5")
}
