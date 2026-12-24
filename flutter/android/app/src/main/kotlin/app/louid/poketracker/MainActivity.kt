package app.louid.poketracker

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Settings -> App Icon: switches which launcher alias (AndroidManifest.xml) is enabled.
 * Android closes the app when the alias it was started from is turned off, so the choice is
 * remembered and applied when the app goes to the background.
 */
class MainActivity : FlutterActivity() {
    private val aliases = listOf("Default") +
        listOf(6, 25, 94, 133, 149, 150, 151, 197, 249, 384, 445, 448, 658, 700, 1007, 1008).map { "$it" }

    private val prefs by lazy { getSharedPreferences("app_icon", Context.MODE_PRIVATE) }

    private fun component(alias: String) = ComponentName(packageName, "$packageName.Icon$alias")

    private fun enabledAlias(): String = aliases.firstOrNull { alias ->
        val state = packageManager.getComponentEnabledSetting(component(alias))
        state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
            (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && alias == "Default")
    } ?: "Default"

    private var widgetChannel: MethodChannel? = null
    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra("hunt")?.let { widgetChannel?.invokeMethod("open", it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poketracker/widget")
        widgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    result.success(intent.getStringExtra("hunt"))
                    intent.removeExtra("hunt")
                }
                "update" -> {
                    val edit = getSharedPreferences("hunt_widget", Context.MODE_PRIVATE).edit().clear()
                    for ((key, value) in call.arguments as Map<*, *>) {
                        if (key is String && value is String) edit.putString(key, value)
                    }
                    edit.apply()
                    HuntWidget.refresh(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poketracker/app_icon").setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> {
                    val current = prefs.getString("pending", null) ?: enabledAlias()
                    result.success(if (current == "Default") null else current.toInt())
                }
                "set" -> {
                    val chosen = call.argument<Int>("id")?.toString() ?: "Default"
                    if (chosen !in aliases) {
                        result.error("unknown", "No icon $chosen", null)
                    } else {
                        prefs.edit().putString("pending", chosen).apply()
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onStop() {
        super.onStop()
        val chosen = prefs.getString("pending", null) ?: return
        prefs.edit().remove("pending").apply()
        if (chosen == enabledAlias()) return
        // Enable the new one first so the app always has a launcher entry.
        packageManager.setComponentEnabledSetting(component(chosen),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        for (alias in aliases) if (alias != chosen) {
            packageManager.setComponentEnabledSetting(component(alias),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        }
    }
}
