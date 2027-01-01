package com.dartex.ilk_nesil

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Android'in tuttuğu son kapanma kaydını okur: oyun neden kapandı? (yalnızca bu uygulamanın kaydı) */
object CrashInfo {
    fun last(ctx: Context): Map<String, Any>? {
        if (Build.VERSION.SDK_INT < 30) return null
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val e = am.getHistoricalProcessExitReasons(ctx.packageName, 0, 10).firstOrNull {
            it.reason == ApplicationExitInfo.REASON_CRASH ||
                it.reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
                it.reason == ApplicationExitInfo.REASON_ANR ||
                it.reason == ApplicationExitInfo.REASON_LOW_MEMORY ||
                it.reason == ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE ||
                (it.reason == ApplicationExitInfo.REASON_SIGNALED && it.status != 9)
        } ?: return null
        val name = when (e.reason) {
            ApplicationExitInfo.REASON_CRASH -> "CRASH"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "NATIVE"
            ApplicationExitInfo.REASON_ANR -> "ANR"
            ApplicationExitInfo.REASON_LOW_MEMORY -> "BELLEK"
            ApplicationExitInfo.REASON_SIGNALED -> "SINYAL " + e.status
            else -> "KAYNAK"
        }
        val sb = StringBuilder()
        sb.append(name).append(" | ").append(SimpleDateFormat("dd.MM HH:mm", Locale.US).format(Date(e.timestamp)))
        sb.append(" | pss ").append(e.pss / 1024).append(" MB, rss ").append(e.rss / 1024).append(" MB")
        sb.append(" | ").append(Build.MODEL).append(" Android ").append(Build.VERSION.RELEASE)
        sb.append("\n").append(e.description ?: "")
        try {
            e.traceInputStream?.use { inp ->
                val t = inp.readBytes()
                val cur = StringBuilder()
                val out = LinkedHashSet<String>()
                // kayıt ikili biçimde: okunabilir parçaları ayıkla
                for (b in t) {
                    val c = b.toInt()
                    if (c in 32..126) cur.append(c.toChar())
                    else {
                        if (cur.length >= 6) out.add(cur.toString())
                        cur.setLength(0)
                    }
                    if (out.size > 4000) break
                }
                val key = Regex("signal|SIG|abort|Abort|flutter|libapp|impeller|Impeller|vulkan|Vulkan|adreno|Adreno|mali|gralloc|MediaPlayer|memory|main|Caused|Exception|\\.so")
                sb.append("\n").append(out.filter { key.containsMatchIn(it) }.take(60).joinToString("\n") { it.take(160) })
            }
        } catch (x: Exception) {
            sb.append("\n(iz okunamadi: ").append(x.message).append(")")
        }
        return mapOf("time" to e.timestamp, "text" to sb.toString().take(6000))
    }
}
