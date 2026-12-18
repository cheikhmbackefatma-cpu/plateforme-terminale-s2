package sn.terminales2.plateforme_s2

import android.app.ActivityManager
import android.content.Context
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Protections pendant une évaluation :
 *  - épinglage d'écran (startLockTask) : l'élève ne peut pas changer d'application ;
 *  - FLAG_SECURE : pas de capture d'écran du sujet ;
 *  - lecture du mode avion.
 * Aucune application ne peut couper elle-même le réseau : on vérifie seulement.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "plateforme_s2/lockdown")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "enter" -> {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            startLockTask()
                            result.success(true)
                        }
                        "exit" -> {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            if (isLocked()) stopLockTask()
                            result.success(true)
                        }
                        "isLocked" -> result.success(isLocked())
                        "isAirplaneMode" -> result.success(
                            Settings.Global.getInt(
                                contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0
                            ) != 0
                        )
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("lockdown", e.message, null)
                }
            }
    }

    private fun isLocked(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
    }
}
