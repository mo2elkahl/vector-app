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
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}


// Old plugin modules must compile against Flutter 3.50.1's default SDK (36);
// file_picker 8.3.7 hardcodes 34 while its AAR deps require 36.
// Guard: ":app" is already evaluated by the time this runs (evaluationDependsOn
// above), and registering afterEvaluate on an evaluated project throws.
subprojects {
    if (!project.state.executed) {
        project.afterEvaluate {
            if (project.plugins.hasPlugin("com.android.library")) {
                project.extensions.configure<com.android.build.gradle.LibraryExtension>("android") {
                    compileSdk = 36
                }
            }
        }
    }
}
