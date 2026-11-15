import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    id("io.sentry.android.gradle") version "6.25.0"
}

// Git-ignored machine settings: the Google Maps key and release signing.
val localProperties = Properties().apply {
    rootProject.file("local.properties").takeIf { it.exists() }?.inputStream()?.use(::load)
}
fun local(name: String): String? = localProperties.getProperty(name) ?: System.getenv(name)

fun quoted(value: String): String = "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r") + "\""

android {
    namespace = "com.serviceflow.app"
    compileSdk = 36

    defaultConfig {
        // Use your own application ID before distributing a release.
        applicationId = local("SERVICEFLOW_APPLICATION_ID") ?: "org.example.serviceflow"
        minSdk = 26
        targetSdk = 36
        versionCode = 116
        versionName = "2.0.14"

        // Public by design: the publishable key only allows what row-level security permits.
        buildConfigField("String", "SUPABASE_URL", quoted(local("SUPABASE_URL") ?: ""))
        buildConfigField("String", "SUPABASE_PUBLISHABLE_KEY", quoted(local("SUPABASE_PUBLISHABLE_KEY") ?: ""))
        buildConfigField("String", "PROJECT_MEDIA_API_URL", quoted(local("PROJECT_MEDIA_API_URL") ?: ""))
        buildConfigField("String", "SENTRY_DSN", quoted(local("SENTRY_DSN") ?: ""))
        buildConfigField("boolean", "LOCATION_TRACKING_ENABLED", "true")
        manifestPlaceholders["mapsApiKey"] = local("GOOGLE_MAPS_API_KEY_ANDROID") ?: local("GOOGLE_MAPS_API_KEY") ?: ""
    }

    signingConfigs {
        local("SERVICEFLOW_UPLOAD_STORE_FILE")?.let { storePath ->
            create("release") {
                storeFile = rootProject.file(storePath)
                storePassword = local("SERVICEFLOW_UPLOAD_STORE_PASSWORD")
                keyAlias = local("SERVICEFLOW_UPLOAD_KEY_ALIAS")
                keyPassword = local("SERVICEFLOW_UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        // Installs beside the Play build on the same phone.
        debug {
            applicationIdSuffix = ".debug"
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.findByName("release")
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

kotlin { jvmToolchain(17) }

sentry {
    org.set(local("SENTRY_ORG"))
    projectName.set(local("SENTRY_PROJECT"))
    url.set(local("SENTRY_URL") ?: "https://sentry.io/")
    // Preserve the regional URL; the token embeds the unresponsive global API.
    authToken.set(local("SENTRY_AUTH_TOKEN")?.let { " ${it.trim()}" })
    autoUploadProguardMapping.set(!local("SENTRY_AUTH_TOKEN").isNullOrBlank() && !local("SENTRY_ORG").isNullOrBlank() && !local("SENTRY_PROJECT").isNullOrBlank())
    // Error/crash reporting only; no bytecode performance instrumentation.
    tracingInstrumentation { enabled.set(false) }
    autoInstallation { enabled.set(false) }
}

dependencies {
    implementation("io.sentry:sentry-android:8.62.0")
    implementation(project(":core"))
    implementation(libs.kotlinx.coroutines.android)

    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons)
    implementation(libs.compose.ui.tooling.preview)
    debugImplementation(libs.compose.ui.tooling)
    implementation(libs.androidx.core.ktx)
    implementation(libs.activity.compose)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.lifecycle.process)
    implementation(libs.lifecycle.viewmodel.compose)
    implementation(libs.navigation.compose)

    implementation(platform(libs.supabase.bom))
    implementation(libs.supabase.auth)
    implementation(libs.supabase.postgrest)
    implementation(libs.supabase.realtime)
    implementation(libs.supabase.functions)
    implementation(libs.ktor.client.okhttp)

    implementation(libs.camerax.core)
    implementation(libs.camerax.camera2)
    implementation(libs.camerax.lifecycle)
    implementation(libs.camerax.video)
    implementation(libs.camerax.view)
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.ui)
    implementation(libs.coil.compose)
    implementation(libs.coil.network)
    implementation(libs.coil.video)
    implementation(libs.play.location)
    implementation(libs.maps.compose)
}
