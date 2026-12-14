allprojects {
    repositories {
        // Артефакты движка Flutter (io.flutter:*) лежат только здесь.
        // Репозиторий Flutter-плагина добавляется в конец списка, поэтому при
        // 429 от Maven Central до него дело не доходит — ставим его первым.
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
        // Зеркала против 429 от Maven Central на общих IP CI.
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2/") }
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
