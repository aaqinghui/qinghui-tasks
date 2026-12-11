import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("io.github.takahirom.roborazzi")
}

val releaseStoreFile = System.getenv("QH_ANDROID_KEYSTORE_PATH")
    ?.takeIf { it.isNotBlank() }
    ?.let { file(it) }
    ?: file("${System.getProperty("user.home")}/.qinghui-signing/android/release/qinghui-release.jks")
val releaseStorePassword = System.getenv("QH_ANDROID_KEYSTORE_PASSWORD")
    ?.takeIf { it.isNotBlank() }
    ?: releaseStoreFile.parentFile?.resolve("password.txt")
        ?.takeIf { it.isFile }
        ?.readText()
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
val releaseKeyAlias = System.getenv("QH_ANDROID_KEY_ALIAS")
    ?.takeIf { it.isNotBlank() }
    ?: "qinghui-release"
val releaseKeyPassword = System.getenv("QH_ANDROID_KEY_PASSWORD")
    ?.takeIf { it.isNotBlank() }
    ?: releaseStorePassword
val hasReleaseSigning = releaseStoreFile.isFile && !releaseStorePassword.isNullOrBlank()

android {
    namespace = "com.qinghui.tasks"
    compileSdk = 36
    buildToolsVersion = "36.0.0"

    defaultConfig {
        applicationId = "com.qinghui.tasks"
        minSdk = 26
        targetSdk = 36
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        versionCode = 59
        versionName = "1.11.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            signingConfig = signingConfigs.findByName("release")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
        create("trial") {
            initWith(getByName("release"))
            signingConfig = signingConfigs.getByName("debug")
            applicationIdSuffix = ".trial"
            matchingFallbacks += "release"
        }
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
        }
    }
}

val verifyReleaseSigning by tasks.registering {
    group = "verification"
    description = "检查 Android 正式包签名配置"
    doLast {
        check(hasReleaseSigning) {
            "正式包缺少签名配置。请设置 QH_ANDROID_KEYSTORE_PATH 和 QH_ANDROID_KEYSTORE_PASSWORD，" +
                "或把 keystore 放到 ${releaseStoreFile.absolutePath} 并在同目录提供 password.txt。"
        }
    }
}

tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }.configureEach {
    dependsOn(verifyReleaseSigning)
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

abstract class PackageAppearanceCatalog : DefaultTask() {
    @get:InputFile
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val source: RegularFileProperty

    @get:InputFile
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val tokens: RegularFileProperty

    @get:OutputDirectory
    abstract val assets: DirectoryProperty

    @TaskAction
    fun packageCatalog() {
        source.get().asFile.copyTo(assets.file("layout-v2.json").get().asFile, overwrite = true)
        tokens.get().asFile.copyTo(assets.file("appearance-tokens.json").get().asFile, overwrite = true)
    }
}

val packageAppearanceCatalog by tasks.registering(PackageAppearanceCatalog::class) {
    source.set(rootProject.layout.projectDirectory.file("design/layout-v2.json"))
    tokens.set(rootProject.layout.projectDirectory.file("design/tokens.json"))
    assets.set(layout.buildDirectory.dir("generated/appearanceAssets"))
}

val checkUiPresentations by tasks.registering(Exec::class) {
    description = "检查界面目录的生产调用点与详情宿主"
    workingDir(rootProject.projectDir)
    val python = if (System.getProperty("os.name").startsWith("Windows")) "python" else "python3"
    commandLine(python, "tools/check_ui_presentations.py", "android")
}

val checkQhVisualOwnership by tasks.registering(Exec::class) {
    description = "禁止品牌页面直接新增原生可视控件"
    workingDir(rootProject.projectDir)
    val python = if (System.getProperty("os.name").startsWith("Windows")) "python" else "python3"
    commandLine(python, "tools/check_qh_visual_ownership.py")
}

val checkControlTokens by tasks.registering(Exec::class) {
    description = "检查手写控件 token 与 design/tokens.json 一致"
    workingDir(rootProject.projectDir)
    val python = if (System.getProperty("os.name").startsWith("Windows")) "python" else "python3"
    commandLine(python, "tools/check_control_tokens.py")
}

val checkBehaviorVectors by tasks.registering(Exec::class) {
    description = "检查鸿蒙行为向量适配器与 design/parity/behavior-vectors.json 一致"
    workingDir(rootProject.projectDir)
    val python = if (System.getProperty("os.name").startsWith("Windows")) "python" else "python3"
    commandLine(python, "tools/check_behavior_vectors.py")
}

val checkControlPolicy by tasks.registering(Exec::class) {
    description = "检查生成的共享控制策略与 design/parity/control-policy.json 一致"
    workingDir(rootProject.projectDir)
    val python = if (System.getProperty("os.name").startsWith("Windows")) "python" else "python3"
    commandLine(python, "tools/generate_control_policy.py", "--root", ".", "--design-root", ".", "--check")
}

tasks.named("preBuild").configure {
    dependsOn(
        checkUiPresentations,
        checkQhVisualOwnership,
        checkControlTokens,
        checkControlPolicy,
        checkBehaviorVectors,
    )
}

androidComponents.onVariants { variant ->
    variant.sources.assets?.addGeneratedSourceDirectory(packageAppearanceCatalog, PackageAppearanceCatalog::assets)
}

tasks.withType<Test>().configureEach {
    val catalog = rootProject.layout.projectDirectory.file("design/layout-v2.json").asFile
    val cases = rootProject.layout.projectDirectory.file("design/parity/layout-v2-cases.json").asFile
    val tokens = rootProject.layout.projectDirectory.file("design/tokens.json").asFile
    val behaviorVectors = rootProject.layout.projectDirectory.file("design/parity/behavior-vectors.json").asFile
    inputs.files(catalog, cases, tokens, behaviorVectors).withPathSensitivity(PathSensitivity.RELATIVE)
    systemProperty("qinghui.appearance.catalog", catalog.absolutePath)
    systemProperty("qinghui.appearance.cases", cases.absolutePath)
    systemProperty("qinghui.appearance.tokens", tokens.absolutePath)
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2026.06.00")
    implementation(composeBom)
    implementation("com.google.code.gson:gson:2.11.0")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.datastore:datastore-preferences:1.3.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.10.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("androidx.work:work-runtime-ktx:2.12.0")
    implementation("androidx.webkit:webkit:1.12.1")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    testImplementation(composeBom)
    testImplementation("androidx.compose.ui:ui-test-junit4")
    testImplementation("androidx.test.ext:junit:1.3.0")
    testImplementation("org.robolectric:robolectric:4.16")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.81.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.81.0")
    androidTestImplementation(composeBom)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")

    debugImplementation("androidx.compose.ui:ui-tooling")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
