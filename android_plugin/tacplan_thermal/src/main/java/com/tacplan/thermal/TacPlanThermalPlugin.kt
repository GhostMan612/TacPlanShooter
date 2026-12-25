package com.tacplan.thermal

import android.content.Context
import android.os.Build
import android.os.PowerManager
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot

/**
 * Route B Godot 4.8 Android plugin exposing Android PowerManager hardware
 * thermal status and thermal headroom to GDScript as the "TacPlanThermal"
 * Engine singleton. Route A APKs can also read PowerManager directly through
 * Godot 4.8's built-in AndroidRuntime singleton; this plugin provides an
 * explicit native Android library option for custom Gradle builds.
 */
class TacPlanThermalPlugin(godot: Godot) : GodotPlugin(godot) {

    override fun getPluginName(): String = "TacPlanThermal"

    /**
     * Returns PowerManager.getCurrentThermalStatus() (0..6) on Android 10+
     * (API 29+), or -1 when unsupported or unavailable.
     */
    @UsedByGodot
    fun getCurrentThermalStatus(): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return -1
        }
        val ctx = activity?.applicationContext ?: return -1
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return -1
        return pm.currentThermalStatus
    }

    /**
     * Returns PowerManager.getThermalHeadroom(forecastSeconds) on Android 11+
     * (API 30+), or -1.0f when unsupported or unavailable.
     */
    @UsedByGodot
    fun getThermalHeadroom(forecastSeconds: Int): Float {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return -1.0f
        }
        val clampedSeconds = forecastSeconds.coerceIn(0, 60)
        val ctx = activity?.applicationContext ?: return -1.0f
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return -1.0f
        val headroom = pm.getThermalHeadroom(clampedSeconds)
        return if (headroom.isNaN()) -1.0f else headroom
    }
}
