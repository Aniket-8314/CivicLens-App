allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// Ensure older plugins (like geocoding_android compiled against API 33) use API 36
// to satisfy androidx.* AAR metadata requirements without modifying plugin code.
subprojects {
    afterEvaluate {
        if (project.name != "app" && project.plugins.hasPlugin("com.android.library")) {
            val androidExt = project.extensions.findByName("android")
            if (androidExt != null) {
                try {
                    val m = androidExt.javaClass.getMethod("setCompileSdk", Integer::class.java)
                    m.invoke(androidExt, 36)
                    logger.lifecycle("[CivicLens] Overrode compileSdk=36 for :${project.name}")
                } catch (_: Exception) {
                    try {
                        val m = androidExt.javaClass.getMethod("compileSdkVersion", Int::class.javaPrimitiveType)
                        m.invoke(androidExt, 36)
                        logger.lifecycle("[CivicLens] Overrode compileSdkVersion=36 for :${project.name}")
                    } catch (_: Exception) {
                    }
                }
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
