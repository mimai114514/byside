plugins {
    java
    kotlin("jvm") version "2.0.21"
    kotlin("kapt") version "2.0.21"
}

repositories {
    mavenCentral()
    maven("https://jitpack.io")
}

dependencies {
    compileOnly(libs.spw.workshop.api)
    kapt(libs.spw.workshop.api)
}

java {
    sourceCompatibility = JavaVersion.VERSION_21
    targetCompatibility = JavaVersion.VERSION_21
}

tasks.named<Jar>("jar") {
    manifest {
        attributes["Plugin-Class"] = "com.xuncorp.workshop.byside.MainPlugin"
        attributes["Plugin-Id"] = "byside-spw-plugin"
        attributes["Plugin-Version"] = "1.0.0"
        attributes["Plugin-Provider"] = "BySide"
    }
}




