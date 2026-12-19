allprojects { repositories { google(); mavenCentral() } }
val output = rootProject.layout.projectDirectory.dir("../build")
rootProject.layout.buildDirectory.set(output)
subprojects {
    layout.buildDirectory.set(output.dir(name))
    afterEvaluate {
        extensions.findByName("android")?.let { ext ->
            val m = ext.javaClass.methods.firstOrNull { it.name == "setNdkVersion" && it.parameterCount == 1 }
            m?.invoke(ext, "27.0.12077973")
        }
    }
    evaluationDependsOn(":app")
}
tasks.register<Delete>("clean") { delete(rootProject.layout.buildDirectory) }
