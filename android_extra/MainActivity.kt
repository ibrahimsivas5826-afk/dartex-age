package com.dartex.ilk_nesil

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dartex/native")
        Updater.channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "sndInit" -> {
                    Sounds.init(applicationContext, call.argument<List<String>>("names") ?: listOf())
                    result.success(true)
                }
                "sndPlay" -> {
                    Sounds.play(call.argument<String>("name") ?: "", (call.argument<Double>("vol") ?: 0.6).toFloat())
                    result.success(true)
                }
                "sndMusic" -> {
                    if (call.argument<Boolean>("on") == true) Sounds.startMusic(applicationContext, 0.3f) else Sounds.stopMusic()
                    result.success(true)
                }
                "crashInfo" -> result.success(try { CrashInfo.last(this) } catch (e: Exception) { null })
                "updAllowed" -> result.success(Updater.allowed(this))
                "updAsk" -> {
                    Updater.askPermission(this)
                    result.success(true)
                }
                "updStart" -> {
                    Updater.start(this, call.argument<String>("url")!!, call.argument<Int>("version") ?: 0, call.argument<Boolean>("screen") == true)
                    result.success(true)
                }
                "updRelease" -> {
                    Updater.release()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
