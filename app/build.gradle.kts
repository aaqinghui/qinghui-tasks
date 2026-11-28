import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.qinghui.tasks"
    compileSdk = 36
    buildToolsVersion = "36.0.0"

    defaultConfig {
        applicationId = "com.qinghui.tasks"
        minSdk = 26
        targetSdk = 36
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        versionCode = 53
        versionName = "1.7.20"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
        create("trial") {
            initWith(getByName("release"))
            applicationIdSuffix = ".trial"
            matchingFallbacks += "release"
        }
    }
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

tasks.named("preBuild").configure {
    dependsOn(checkUiPresentations, checkQhVisualOwnership)
}

androidComponents.onVariants { variant ->
    variant.sources.assets?.addGeneratedSourceDirectory(packageAppearanceCatalog, PackageAppearanceCatalog::assets)
}

tasks.withType<Test>().configureEach {
    val catalog = rootProject.layout.projectDirectory.file("design/layout-v2.json").asFile
    val cases = rootProject.layout.projectDirectory.file("design/parity/layout-v2-cases.json").asFile
    val tokens = rootProject.layout.projectDirectory.file("design/tokens.json").asFile
    inputs.files(catalog, cases, tokens).withPathSensitivity(PathSensitivity.RELATIVE)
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

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    androidTestImplementation(composeBom)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")

    debugImplementation("androidx.compose.ui:ui-tooling")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
