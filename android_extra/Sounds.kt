package com.dartex.ilk_nesil

import android.content.Context
import android.content.res.AssetFileDescriptor
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import io.flutter.FlutterInjector

/** Oyun sesleri: kısa sesler SoundPool, müzik tek MediaPlayer. Hiçbir ses hatası oyunu kapatmaz. */
object Sounds {
    private var pool: SoundPool? = null
    private val ids = HashMap<String, Int>()
    private val ready = HashSet<Int>()
    private var music: MediaPlayer? = null

    private val attrs: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_GAME)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    private fun fd(ctx: Context, file: String): AssetFileDescriptor {
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/sounds/$file")
        return ctx.assets.openFd(key)
    }

    fun init(ctx: Context, names: List<String>) {
        if (pool != null) return
        val p = SoundPool.Builder().setMaxStreams(10).setAudioAttributes(attrs).build()
        p.setOnLoadCompleteListener { _, id, status -> if (status == 0) ready.add(id) }
        pool = p
        for (n in names) {
            try {
                fd(ctx, "$n.wav").use { ids[n] = p.load(it, 1) }
            } catch (_: Exception) {
            }
        }
    }

    fun play(name: String, vol: Float) {
        val id = ids[name] ?: return
        if (id !in ready) return
        try {
            pool?.play(id, vol, vol, 1, 0, 1f)
        } catch (_: Exception) {
        }
    }

    fun startMusic(ctx: Context, vol: Float) {
        try {
            val cur = music
            if (cur != null) {
                cur.start()
                return
            }
            val m = MediaPlayer()
            music = m
            m.setAudioAttributes(attrs)
            fd(ctx, "music.ogg").use { m.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
            m.isLooping = true
            m.setVolume(vol, vol)
            m.setOnErrorListener { x, _, _ ->
                // bozulan müzik bırakılır; sonraki başlatmada yeniden kurulur
                if (music === x) music = null
                try { x.release() } catch (_: Exception) {}
                true
            }
            m.prepare()
            m.start()
        } catch (_: Exception) {
            val m = music
            music = null
            try { m?.release() } catch (_: Exception) {}
        }
    }

    fun stopMusic() {
        try {
            music?.let { if (it.isPlaying) it.pause() }
        } catch (_: Exception) {
        }
    }
}
