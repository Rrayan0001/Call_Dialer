package com.halodialer.app.recording

import android.content.Context
import android.media.MediaPlayer
import android.net.Uri
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.io.FileOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import com.halodialer.app.storage.PosterFiles
import com.halodialer.app.storage.HaloDatabase

/** Keystore-backed AES/GCM for the private recording vault (spec 6.3 / 7). */
object VaultCrypto {
    private const val ALIAS = "halo_recording_vault_key"
    private const val GCM_TAG_BITS = 128
    private const val IV_BYTES = 12

    private fun secretKey(context: Context): SecretKey? {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getEntry(ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        return runCatching {
            val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            generator.init(
                KeyGenParameterSpec.Builder(
                    ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build()
            )
            generator.generateKey()
        }.getOrNull()
    }

    fun isAvailable(context: Context): Boolean = secretKey(context) != null

    /** Encrypt [input] into [output] (IV prepended). Returns false on key failure — never a fake file. */
    fun encryptFile(context: Context, input: File, output: File): Boolean {
        val key = secretKey(context) ?: return false
        return runCatching {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key)
            output.parentFile?.mkdirs()
            FileOutputStream(output).use { out ->
                out.write(cipher.iv)
                input.inputStream().use { inputStream ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = inputStream.read(buffer)
                        if (read <= 0) break
                        out.write(cipher.update(buffer, 0, read))
                    }
                    out.write(cipher.doFinal())
                }
            }
            true
        }.getOrElse { output.delete(); false }
    }

    fun decryptFile(context: Context, input: File, output: File): Boolean {
        val key = secretKey(context) ?: return false
        return runCatching {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            val iv = ByteArray(IV_BYTES)
            input.inputStream().use { it.read(iv) }
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
            output.parentFile?.mkdirs()
            FileOutputStream(output).use { out ->
                input.inputStream().use { inputStream ->
                    inputStream.skip(IV_BYTES.toLong())
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = inputStream.read(buffer)
                        if (read <= 0) break
                        out.write(cipher.update(buffer, 0, read))
                    }
                    out.write(cipher.doFinal())
                }
            }
            true
        }.getOrElse { output.delete(); false }
    }

    fun decryptToBytes(context: Context, input: File, maxBytes: Int = 256 * 1024 * 1024): ByteArray? {
        val tmp = File(context.cacheDir, "decrypt_tmp_${System.nanoTime()}.bin")
        return try {
            if (!decryptFile(context, input, tmp)) null
            else if (tmp.length() > maxBytes) null
            else tmp.readBytes()
        } finally { tmp.delete() }
    }
}

data class RecordingCapabilities(
    val state: String, // unavailable|unknown|authorizedReady|recording|stopped
    val manual: Boolean,
    val automatic: Boolean,
    val routesSupported: List<String>,
    val consentRequired: Boolean,
    val announcementRequired: Boolean,
    val providerName: String,
    val reasonUnavailable: String?
)

interface RecordingProvider {
    fun capabilities(): RecordingCapabilities
}

/**
 * Default provider (spec 6.2): live two-way cellular capture is NOT available to a
 * separately-signed third-party dialer on stock ColorOS — the dialer role alone does
 * not grant the protected audio-capture permissions, and no public authorized OPlus
 * recording API for custom dialers has been established. This provider never fakes
 * a recording. See docs/recording-capability.md.
 */
object UnavailableRecordingProvider : RecordingProvider {
    override fun capabilities() = RecordingCapabilities(
        state = "unavailable",
        manual = false,
        automatic = false,
        routesSupported = emptyList(),
        consentRequired = true,
        announcementRequired = true,
        providerName = "none",
        reasonUnavailable = "Android doesn’t give Halo access to both sides of a call. " +
            "If your phone supports recording in ODialer, choose it as your default phone app before calling."
    )
}

/**
 * An authorized OEM provider may only be plugged in here after the Phase 0
 * investigation proves eligibility + two-sided audio on the real OnePlus 13
 * (spec 6.1). No such provider ships in this build.
 */
object AuthorizedOemRecordingProvider : RecordingProvider {
    override fun capabilities(): RecordingCapabilities = UnavailableRecordingProvider.capabilities()
}

/** Recording library operations: SAF import (encrypted), playback, delete, export. */
object RecordingLibrary {
    private var player: MediaPlayer? = null

    fun importFromUri(context: Context, uri: Uri, displayName: String?, label: String?): String {
        val db = HaloDatabase.getInstance(context)
        val safeName = (displayName ?: "recording_${System.currentTimeMillis()}.m4a")
            .replace(Regex("[^A-Za-z0-9._-]"), "_")
        val plainTmp = File(context.cacheDir, "import_${System.nanoTime()}")
        val encrypted = File(PosterFiles.recordingsDir(context), "${System.nanoTime()}_$safeName.enc")
        val source = context.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Could not open selected file")
        try {
            source.use { input -> plainTmp.outputStream().use { input.copyTo(it) } }
            val size = plainTmp.length()
            val duration = probeDuration(context, plainTmp)
            require(size > 0 && duration > 0) { "Choose a playable audio file" }
            check(VaultCrypto.encryptFile(context, plainTmp, encrypted)) { "Could not encrypt this recording" }
            return db.addRecording(encrypted.name, label, duration, size, "import", "imported")
        } catch (e: Exception) {
            encrypted.delete()
            throw e
        } finally {
            plainTmp.delete()
        }
    }

    private fun probeDuration(context: Context, file: File): Long {
        val mp = MediaPlayer()
        return try {
            mp.setDataSource(file.absolutePath); mp.prepare()
            mp.duration.toLong().coerceAtLeast(0)
        } catch (e: Exception) { 0L } finally { runCatching { mp.release() } }
    }

    @Synchronized fun play(context: Context, id: String) {
        val db = HaloDatabase.getInstance(context)
        val fileName = db.recordingFile(id) ?: throw IllegalStateException("Recording not found")
        val encrypted = File(PosterFiles.recordingsDir(context), fileName)
        if (!encrypted.exists()) throw IllegalStateException("Recording file is missing")
        val plain = File.createTempFile("playing_", ".bin", context.cacheDir)
        val next = MediaPlayer()
        try {
            check(VaultCrypto.decryptFile(context, encrypted, plain)) { "Could not decrypt recording (vault key changed?)" }
            // MediaPlayer duplicates the descriptor; unlink the plaintext immediately.
            plain.inputStream().use { next.setDataSource(it.fd) }
            plain.delete()
            next.prepare()
            stop()
            next.start()
            player = next
        } catch (e: Exception) {
            next.release()
            throw e
        } finally {
            plain.delete()
        }
    }

    fun pause() { runCatching { if (player?.isPlaying == true) player?.pause() } }
    fun resume() { runCatching { player?.start() } }
    @Synchronized fun stop() { runCatching { player?.stop() }; runCatching { player?.release() }; player = null }

    fun delete(context: Context, id: String) {
        val db = HaloDatabase.getInstance(context)
        db.recordingFile(id)?.let { File(PosterFiles.recordingsDir(context), it).delete() }
        db.deleteRecording(id)
    }

    /** Decrypt + write to a user-chosen output stream (SAF export). */
    fun exportTo(context: Context, id: String, output: java.io.OutputStream): Boolean {
        val db = HaloDatabase.getInstance(context)
        val fileName = db.recordingFile(id) ?: return false
        val encrypted = File(PosterFiles.recordingsDir(context), fileName)
        if (!encrypted.exists()) return false
        val tmp = File(context.cacheDir, "export_${System.nanoTime()}.bin")
        try {
            if (!VaultCrypto.decryptFile(context, encrypted, tmp)) return false
            tmp.inputStream().use { it.copyTo(output) }
            return true
        } finally { tmp.delete() }
    }
}
