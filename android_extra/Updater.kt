package com.dartex.ilk_nesil

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/** Downloads the new APK inside the app and hands it to the system installer (which checks package name and signature). */
object Updater {
    var channel: MethodChannel? = null
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var busy = false

    fun send(state: String, pct: Int = 0, msg: String = "") {
        if (state == "failed" || state == "ready") busy = false
        main.post { channel?.invokeMethod("update", mapOf("state" to state, "pct" to pct, "msg" to msg)) }
    }

    private fun file(ctx: Context) = File(ctx.cacheDir, "update.apk")

    /** Version code of an APK file, 0 when it is missing or broken. */
    @Suppress("DEPRECATION")
    private fun versionOf(ctx: Context, f: File): Int = try {
        if (!f.exists()) 0 else ctx.packageManager.getPackageArchiveInfo(f.path, 0)?.versionCode ?: 0
    } catch (e: Exception) { 0 }

    /** The phone's own install screen: the sure way when the direct install did not go through. */
    fun openInstaller(ctx: Context, why: String) {
        try {
            val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".updates", file(ctx))
            ctx.startActivity(
                Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            )
            send("ready", 100, why)
        } catch (e: Exception) {
            send("failed", 0, (why + " " + e.message).trim())
        }
    }

    /** Called when the app is back in front and the install did not close it. */
    fun release() { busy = false }

    fun allowed(ctx: Context): Boolean = Build.VERSION.SDK_INT < 26 || ctx.packageManager.canRequestPackageInstalls()

    fun askPermission(a: Activity) {
        if (Build.VERSION.SDK_INT >= 26) a.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + a.packageName)))
    }

    fun start(context: Context, url: String, version: Int, screen: Boolean) {
        if (busy) return
        busy = true
        val ctx = context.applicationContext
        thread {
            val f = file(ctx)
            try {
                if (versionOf(ctx, f) < version) {
                    val part = File(ctx.cacheDir, "update.part")
                    download(url, part)
                    f.delete()
                    if (!part.renameTo(f)) throw Exception("rename")
                    if (versionOf(ctx, f) == 0) throw Exception("bad apk")
                }
            } catch (e: Exception) {
                send("failed", 0, e.message ?: "")
                return@thread
            }
            send("installing", 100)
            if (screen) {
                openInstaller(ctx, "")
            } else {
                try {
                    install(ctx, f)
                } catch (e: Exception) {
                    openInstaller(ctx, e.message ?: "")
                }
            }
        }
    }

    private fun download(url: String, f: File) {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 20000
        c.readTimeout = 30000
        try {
            if (c.responseCode != 200) throw Exception("http " + c.responseCode)
            val total = c.contentLengthLong
            var got = 0L
            var last = -1
            c.inputStream.use { inp ->
                f.outputStream().use { out ->
                    val buf = ByteArray(65536)
                    while (true) {
                        val n = inp.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        got += n
                        val p = if (total > 0) (got * 100 / total).toInt() else 0
                        if (p != last) {
                            last = p
                            send("downloading", p)
                        }
                    }
                }
            }
            if (got == 0L || (total > 0 && got != total)) throw Exception("incomplete")
        } finally {
            c.disconnect()
        }
    }

    private fun install(ctx: Context, f: File) {
        val pi = ctx.packageManager.packageInstaller
        val p = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        p.setAppPackageName(ctx.packageName)
        p.setSize(f.length())
        // Android 12+: an app may update itself without the extra question, when the system agrees
        if (Build.VERSION.SDK_INT >= 31) p.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        val id = pi.createSession(p)
        try {
            pi.openSession(id).use { s ->
                s.openWrite("app", 0, f.length()).use { out ->
                    f.inputStream().use { it.copyTo(out, 65536) }
                    s.fsync(out)
                }
                val i = Intent(ctx, UpdateReceiver::class.java)
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                s.commit(PendingIntent.getBroadcast(ctx, id, i, flags).intentSender)
            }
        } catch (e: Exception) {
            try { pi.abandonSession(id) } catch (x: Exception) { }
            throw e
        }
    }
}

class UpdateReceiver : BroadcastReceiver() {
    @Suppress("DEPRECATION")
    override fun onReceive(context: Context, intent: Intent) {
        val st = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        val why = "$st " + (intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "")
        when (st) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                try {
                    val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
                    context.startActivity(ask.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (e: Exception) {
                    Updater.openInstaller(context.applicationContext, why)
                }
            }
            PackageInstaller.STATUS_SUCCESS -> {}
            PackageInstaller.STATUS_FAILURE_ABORTED -> Updater.send("ready", 100, why)
            else -> Updater.openInstaller(context.applicationContext, why)
        }
    }
}
