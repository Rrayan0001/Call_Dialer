package com.halodialer.app.storage

import android.content.Context
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/**
 * User-initiated backup/restore (spec 7): a versioned zip containing the JSON
 * manifest (settings, prefs, blocked numbers, poster projects) plus poster
 * image/mask files. Restore validates entry names (no traversal), entry count
 * and total size before touching app storage. Contacts and OS call history are
 * never overwritten — restored poster settings re-link via verified lookup keys
 * and normalized numbers only.
 */
object Backup {
    const val FORMAT_VERSION = 1
    private const val MAX_ENTRIES = 500
    private const val MAX_TOTAL_BYTES = 512L * 1024 * 1024

    fun exportZip(context: Context): ByteArray {
        val db = HaloDatabase.getInstance(context)
        val manifest = db.exportAll().apply { put("formatVersion", FORMAT_VERSION) }
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use { zip ->
            zip.putNextEntry(ZipEntry("halo-backup.json"))
            zip.write(manifest.toString().toByteArray(Charsets.UTF_8))
            zip.closeEntry()
            PosterFiles.postersDir(context).listFiles()?.forEach { file ->
                zip.putNextEntry(ZipEntry("posters/${file.name}"))
                zip.write(file.readBytes())
                zip.closeEntry()
            }
            PosterFiles.masksDir(context).listFiles()?.forEach { file ->
                zip.putNextEntry(ZipEntry("masks/${file.name}"))
                zip.write(file.readBytes())
                zip.closeEntry()
            }
        }
        return out.toByteArray()
    }

    fun importZip(context: Context, bytes: ByteArray): String {
        val db = HaloDatabase.getInstance(context)
        var manifest: JSONObject? = null
        var entries = 0
        var total = 0L
        val staged = mutableListOf<Pair<String, ByteArray>>()
        ZipInputStream(bytes.inputStream()).use { zip ->
            var entry = zip.nextEntry
            while (entry != null) {
                entries++
                if (entries > MAX_ENTRIES) throw IllegalArgumentException("Backup has too many entries")
                total += entry.size.coerceAtLeast(0)
                if (total > MAX_TOTAL_BYTES) throw IllegalArgumentException("Backup is too large")
                val name = entry.name
                // Path-traversal / absolute-path guard (spec 7).
                if (name.contains("..") || name.startsWith("/") || name.contains("\\"))
                    throw IllegalArgumentException("Unsafe entry in backup: $name")
                val data = zip.readBytes()
                when {
                    name == "halo-backup.json" -> manifest = JSONObject(String(data, Charsets.UTF_8))
                    name.startsWith("posters/") || name.startsWith("masks/") -> staged.add(name to data)
                    else -> { /* unknown entries ignored */ }
                }
                zip.closeEntry()
                entry = zip.nextEntry
            }
        }
        val manifestJson = manifest ?: throw IllegalArgumentException("Missing halo-backup.json in archive")
        val version = manifestJson.optInt("formatVersion", 0)
        if (version != FORMAT_VERSION)
            throw IllegalArgumentException("Unsupported backup format version: $version")
        // Write files first, then DB rows (DB import links active posters by id).
        staged.forEach { (name, data) ->
            val dir = if (name.startsWith("posters/")) PosterFiles.postersDir(context) else PosterFiles.masksDir(context)
            val file = File(dir, name.substringAfter('/'))
            PosterFiles.writeAtomic(file, data)
        }
        db.importAll(manifestJson)
        return "Restored backup (format v$FORMAT_VERSION): ${staged.size} poster file(s) imported."
    }
}
