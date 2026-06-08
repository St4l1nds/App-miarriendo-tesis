allprojects {
    repositories {
        // Repositorio Maven local con artefactos pre-descargados manualmente
        // para evitar errores SSL al contactar dl.google.com en entornos con
        // firewall/antivirus que intercepta certificados (caso típico en redes
        // corporativas o universitarias).
        // Los artefactos en local-maven-repo/ se sincronizan via PowerShell
        // (que usa el SChannel nativo de Windows) y respetan la estructura
        // estándar de Maven: group/artifact/version/files.
        maven {
            url = uri("${rootProject.projectDir}/local-maven-repo")
        }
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
