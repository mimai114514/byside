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
    implementation(libs.java.websocket)
}

java {
    sourceCompatibility = JavaVersion.VERSION_21
    targetCompatibility = JavaVersion.VERSION_21
}

tasks.named<Jar>("jar") {
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
    from(configurations.runtimeClasspath.get().map { file ->
        if (file.isDirectory) file else zipTree(file).matching {
            exclude("META-INF/*.SF", "META-INF/*.DSA", "META-INF/*.RSA")
        }
    })
    manifest {
        attributes["Plugin-Class"] = "com.xuncorp.workshop.byside.MainPlugin"
        attributes["Plugin-Id"] = "byside-spw-plugin"
        attributes["Plugin-Version"] = "1.0.0"
        attributes["Plugin-Provider"] = "BySide"
    }
}
