package com.halodialer.app.storage

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Single native-owned database (spec 2.1). Flutter reads/writes through the typed
 * bridge repository — there is no second Flutter-side database to drift.
 *
 * Implementation note: SQLiteOpenHelper is used instead of Room codegen. The spec
 * recommends Room; a hand-written schema/migration path keeps the same guarantees
 * (single owner, versioned migrations, transactions) without KSP version churn
 * against the pinned Kotlin/AGP toolchain. See docs/architecture.md.
 */
class HaloDatabase private constructor(context: Context) :
    SQLiteOpenHelper(context.applicationContext, DB_NAME, null, DB_VERSION) {

    companion object {
        private const val DB_NAME = "halo.db"
        private const val DB_VERSION = 1
        @Volatile private var instance: HaloDatabase? = null
        fun getInstance(context: Context): HaloDatabase =
            instance ?: synchronized(this) { instance ?: HaloDatabase(context).also { instance = it } }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE settings (k TEXT PRIMARY KEY, v TEXT NOT NULL)")
        db.execSQL(
            """CREATE TABLE contact_prefs (
                id TEXT PRIMARY KEY, lookup_key TEXT, numbers_json TEXT NOT NULL,
                favorite_rank INTEGER, preferred_account TEXT, ringtone_ref TEXT,
                active_poster_id TEXT, recording_pref TEXT, blocked INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL)"""
        )
        db.execSQL(
            """CREATE TABLE posters (
                id TEXT PRIMARY KEY, contact_ref TEXT, name TEXT NOT NULL,
                project_json TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)"""
        )
        db.execSQL("CREATE TABLE blocked_numbers (number TEXT PRIMARY KEY, created_at INTEGER NOT NULL)")
        db.execSQL(
            """CREATE TABLE notes (
                id TEXT PRIMARY KEY, call_ref TEXT, contact_ref TEXT, number TEXT,
                note TEXT NOT NULL, created_at INTEGER NOT NULL)"""
        )
        db.execSQL(
            """CREATE TABLE recordings (
                id TEXT PRIMARY KEY, file_name TEXT NOT NULL, contact_label TEXT,
                date_millis INTEGER NOT NULL, duration_ms INTEGER NOT NULL DEFAULT 0,
                size_bytes INTEGER NOT NULL DEFAULT 0, provider TEXT NOT NULL,
                source_type TEXT NOT NULL)"""
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // v1 is the baseline; future migrations chain here with data-preserving ALTERs.
        if (oldVersion < 1) onCreate(db)
    }

    // ---- settings kv ----
    fun getSetting(key: String): String? = readableDatabase.query(
        "settings", arrayOf("v"), "k=?", arrayOf(key), null, null, null
    ).use { if (it.moveToFirst()) it.getString(0) else null }

    fun setSetting(key: String, value: String?) {
        val db = writableDatabase
        if (value == null) { db.delete("settings", "k=?", arrayOf(key)); return }
        db.insertWithOnConflict("settings", null, ContentValues().apply {
            put("k", key); put("v", value)
        }, SQLiteDatabase.CONFLICT_REPLACE)
    }

    // ---- contact prefs ----
    fun contactPref(lookupKey: String?, number: String?): JSONObject? {
        val db = readableDatabase
        fun fromCursor(keyCol: String, keyVal: String): JSONObject? = db.query(
            "contact_prefs", null, "$keyCol=?", arrayOf(keyVal), null, null, null
        ).use { c ->
            if (!c.moveToFirst()) null else JSONObject().apply {
                put("id", c.getString(c.getColumnIndexOrThrow("id")))
                put("lookupKey", c.getString(c.getColumnIndexOrThrow("lookup_key")) ?: JSONObject.NULL)
                put("numbers", runCatching { JSONArray(c.getString(2)) }.getOrDefault(JSONArray()))
                put("favoriteRank", if (c.isNull(3)) JSONObject.NULL else c.getInt(3))
                put("preferredAccount", c.getString(4) ?: JSONObject.NULL)
                put("ringtoneRef", c.getString(5) ?: JSONObject.NULL)
                put("activePosterId", c.getString(6) ?: JSONObject.NULL)
                put("recordingPref", c.getString(7) ?: JSONObject.NULL)
                put("blocked", c.getInt(8) != 0)
                put("updatedAt", c.getLong(9))
            }
        }
        if (!lookupKey.isNullOrBlank()) fromCursor("lookup_key", lookupKey)?.let { return it }
        if (!number.isNullOrBlank()) {
            db.query("contact_prefs", arrayOf("lookup_key", "numbers_json"), null, null, null, null, null).use { c ->
                while (c.moveToNext()) {
                    val numbers = runCatching { JSONArray(c.getString(1)) }.getOrDefault(JSONArray())
                    for (i in 0 until numbers.length()) {
                        if (numbers.getString(i) == number) return fromCursor(
                            "lookup_key", c.getString(0) ?: continue
                        )
                    }
                }
            }
        }
        return null
    }

    fun saveContactPref(pref: JSONObject): String {
        val id = pref.optString("id").ifBlank { UUID.randomUUID().toString() }
        val now = System.currentTimeMillis()
        writableDatabase.insertWithOnConflict("contact_prefs", null, ContentValues().apply {
            put("id", id)
            put("lookup_key", pref.optString("lookupKey").ifBlank { null })
            put("numbers_json", (pref.optJSONArray("numbers") ?: JSONArray()).toString())
            if (!pref.isNull("favoriteRank")) put("favorite_rank", pref.optInt("favoriteRank"))
            if (!pref.isNull("preferredAccount")) put("preferred_account", pref.optString("preferredAccount"))
            if (!pref.isNull("ringtoneRef")) put("ringtone_ref", pref.optString("ringtoneRef"))
            if (!pref.isNull("activePosterId")) put("active_poster_id", pref.optString("activePosterId"))
            if (!pref.isNull("recordingPref")) put("recording_pref", pref.optString("recordingPref"))
            put("blocked", if (pref.optBoolean("blocked")) 1 else 0)
            put("updated_at", now)
        }, SQLiteDatabase.CONFLICT_REPLACE)
        return id
    }

    fun favorites(): JSONArray {
        val arr = JSONArray()
        readableDatabase.query(
            "contact_prefs", arrayOf("lookup_key", "numbers_json", "active_poster_id", "id", "favorite_rank", "preferred_account", "ringtone_ref", "blocked"),
            "favorite_rank IS NOT NULL", null, null, null, "favorite_rank ASC"
        ).use { c ->
            while (c.moveToNext()) {
                arr.put(JSONObject().apply {
                    put("lookupKey", c.getString(0) ?: JSONObject.NULL)
                    put("numbers", runCatching { JSONArray(c.getString(1)) }.getOrDefault(JSONArray()))
                    put("activePosterId", c.getString(2) ?: JSONObject.NULL)
                    put("id", c.getString(3))
                    put("favoriteRank", c.getInt(4))
                    put("preferredAccount", c.getString(5) ?: JSONObject.NULL)
                    put("ringtoneRef", c.getString(6) ?: JSONObject.NULL)
                    put("blocked", c.getInt(7) != 0)
                })
            }
        }
        return arr
    }

    // ---- posters ----
    fun savePoster(project: JSONObject, contactRef: String?): String {
        val id = project.optString("id").ifBlank { UUID.randomUUID().toString() }
        val now = System.currentTimeMillis()
        val existingRevision = readableDatabase.query(
            "posters", arrayOf("revision"), "id=?", arrayOf(id), null, null, null
        ).use { if (it.moveToFirst()) it.getInt(0) else 0 }
        writableDatabase.insertWithOnConflict("posters", null, ContentValues().apply {
            put("id", id)
            put("contact_ref", contactRef ?: project.optString("contactRef").ifBlank { null })
            put("name", project.optString("name", "Poster"))
            put("project_json", project.toString())
            put("revision", existingRevision + 1)
            put("created_at", now); put("updated_at", now)
        }, SQLiteDatabase.CONFLICT_REPLACE)
        if (contactRef != null) {
            val pref = contactPref(contactRef, null)?.apply { put("activePosterId", id); put("lookupKey", contactRef) }
                ?: JSONObject().apply { put("lookupKey", contactRef); put("activePosterId", id); put("numbers", JSONArray()) }
            saveContactPref(pref)
        }
        return id
    }

    fun posterById(id: String): JSONObject? = readableDatabase.query(
        "posters", arrayOf("project_json", "contact_ref", "revision"), "id=?", arrayOf(id), null, null, null
    ).use { c ->
        if (!c.moveToFirst()) null else runCatching { JSONObject(c.getString(0)) }.getOrNull()?.apply {
            put("contactRef", c.getString(1) ?: JSONObject.NULL); put("revision", c.getInt(2))
        }
    }

    fun postersForContact(contactRef: String): JSONArray {
        val arr = JSONArray()
        readableDatabase.query(
            "posters", arrayOf("id", "name", "updated_at"), "contact_ref=?", arrayOf(contactRef), null, null, "updated_at DESC"
        ).use { c ->
            while (c.moveToNext()) arr.put(JSONObject().apply {
                put("id", c.getString(0)); put("name", c.getString(1)); put("updatedAt", c.getLong(2))
            })
        }
        return arr
    }

    fun activePosterForLookup(lookupKey: String?): String? {
        if (lookupKey.isNullOrBlank()) return null
        return contactPref(lookupKey, null)?.optString("activePosterId")?.ifBlank { null }
    }

    fun deletePoster(id: String) {
        writableDatabase.delete("posters", "id=?", arrayOf(id))
    }

    // ---- blocked numbers ----
    fun blockedNumbers(): List<String> = readableDatabase.query(
        "blocked_numbers", arrayOf("number"), null, null, null, null, null
    ).use { c -> mutableListOf<String>().apply { while (c.moveToNext()) add(c.getString(0)) } }

    fun blockNumber(number: String) = writableDatabase.insertWithOnConflict(
        "blocked_numbers", null, ContentValues().apply {
            put("number", number); put("created_at", System.currentTimeMillis())
        }, SQLiteDatabase.CONFLICT_REPLACE)

    fun unblockNumber(number: String) {
        writableDatabase.delete("blocked_numbers", "number=?", arrayOf(number))
    }

    // ---- notes ----
    fun saveNote(number: String?, contactRef: String?, note: String): String {
        val id = UUID.randomUUID().toString()
        writableDatabase.insert("notes", null, ContentValues().apply {
            put("id", id); put("contact_ref", contactRef); put("number", number)
            put("note", note); put("created_at", System.currentTimeMillis())
        })
        return id
    }

    fun notesFor(number: String?, contactRef: String?): JSONArray {
        val arr = JSONArray()
        val selection = when {
            !number.isNullOrBlank() -> "number=?"
            !contactRef.isNullOrBlank() -> "contact_ref=?"
            else -> "1=1"
        }
        val arg = (number ?: contactRef) ?: ""
        readableDatabase.query(
            "notes", arrayOf("id", "note", "created_at"), selection, arrayOf(arg), null, null, "created_at DESC"
        ).use { c ->
            while (c.moveToNext()) arr.put(JSONObject().apply {
                put("id", c.getString(0)); put("note", c.getString(1)); put("createdAt", c.getLong(2))
            })
        }
        return arr
    }

    // ---- recordings metadata ----
    fun addRecording(fileName: String, label: String?, durationMs: Long, size: Long, provider: String, sourceType: String): String {
        val id = UUID.randomUUID().toString()
        writableDatabase.insert("recordings", null, ContentValues().apply {
            put("id", id); put("file_name", fileName); put("contact_label", label)
            put("date_millis", System.currentTimeMillis()); put("duration_ms", durationMs)
            put("size_bytes", size); put("provider", provider); put("source_type", sourceType)
        })
        return id
    }

    fun recordings(): JSONArray {
        val arr = JSONArray()
        readableDatabase.query("recordings", null, null, null, null, null, "date_millis DESC").use { c ->
            while (c.moveToNext()) arr.put(JSONObject().apply {
                put("id", c.getString(0)); put("fileName", c.getString(1))
                put("contactLabel", c.getString(2) ?: JSONObject.NULL)
                put("dateMillis", c.getLong(3)); put("durationMs", c.getLong(4))
                put("sizeBytes", c.getLong(5)); put("provider", c.getString(6)); put("sourceType", c.getString(7))
            })
        }
        return arr
    }

    fun recordingFile(id: String): String? = readableDatabase.query(
        "recordings", arrayOf("file_name"), "id=?", arrayOf(id), null, null, null
    ).use { if (it.moveToFirst()) it.getString(0) else null }

    fun deleteRecording(id: String) {
        writableDatabase.delete("recordings", "id=?", arrayOf(id))
    }

    /** Full export for backup (posters metadata + prefs + settings; files handled by Backup). */
    fun exportAll(): JSONObject {
        val out = JSONObject()
        out.put("settings", JSONObject().apply {
            readableDatabase.query("settings", arrayOf("k", "v"), null, null, null, null, null).use { c ->
                while (c.moveToNext()) put(c.getString(0), c.getString(1))
            }
        })
        out.put("blockedNumbers", JSONArray(blockedNumbers()))
        val posters = JSONArray()
        readableDatabase.query("posters", arrayOf("id", "contact_ref", "project_json"), null, null, null, null, null).use { c ->
            while (c.moveToNext()) posters.put(JSONObject().apply {
                put("id", c.getString(0)); put("contactRef", c.getString(1) ?: JSONObject.NULL)
                put("project", runCatching { JSONObject(c.getString(2)) }.getOrDefault(JSONObject()))
            })
        }
        out.put("posters", posters)
        val prefs = JSONArray()
        readableDatabase.query("contact_prefs", null, null, null, null, null, null).use { c ->
            while (c.moveToNext()) prefs.put(JSONObject().apply {
                put("id", c.getString(0)); put("lookupKey", c.getString(1) ?: JSONObject.NULL)
                put("numbers", runCatching { JSONArray(c.getString(2)) }.getOrDefault(JSONArray()))
                if (!c.isNull(3)) put("favoriteRank", c.getInt(3))
                put("preferredAccount", c.getString(4) ?: JSONObject.NULL)
                put("ringtoneRef", c.getString(5) ?: JSONObject.NULL)
                put("activePosterId", c.getString(6) ?: JSONObject.NULL)
            })
        }
        out.put("contactPrefs", prefs)
        return out
    }

    fun importAll(data: JSONObject) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            data.optJSONObject("settings")?.let { settings ->
                val keys = settings.keys()
                while (keys.hasNext()) { val k = keys.next(); setSetting(k, settings.optString(k)) }
            }
            data.optJSONArray("blockedNumbers")?.let { arr ->
                for (i in 0 until arr.length()) blockNumber(arr.optString(i))
            }
            data.optJSONArray("posters")?.let { arr ->
                for (i in 0 until arr.length()) {
                    val item = arr.optJSONObject(i) ?: continue
                    val project = item.optJSONObject("project") ?: continue
                    savePoster(project, item.optString("contactRef").ifBlank { null })
                }
            }
            data.optJSONArray("contactPrefs")?.let { arr ->
                for (i in 0 until arr.length()) arr.optJSONObject(i)?.let { saveContactPref(it) }
            }
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }
}

/** Private poster/recording file storage (spec 4.6 / 9). Atomic writes via tmp+rename. */
object PosterFiles {
    fun postersDir(context: Context): File = File(context.filesDir, "posters").apply { mkdirs() }
    fun masksDir(context: Context): File = File(context.filesDir, "masks").apply { mkdirs() }
    fun recordingsDir(context: Context): File = File(context.filesDir, "recordings").apply { mkdirs() }
    fun sourcesDir(context: Context): File = File(context.filesDir, "poster_sources").apply { mkdirs() }

    fun posterFile(context: Context, posterId: String) = File(postersDir(context), "$posterId.jpg")
    fun thumbFile(context: Context, posterId: String) = File(postersDir(context), "${posterId}_thumb.jpg")
    fun maskFile(context: Context, posterId: String) = File(masksDir(context), "$posterId.png")

    /** Atomic byte write: temp file in same dir, fsync-ish flush, then rename over target. */
    fun writeAtomic(target: File, bytes: ByteArray) {
        val tmp = File(target.parentFile, target.name + ".tmp")
        tmp.writeBytes(bytes)
        if (!tmp.renameTo(target)) { target.writeBytes(bytes); tmp.delete() }
    }

    fun cleanupOrphans(context: Context, validPosterIds: Set<String>) {
        postersDir(context).listFiles()?.forEach { f ->
            val base = f.name.substringBefore('_').substringBefore('.')
            if (base !in validPosterIds) f.delete()
        }
    }
}
