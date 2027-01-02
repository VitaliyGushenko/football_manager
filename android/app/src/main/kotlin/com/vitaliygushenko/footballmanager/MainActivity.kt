package com.vitaliygushenko.footballmanager

import android.animation.ValueAnimator
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {

    private val storageChannel = "coachcareer/storage"
    private val updaterChannel = "coachcareer/updater"
    private val audioChannel = "coachcareer/audio"
    private val prefsName = "coachcareer_updates"

    private var musicPlayer: MediaPlayer? = null
    private var currentMusicPath: String? = null
    private var musicVolume = 0.55f
    private var musicPaused = false
    private var musicFade: ValueAnimator? = null
    private var ambiencePlayer: MediaPlayer? = null
    private var ambiencePath: String? = null
    private var ambienceVolume = 0.3f
    private lateinit var soundPool: SoundPool
    private val loadedSounds = mutableMapOf<String, Int>()
    private val readySounds = mutableSetOf<Int>()
    private val pendingSoundPlays = mutableMapOf<Int, Float>()
    private var audioFocusRequest: AudioFocusRequest? = null

    private fun requestAudioFocus() {
        try {
            val manager = getSystemService(AUDIO_SERVICE) as AudioManager
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attrs)
                .setAcceptsDelayedFocusGain(false)
                .setOnAudioFocusChangeListener { }
                .build()
            audioFocusRequest = request
            manager.requestAudioFocus(request)
        } catch (_: Exception) {
            // Аудиофокус недоступен — продолжаем без него.
        }
    }

    private fun abandonAudioFocus() {
        try {
            val manager = getSystemService(AUDIO_SERVICE) as AudioManager
            audioFocusRequest?.let { manager.abandonAudioFocusRequest(it) }
        } catch (_: Exception) {
        }
        audioFocusRequest = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, storageChannel).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getFilesDir" -> result.success(filesDir.absolutePath)
                    "getCacheDir" -> result.success(cacheDir.absolutePath)
                    "putSecret" -> {
                        val key = call.argument<String>("key") ?: ""
                        val value = call.argument<String>("value") ?: ""
                        if (key.isBlank()) {
                            result.error("bad_key", "Пустой ключ секрета", null)
                        } else {
                            putSecret(key, value)
                            result.success(true)
                        }
                    }
                    "getSecret" -> {
                        val key = call.argument<String>("key") ?: ""
                        result.success(if (key.isBlank()) null else getSecret(key))
                    }
                    "deleteSecret" -> {
                        val key = call.argument<String>("key") ?: ""
                        if (key.isNotBlank()) deleteSecret(key)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("storage_error", error.message, null)
            }
        }

        val audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder()
            .setMaxStreams(6)
            .setAudioAttributes(audioAttributes)
            .build()
        soundPool.setOnLoadCompleteListener { _, sampleId, status ->
            if (status != 0) return@setOnLoadCompleteListener
            readySounds.add(sampleId)
            val pendingVolume = pendingSoundPlays.remove(sampleId)
            if (pendingVolume != null) {
                soundPool.play(sampleId, pendingVolume, pendingVolume, 1, 0, 1f)
            }
        }
        for (name in listOf("goal", "miss", "save", "whistle", "card", "click")) {
            preloadSound("assets/audio/$name.ogg")
        }

        MethodChannel(messenger, audioChannel).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "playMusic" -> {
                        val path = call.argument<String>("path") ?: ""
                        val volume = (call.argument<Number>("volume")?.toFloat() ?: musicVolume)
                            .coerceIn(0f, 1f)
                        playMusic(path, volume)
                        result.success(true)
                    }
                    "stopMusic" -> {
                        stopMusicInternal()
                        result.success(true)
                    }
                    "pauseMusic" -> {
                        if (musicPlayer?.isPlaying == true) {
                            musicPlayer?.pause()
                            musicPaused = true
                        }
                        result.success(true)
                    }
                    "resumeMusic" -> {
                        if (musicPlayer != null && musicPaused) {
                            musicPlayer?.start()
                            musicPaused = false
                        }
                        result.success(true)
                    }
                    "setMusicVolume" -> {
                        musicFade?.cancel()
                        musicFade = null
                        musicVolume = (call.argument<Number>("volume")?.toFloat() ?: musicVolume)
                            .coerceIn(0f, 1f)
                        musicPlayer?.setVolume(musicVolume, musicVolume)
                        result.success(true)
                    }
                    "playSound" -> {
                        val path = call.argument<String>("path") ?: ""
                        val volume = (call.argument<Number>("volume")?.toFloat() ?: 0.8f)
                            .coerceIn(0f, 1f)
                        playSound(path, volume)
                        result.success(true)
                    }
                    "playAmbience" -> {
                        val path = call.argument<String>("path") ?: ""
                        val volume = (call.argument<Number>("volume")?.toFloat() ?: ambienceVolume)
                            .coerceIn(0f, 1f)
                        playAmbience(path, volume)
                        result.success(true)
                    }
                    "stopAmbience" -> {
                        stopAmbienceInternal()
                        result.success(true)
                    }
                    "setAmbienceVolume" -> {
                        ambienceVolume = (call.argument<Number>("volume")?.toFloat() ?: ambienceVolume)
                            .coerceIn(0f, 1f)
                        ambiencePlayer?.setVolume(ambienceVolume, ambienceVolume)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("audio_error", error.message, null)
            }
        }

        MethodChannel(messenger, updaterChannel).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getVersion" -> result.success(versionInfo())
                    "getCacheDir" -> result.success(cacheDir.absolutePath)
                    "getFilesDir" -> result.success(filesDir.absolutePath)
                    "getLastUpdateCheck" -> result.success(
                        getSharedPreferences(prefsName, MODE_PRIVATE)
                            .getLong("last_update_check", 0L),
                    )
                    "setLastUpdateCheck" -> {
                        val millis = (call.argument<Any>("millis") as? Number)?.toLong()
                            ?: System.currentTimeMillis()
                        getSharedPreferences(prefsName, MODE_PRIVATE)
                            .edit()
                            .putLong("last_update_check", millis)
                            .apply()
                        result.success(true)
                    }
                    "canInstall" -> result.success(canRequestPackageInstalls())
                    "openInstallPermission" -> {
                        openInstallPermission()
                        result.success(true)
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("bad_path", "Путь к APK пуст", null)
                        } else {
                            installApk(File(path))
                            result.success(true)
                        }
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        val uri = if (url.isNullOrBlank()) null else Uri.parse(url)
                        val host = uri?.host?.lowercase() ?: ""
                        if (uri == null || uri.scheme != "https" ||
                            !(host == "github.com" || host.endsWith(".github.com"))
                        ) {
                            result.error("bad_url", "Разрешены только HTTPS-ссылки GitHub", null)
                        } else {
                            startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("updater_error", error.message, null)
            }
        }
    }

    // --- Секреты (пароль WebDAV) в Android Keystore: AES-256/GCM, ключ не
    // покидает Keystore, шифртекст и IV лежат в приватных SharedPreferences.
    private fun secretPrefs() = getSharedPreferences("coachcareer_secrets", MODE_PRIVATE)

    private fun secretAlias(key: String) = "coachcareer_secret_$key"

    private fun getOrCreateSecretKey(alias: String): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = keyStore.getEntry(alias, null) as? KeyStore.SecretKeyEntry
        if (existing != null) return existing.secretKey
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun putSecret(key: String, value: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey(secretAlias(key)))
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        secretPrefs().edit()
            .putString("${key}_iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .putString("${key}_ct", Base64.encodeToString(encrypted, Base64.NO_WRAP))
            .apply()
    }

    private fun getSecret(key: String): String? {
        val prefs = secretPrefs()
        val iv = prefs.getString("${key}_iv", null) ?: return null
        val cipherText = prefs.getString("${key}_ct", null) ?: return null
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(
                Cipher.DECRYPT_MODE,
                getOrCreateSecretKey(secretAlias(key)),
                GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP)),
            )
            String(cipher.doFinal(Base64.decode(cipherText, Base64.NO_WRAP)), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun deleteSecret(key: String) {
        secretPrefs().edit().remove("${key}_iv").remove("${key}_ct").apply()
        try {
            KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.deleteEntry(secretAlias(key))
        } catch (_: Exception) {
            // Ключа могло не быть.
        }
    }

    override fun onDestroy() {
        stopAmbienceInternal()
        stopMusicInternal()
        if (::soundPool.isInitialized) {
            soundPool.release()
        }
        super.onDestroy()
    }

    private fun assetToCache(path: String): File? {
        if (path.isBlank()) return null
        return try {
            val dir = File(cacheDir, "audio_cache").apply { mkdirs() }
            val file = File(dir, path.substringAfterLast('/'))
            if (!file.exists() || file.length() == 0L) {
                // Flutter упаковывает ресурсы в APK под flutter_assets/:
                // нативный AssetManager видит именно этот префикс.
                val candidates = listOf("flutter_assets/$path", path)
                var copied = false
                for (candidate in candidates) {
                    try {
                        assets.open(candidate).use { input ->
                            file.outputStream().use { output -> input.copyTo(output) }
                        }
                        copied = true
                        break
                    } catch (_: Exception) {
                        // Пробуем следующий вариант пути.
                    }
                }
                if (!copied) {
                    file.delete()
                    return null
                }
            }
            file
        } catch (_: Exception) {
            null
        }
    }

    private fun preloadSound(path: String): Int? {
        loadedSounds[path]?.let { return it }
        val file = assetToCache(path) ?: return null
        return try {
            val id = soundPool.load(file.absolutePath, 1)
            if (id == 0) {
                null
            } else {
                loadedSounds[path] = id
                id
            }
        } catch (_: Exception) {
            // Звук недоступен — молча пропускаем.
            null
        }
    }

    private fun playSound(path: String, volume: Float) {
        if (path.isBlank()) return
        val id = loadedSounds[path] ?: preloadSound(path) ?: return
        if (readySounds.contains(id)) {
            soundPool.play(id, volume, volume, 1, 0, 1f)
        } else {
            // SoundPool загружает звук асинхронно: проигрываем после onLoadComplete.
            pendingSoundPlays[id] = volume
        }
    }

    private fun playMusic(path: String, volume: Float) {
        stopMusicInternal()
        requestAudioFocus()
        musicVolume = volume
        if (path.isBlank()) return
        val file = assetToCache(path) ?: return
        try {
            val player = MediaPlayer()
            player.setDataSource(file.absolutePath)
            player.isLooping = true
            player.setVolume(0f, 0f)
            player.prepare()
            player.start()
            musicPlayer = player
            currentMusicPath = path
            musicPaused = false
            fadeMusicIn(player, volume)
        } catch (_: Exception) {
            musicPlayer = null
            currentMusicPath = null
        }
    }

    private fun fadeMusicIn(player: MediaPlayer, target: Float) {
        musicFade?.cancel()
        val animator = ValueAnimator.ofFloat(0f, target.coerceIn(0f, 1f))
        animator.duration = 260L
        animator.addUpdateListener { animation ->
            val value = animation.animatedValue as? Float ?: target
            try {
                player.setVolume(value, value)
            } catch (_: Exception) {
                // Плеер уже остановлен — анимацию можно игнорировать.
            }
        }
        musicFade = animator
        animator.start()
    }

    private fun stopMusicInternal() {
        musicFade?.cancel()
        musicFade = null
        try {
            musicPlayer?.stop()
        } catch (_: Exception) {
            // Игрок уже остановлен.
        }
        try {
            musicPlayer?.release()
        } catch (_: Exception) {
            // Игнорируем ошибку освобождения.
        }
        musicPlayer = null
        currentMusicPath = null
        musicPaused = false
        if (ambiencePlayer == null) abandonAudioFocus()
    }

    private fun playAmbience(path: String, volume: Float) {
        stopAmbienceInternal()
        requestAudioFocus()
        ambienceVolume = volume
        if (path.isBlank()) return
        val file = assetToCache(path) ?: return
        try {
            val player = MediaPlayer()
            player.setDataSource(file.absolutePath)
            player.isLooping = true
            player.setVolume(volume, volume)
            player.prepare()
            player.start()
            ambiencePlayer = player
            ambiencePath = path
        } catch (_: Exception) {
            ambiencePlayer = null
            ambiencePath = null
        }
    }

    private fun stopAmbienceInternal() {
        try {
            ambiencePlayer?.stop()
        } catch (_: Exception) {
            // Игрок уже остановлен.
        }
        try {
            ambiencePlayer?.release()
        } catch (_: Exception) {
            // Игнорируем ошибку освобождения.
        }
        ambiencePlayer = null
        ambiencePath = null
        if (musicPlayer == null) abandonAudioFocus()
    }

    private fun versionInfo(): Map<String, Any> {
        val info = packageManager.getPackageInfo(packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        return mapOf(
            "versionName" to (info.versionName ?: "0"),
            "versionCode" to code,
        )
    }

    private fun canRequestPackageInstalls(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openInstallPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ),
            )
        }
    }

    private fun installApk(file: File) {
        require(file.isFile && file.length() > 10_000) {
            "APK не найден или слишком мал"
        }
        val root = File(cacheDir, "updates").canonicalFile
        val apk = file.canonicalFile
        require(apk.path.startsWith(root.path + File.separator)) {
            "APK находится вне папки обновлений"
        }
        val uri = Uri.parse("content://$packageName.updates/${Uri.encode(apk.name)}")
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(intent)
    }
}
