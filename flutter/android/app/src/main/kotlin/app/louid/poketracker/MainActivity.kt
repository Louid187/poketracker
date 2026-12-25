package app.louid.poketracker

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.os.Build
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Settings -> App Icon: switches which launcher alias (AndroidManifest.xml) is enabled.
 * Android closes the app when the alias it was started from is turned off, so the choice is
 * remembered and applied when the app goes to the background.
 */
class MainActivity : FlutterActivity() {
    private val aliases = listOf("Default") +
        listOf(6, 25, 94, 133, 149, 150, 151, 197, 249, 384, 445, 448, 658, 700, 1007, 1008, 718, 10181, 10120, 10301).map { "$it" }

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
        intent.getStringExtra("shortcut")?.let { shortcutChannel?.invokeMethod("run", it) }
    }

    // Settings -> Customize -> App Icon Shortcuts: what holding the app's icon shows.
    private var shortcutChannel: MethodChannel? = null
    private val shortcutPrefs by lazy { getSharedPreferences("shortcuts", Context.MODE_PRIVATE) }

    /** They belong to a launcher alias and go away with it, so they are set again when the icon changes. */
    private fun showShortcuts(alias: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        val list = JSONArray(shortcutPrefs.getString("list", null) ?: return)
        val manager = getSystemService(ShortcutManager::class.java) ?: return
        val shown = (0 until minOf(list.length(), manager.maxShortcutCountPerActivity)).map { i ->
            val item = list.getJSONObject(i)
            val picture = Base64.decode(item.getString("icon"), Base64.NO_WRAP)
            ShortcutInfo.Builder(this, item.getString("id"))
                .setActivity(component(alias))
                .setRank(i)
                .setShortLabel(item.getString("name"))
                .setLongLabel(item.getString("name"))
                .setIcon(Icon.createWithBitmap(BitmapFactory.decodeByteArray(picture, 0, picture.size)))
                .setIntent(Intent(this, MainActivity::class.java)
                    .setAction(Intent.ACTION_VIEW)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    .putExtra("shortcut", item.getString("id")))
                .build()
        }
        // The system refuses too many changes in a short time; the next one gets through.
        try { manager.dynamicShortcuts = shown } catch (_: IllegalStateException) {} catch (_: IllegalArgumentException) {}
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
        shortcutChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poketracker/shortcuts")
        shortcutChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    result.success(intent.getStringExtra("shortcut"))
                    intent.removeExtra("shortcut")
                }
                "set" -> {
                    val list = JSONArray()
                    for (item in call.arguments as List<*>) {
                        val map = item as Map<*, *>
                        list.put(JSONObject()
                            .put("id", map["id"])
                            .put("name", map["name"])
                            .put("icon", Base64.encodeToString(map["icon"] as ByteArray, Base64.NO_WRAP)))
                    }
                    shortcutPrefs.edit().putString("list", list.toString()).apply()
                    showShortcuts(enabledAlias())
                    result.success(null)
                }
                // The keyboard's own clicks: they are silent with the ringer off.
                "sound" -> {
                    val effect = if (call.arguments == "high") AudioManager.FX_KEYPRESS_RETURN else AudioManager.FX_KEYPRESS_STANDARD
                    (getSystemService(Context.AUDIO_SERVICE) as AudioManager).playSoundEffect(effect, 1f)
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
        showShortcuts(chosen)
        for (alias in aliases) if (alias != chosen) {
            packageManager.setComponentEnabledSetting(component(alias),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        }
    }
}
