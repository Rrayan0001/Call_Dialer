package com.halodialer.app.bridge

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.halodialer.app.MainActivity
import com.halodialer.app.contacts.ContactsRepository
import com.halodialer.app.notifications.CallNotifier
import com.halodialer.app.recording.RecordingLibrary
import com.halodialer.app.recording.UnavailableRecordingProvider
import com.halodialer.app.recording.VaultCrypto
import com.halodialer.app.segmentation.Segmentation
import com.halodialer.app.storage.Backup
import com.halodialer.app.storage.HaloDatabase
import com.halodialer.app.storage.PosterFiles
import com.halodialer.app.telecom.CallRepository
import com.halodialer.app.telecom.HaloError
import com.halodialer.app.telecom.HaloException
import com.halodialer.app.telecom.RoleHelper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Typed platform bridge (spec 8): MethodChannel `com.halodialer.app/bridge` +
 * EventChannel `com.halodialer.app/call_events`.
 * Commands validate role/session and return typed errors. No raw multi-megabyte
 * images round-trip repeatedly: poster bytes cross once at save; afterwards
 * Flutter loads private file paths.
 */
object HaloBridge {
    const val CHANNEL = "com.halodialer.app/bridge"
    const val EVENTS = "com.halodialer.app/call_events"

    const val REQ_ROLE = 4101
    const val REQ_PERMISSIONS = 4102
    const val REQ_RINGTONE = 4103
    const val REQ_OPEN_RECORDING = 4104
    const val REQ_OPEN_BACKUP = 4105
    const val REQ_CREATE_BACKUP = 4106
    const val REQ_EXPORT_RECORDING = 4107

    private val main = Handler(Looper.getMainLooper())
    private val bg = Executors.newFixedThreadPool(3)

    @Volatile var activity: MainActivity? = null
    @Volatile var pendingDialNumber: String? = null

    private var pendingRoleResult: MethodChannel.Result? = null
    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingRingtoneResult: MethodChannel.Result? = null
    private var pendingRecordingImportResult: MethodChannel.Result? = null
    private var pendingBackupOpenResult: MethodChannel.Result? = null
    private var pendingBackupCreateResult: MethodChannel.Result? = null
    private var pendingRecordingExportResult: MethodChannel.Result? = null
    private var recordingExportId: String? = null
    private var eventSink: EventChannel.EventSink? = null

    private val callListener: (List<com.halodialer.app.telecom.CallSnapshotDto>) -> Unit = { snaps ->
        val payload = snaps.map { it.toJson().let { json -> jsonToMap(json) } }
        main.post { eventSink?.success(payload) }
    }

    fun attach(act: MainActivity, engine: FlutterEngine) {
        activity = act
        CallNotifier.ensureChannels(act)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler { call, result -> handle(act, call.method, call.arguments, result) }
        EventChannel(engine.dartExecutor.binaryMessenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                eventSink = sink
                CallRepository.listeners.add(callListener)
                val payload = CallRepository.snapshot().map { jsonToMap(it.toJson()) }
                main.post { sink?.success(payload) }
            }
            override fun onCancel(arguments: Any?) {
                CallRepository.listeners.remove(callListener)
                eventSink = null
            }
        })
    }

    fun detach() {
        CallRepository.listeners.remove(callListener)
        activity = null
    }

    // ---- Activity results (SAF, role, ringtone, permissions) ----

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val act = activity ?: return
        when (requestCode) {
            REQ_ROLE -> {
                pendingRoleResult?.let { r ->
                    pendingRoleResult = null
                    reply(r) { r.success(mapOf("held" to RoleHelper.isDialerRoleHeld(act))) }
                }
            }
            REQ_RINGTONE -> {
                pendingRingtoneResult?.let { r ->
                    pendingRingtoneResult = null
                    val uri = if (resultCode == Activity.RESULT_OK) {
                        data?.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)?.toString()
                    } else null
                    reply(r) { r.success(uri) }
                }
            }
            REQ_OPEN_RECORDING -> {
                pendingRecordingImportResult?.let { r ->
                    pendingRecordingImportResult = null
                    val uri = data?.data
                    if (uri == null) reply(r) { r.success(null) }
                    else bg.execute {
                        runCatching {
                            val name = queryDisplayName(act, uri) ?: "recording.m4a"
                            val id = RecordingLibrary.importFromUri(act, uri, name, null)
                            reply(r) { r.success(mapOf("id" to id)) }
                        }.onFailure { e -> replyError(r, HaloError.SYSTEM_REJECTED, e.message) }
                    }
                }
            }
            REQ_OPEN_BACKUP -> {
                pendingBackupOpenResult?.let { r ->
                    pendingBackupOpenResult = null
                    val uri = data?.data
                    if (uri == null) reply(r) { r.success(null) }
                    else bg.execute {
                        runCatching {
                            val bytes = act.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                                ?: throw IllegalStateException("Could not read backup file")
                            val message = Backup.importZip(act, bytes)
                            reply(r) { r.success(mapOf("message" to message)) }
                        }.onFailure { e -> replyError(r, HaloError.SYSTEM_REJECTED, e.message) }
                    }
                }
            }
            REQ_CREATE_BACKUP -> {
                pendingBackupCreateResult?.let { r ->
                    pendingBackupCreateResult = null
                    val uri = data?.data
                    if (uri == null) reply(r) { r.success(false) }
                    else bg.execute {
                        runCatching {
                            val bytes = Backup.exportZip(act)
                            val written = act.contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                            reply(r) { r.success(written != null) }
                        }.onFailure { e -> replyError(r, HaloError.STORAGE_FULL, e.message) }
                    }
                }
            }
            REQ_EXPORT_RECORDING -> {
                val result = pendingRecordingExportResult ?: return
                pendingRecordingExportResult = null
                val uri = data?.data
                val id = recordingExportId
                recordingExportId = null
                if (uri == null || id == null) { reply(result) { result.success(false) }; return }
                bg.execute {
                    runCatching {
                        val ok = act.contentResolver.openOutputStream(uri)?.use { out ->
                            RecordingLibrary.exportTo(act, id, out)
                        } ?: false
                        reply(result) { result.success(ok) }
                    }.onFailure { e -> replyError(result, HaloError.SYSTEM_REJECTED, e.message) }
                }
            }
        }
    }

    fun onRequestPermissionsResult(granted: Map<String, Boolean>) {
        pendingPermResult?.let { r ->
            pendingPermResult = null
            reply(r) { r.success(granted) }
        }
    }

    private fun queryDisplayName(context: Context, uri: Uri): String? =
        runCatching {
            context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        }.getOrNull()

    private fun reply(result: MethodChannel.Result, block: () -> Unit) {
        main.post { runCatching(block) }
    }

    private fun replyError(result: MethodChannel.Result, code: String, message: String?) {
        main.post { runCatching { result.error(code, message, null) } }
    }

    private inline fun <T> bgCall(result: MethodChannel.Result, crossinline block: () -> T) {
        bg.execute {
            runCatching { block() }
                .onSuccess { value -> reply(result) { result.success(value) } }
                .onFailure { e ->
                    if (e is HaloException) replyError(result, e.code, e.message)
                    else replyError(result, HaloError.UNKNOWN, e.message)
                }
        }
    }

    // ---- Method dispatch ----

    private fun handle(context: Context, method: String, args: Any?, result: MethodChannel.Result) {
        val act = activity
        when (method) {
            "getCapabilities" -> bgCall(result) { capabilities(context) }
            "getInitialDialNumber" -> {
                val number = pendingDialNumber; pendingDialNumber = null
                result.success(number)
            }
            "requestDialerRole" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                val intent = RoleHelper.createRequestIntent(act)
                if (intent == null) {
                    result.success(mapOf("held" to RoleHelper.isDialerRoleHeld(act), "available" to false))
                    return
                }
                pendingRoleResult = result
                runCatching { act.startActivityForResult(intent, REQ_ROLE) }
                    .onFailure { pendingRoleResult = null; result.success(mapOf("held" to false, "available" to true)) }
            }
            "openSms", "shareText" -> {
                if (act == null) { result.success(false); return }
                val a = args as? Map<*, *>
                val intent = if (method == "openSms") {
                    Intent(Intent.ACTION_SENDTO, android.net.Uri.parse("smsto:${a?.get("number")}"))
                } else {
                    Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, a?.get("text")?.toString() ?: "")
                    }
                }
                result.success(runCatching { act.startActivity(intent) }.isSuccess)
            }
            "requestPermissions" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                @Suppress("UNCHECKED_CAST")
                val perms = (args as? List<*>)?.map { it.toString() } ?: emptyList()
                val missing = perms.filter {
                    ContextCompat.checkSelfPermission(act, it) != PackageManager.PERMISSION_GRANTED
                }
                if (missing.isEmpty()) { result.success(perms.associateWith { true }); return }
                pendingPermResult = result
                ActivityCompat.requestPermissions(act, missing.toTypedArray(), REQ_PERMISSIONS)
            }
            "getCallSnapshot" -> bgCall(result) {
                CallRepository.snapshot().map { jsonToMap(it.toJson()) }
            }
            "getPhoneAccounts" -> bgCall(result) {
                CallRepository.phoneAccounts(context).map {
                    mapOf("id" to it.id, "label" to it.label, "isEnabled" to it.isEnabled, "isVideoCapable" to it.isVideoCapable)
                }
            }
            "placeCall" -> {
                val a = args as? Map<*, *> ?: return result.error(HaloError.SYSTEM_REJECTED, "Missing arguments", null)
                val number = a["number"]?.toString() ?: ""
                val accountId = a["accountId"]?.toString()
                bgCall(result) { CallRepository.placeCall(context, number, accountId); true }
            }
            "answer", "reject", "disconnect", "hold", "unhold", "merge", "swap" -> {
                val a = args as? Map<*, *> ?: return result.error(HaloError.STALE_CALL, "Missing session", null)
                val sid = a["sessionId"]?.toString() ?: return result.error(HaloError.STALE_CALL, "Missing session", null)
                bgCall(result) {
                    when (method) {
                        "answer" -> CallRepository.answer(sid, (a["videoState"] as? Number)?.toInt() ?: 0)
                        "reject" -> CallRepository.reject(sid, a["message"]?.toString(), a["respondViaText"] == true)
                        "disconnect" -> CallRepository.disconnect(sid)
                        "hold" -> CallRepository.hold(sid)
                        "unhold" -> CallRepository.unhold(sid)
                        "merge" -> CallRepository.merge(sid)
                        else -> CallRepository.swap(sid)
                    }
                    true
                }
            }
            "setMute" -> {
                val enabled = (args as? Map<*, *>)?.get("enabled") == true
                bgCall(result) { CallRepository.setMuted(enabled); true }
            }
            "requestAudioEndpoint" -> {
                val id = (args as? Map<*, *>)?.get("endpointId")?.toString() ?: ""
                bgCall(result) { CallRepository.requestEndpoint(id); endpointsPayload() }
            }
            "getAudioEndpoints" -> bgCall(result) { endpointsPayload() }
            "startDtmf" -> {
                val a = args as? Map<*, *> ?: return result.error(HaloError.STALE_CALL, "Missing args", null)
                bgCall(result) {
                    CallRepository.startDtmf(a["sessionId"].toString(), a["digit"].toString().firstOrNull() ?: '1')
                    true
                }
            }
            "stopDtmf" -> {
                val sid = (args as? Map<*, *>)?.get("sessionId")?.toString() ?: ""
                bgCall(result) { CallRepository.stopDtmf(sid); true }
            }

            "createContact", "openDefaultApps" -> {
                if (act == null) { result.success(false); return }
                val intent = if (method == "createContact") {
                    Intent(Intent.ACTION_INSERT, android.provider.ContactsContract.Contacts.CONTENT_URI).apply {
                        putExtra(android.provider.ContactsContract.Intents.Insert.PHONE, (args as? Map<*, *>)?.get("number") as? String)
                    }
                } else Intent(android.provider.Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS)
                result.success(runCatching { act.startActivity(intent) }.isSuccess)
            }
            "queryContacts" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    ContactsRepository.queryContacts(
                        context, a?.get("query")?.toString(),
                        (a?.get("limit") as? Number)?.toInt() ?: 200,
                        (a?.get("offset") as? Number)?.toInt() ?: 0
                    ).map { jsonToMap(it.toJson()) }
                }
            }
            "lookupContact" -> {
                val number = (args as? Map<*, *>)?.get("number")?.toString() ?: ""
                bgCall(result) { ContactsRepository.lookupByNumber(context, number)?.let { jsonToMap(it.toJson()) } }
            }
            "queryCallLog" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    ContactsRepository.queryCallLog(
                        context, a?.get("filter")?.toString(),
                        (a?.get("limit") as? Number)?.toInt() ?: 200,
                        (a?.get("offset") as? Number)?.toInt() ?: 0
                    ).map { jsonToMap(it.toJson()) }
                }
            }
            "deleteCallLog" -> {
                val id = (args as? Map<*, *>)?.get("id")?.toString() ?: ""
                bgCall(result) { ContactsRepository.deleteCallLogEntry(context, id) }
            }
            "setContactFavorite" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    ContactsRepository.setFavorite(context, a?.get("contactId")?.toString() ?: "", a?.get("favorite") == true)
                }
            }
            "pickRingtone" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                pendingRingtoneResult = result
                val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                    putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_RINGTONE)
                    putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Select ringtone")
                    putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, null as Uri?)
                }
                runCatching { act.startActivityForResult(intent, REQ_RINGTONE) }
                    .onFailure { pendingRingtoneResult = null; result.success(null) }
            }
            "setContactRingtone" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    ContactsRepository.setRingtone(context, a?.get("contactId")?.toString() ?: "", a?.get("ringtoneUri")?.toString())
                }
            }

            "getContactPref" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    HaloDatabase.getInstance(context).contactPref(a?.get("lookupKey")?.toString(), a?.get("number")?.toString())
                        ?.let { jsonToMap(it) }
                }
            }
            "saveContactPref" -> {
                val jsonStr = (args as? Map<*, *>)?.get("prefJson")?.toString() ?: "{}"
                bgCall(result) { HaloDatabase.getInstance(context).saveContactPref(JSONObject(jsonStr)) }
            }
            "getFavorites" -> bgCall(result) { jsonToMap(HaloDatabase.getInstance(context).favorites()) }
            "starredContacts" -> bgCall(result) {
                ContactsRepository.queryContacts(context, null, starredOnly = true).map { jsonToMap(it.toJson()) }
            }
            "savePoster" -> handleSavePoster(context, args, result)
            "getPoster" -> {
                val id = (args as? Map<*, *>)?.get("posterId")?.toString() ?: ""
                bgCall(result) { HaloDatabase.getInstance(context).posterById(id)?.toString() }
            }
            "listPosters" -> {
                val ref = (args as? Map<*, *>)?.get("contactRef")?.toString() ?: ""
                bgCall(result) { jsonToMap(HaloDatabase.getInstance(context).postersForContact(ref)) }
            }
            "deletePoster" -> {
                val id = (args as? Map<*, *>)?.get("posterId")?.toString() ?: ""
                bgCall(result) {
                    HaloDatabase.getInstance(context).deletePoster(id)
                    PosterFiles.posterFile(context, id).delete()
                    PosterFiles.thumbFile(context, id).delete()
                    PosterFiles.maskFile(context, id).delete()
                    true
                }
            }
            "getPosterPath" -> {
                val a = args as? Map<*, *>
                val id = a?.get("posterId")?.toString() ?: ""
                val kind = a?.get("kind")?.toString() ?: "poster"
                bgCall(result) {
                    val file = when (kind) {
                        "thumb" -> PosterFiles.thumbFile(context, id)
                        "mask" -> PosterFiles.maskFile(context, id)
                        else -> PosterFiles.posterFile(context, id)
                    }
                    if (file.exists()) file.absolutePath else null
                }
            }
            "callerThumbnail" -> {
                val number = (args as? Map<*, *>)?.get("number") as? String ?: ""
                bgCall(result) {
                    val db = HaloDatabase.getInstance(context)
                    val contact = ContactsRepository.lookupByNumber(context, number)
                    val poster = db.activePosterForLookup(contact?.lookupKey)
                        ?: db.contactPref(null, number)?.optString("activePosterId")
                    val thumb = poster?.let { PosterFiles.thumbFile(context, it) }
                    if (thumb?.isFile == true) return@bgCall thumb.readBytes()
                    val photo = contact?.photoUri ?: return@bgCall null
                    runCatching {
                        val bitmap = context.contentResolver.loadThumbnail(android.net.Uri.parse(photo), android.util.Size(320, 400), null)
                        java.io.ByteArrayOutputStream().use { out ->
                            bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, out)
                            out.toByteArray()
                        }
                    }.getOrNull()
                }
            }
            "openVoicemailSettings" -> {
                result.success(act != null && runCatching {
                    act.startActivity(Intent(android.telephony.TelephonyManager.ACTION_CONFIGURE_VOICEMAIL))
                }.isSuccess)
            }
            "activePosterPathForNumber" -> {
                val number = (args as? Map<*, *>)?.get("number")?.toString() ?: ""
                bgCall(result) {
                    val db = HaloDatabase.getInstance(context)
                    val contact = ContactsRepository.lookupByNumber(context, number)
                    val posterId = db.activePosterForLookup(contact?.lookupKey)
                        ?: db.contactPref(null, number)?.optString("activePosterId")?.ifBlank { null }
                    val file = posterId?.let { PosterFiles.posterFile(context, it) }
                    if (file != null && file.exists()) file.absolutePath else null
                }
            }
            "segmentImage" -> handleSegment(context, args, result)
            "clearPosterCache" -> bgCall(result) {
                val db = HaloDatabase.getInstance(context)
                val ids = mutableSetOf<String>()
                db.exportAll().optJSONArray("posters")?.let { arr ->
                    for (i in 0 until arr.length()) arr.optJSONObject(i)?.optString("id")?.let { ids.add(it) }
                }
                PosterFiles.cleanupOrphans(context, ids)
                true
            }

            "getBlockedNumbers" -> bgCall(result) { HaloDatabase.getInstance(context).blockedNumbers() }
            "blockNumber" -> {
                val n = (args as? Map<*, *>)?.get("number")?.toString() ?: ""
                bgCall(result) { HaloDatabase.getInstance(context).blockNumber(n); true }
            }
            "unblockNumber" -> {
                val n = (args as? Map<*, *>)?.get("number")?.toString() ?: ""
                bgCall(result) { HaloDatabase.getInstance(context).unblockNumber(n); true }
            }
            "saveNote" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    HaloDatabase.getInstance(context).saveNote(
                        a?.get("number")?.toString(), a?.get("contactRef")?.toString(),
                        a?.get("note")?.toString() ?: ""
                    )
                }
            }
            "getNotes" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    jsonToMap(HaloDatabase.getInstance(context).notesFor(a?.get("number")?.toString(), a?.get("contactRef")?.toString()))
                }
            }
            "getSettings" -> bgCall(result) {
                val db = HaloDatabase.getInstance(context)
                mapOf(
                    "themeMode" to (db.getSetting("themeMode") ?: "system"),
                    "glassIntensity" to (db.getSetting("glassIntensity")?.toDoubleOrNull() ?: 0.6),
                    "reduceMotion" to (db.getSetting("reduceMotion") == "true"),
                    "haptics" to (db.getSetting("haptics") != "false"),
                    "lockPrivacy" to (db.getSetting("lockPrivacy") ?: "full"),
                    "defaultAccountId" to db.getSetting("defaultAccountId"),
                    "speedDial" to (db.getSetting("speedDial") ?: "{}"),
                    "layout" to (db.getSetting("layout") ?: "unified")
                )
            }
            "saveSetting" -> {
                val a = args as? Map<*, *>
                bgCall(result) {
                    val key = a?.get("key")?.toString() ?: ""
                    val value = a?.get("value")?.toString()
                    HaloDatabase.getInstance(context).setSetting(key, value)
                    true
                }
            }

            "getRecordingCapabilities" -> bgCall(result) { recordingCapsPayload() }
            "importRecording" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                pendingRecordingImportResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "audio/*"
                }
                runCatching { act.startActivityForResult(intent, REQ_OPEN_RECORDING) }
                    .onFailure { pendingRecordingImportResult = null; result.success(null) }
            }
            "listRecordings" -> bgCall(result) { jsonToMap(HaloDatabase.getInstance(context).recordings()) }
            "playRecording" -> {
                val id = (args as? Map<*, *>)?.get("id")?.toString() ?: ""
                bgCall(result) { RecordingLibrary.play(context, id); true }
            }
            "pauseRecording" -> bgCall(result) { RecordingLibrary.pause(); true }
            "resumeRecording" -> bgCall(result) { RecordingLibrary.resume(); true }
            "stopRecording" -> bgCall(result) { RecordingLibrary.stop(); true }
            "deleteRecording" -> {
                val id = (args as? Map<*, *>)?.get("id")?.toString() ?: ""
                bgCall(result) { RecordingLibrary.delete(context, id); true }
            }
            "exportRecording" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                val a = args as? Map<*, *>
                recordingExportId = a?.get("id")?.toString()
                pendingRecordingExportResult = result
                val name = a?.get("fileName")?.toString() ?: "recording.m4a"
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "audio/*"
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                runCatching { act.startActivityForResult(intent, REQ_EXPORT_RECORDING) }
                    .onFailure { pendingRecordingExportResult = null; recordingExportId = null; result.success(false) }
            }
            "exportBackup" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                pendingBackupCreateResult = result
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/zip"
                    putExtra(Intent.EXTRA_TITLE, "halo-backup.zip")
                }
                runCatching { act.startActivityForResult(intent, REQ_CREATE_BACKUP) }
                    .onFailure { pendingBackupCreateResult = null; result.success(false) }
            }
            "importBackup" -> {
                if (act == null) { result.error(HaloError.UNKNOWN, "Activity unavailable", null); return }
                pendingBackupOpenResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/zip"
                }
                runCatching { act.startActivityForResult(intent, REQ_OPEN_BACKUP) }
                    .onFailure { pendingBackupOpenResult = null; result.success(null) }
            }
            "getDiagnostics" -> bgCall(result) { diagnostics(context) }

            else -> result.notImplemented()
        }
    }

    private fun endpointsPayload(): List<Map<String, Any?>> =
        CallRepository.endpoints().map { mapOf("id" to it.id, "name" to it.name, "type" to it.type, "isCurrent" to it.isCurrent) }

    private fun capabilities(context: Context): Map<String, Any?> {
        val nm = context.getSystemService(NotificationManager::class.java)
        val canFsi = if (Build.VERSION.SDK_INT >= 34) runCatching { nm?.canUseFullScreenIntent() }.getOrDefault(true) else true
        val segAvailable = runCatching {
            Class.forName("com.google.mlkit.vision.segmentation.Segmentation"); true
        }.getOrDefault(false)
        val rec = UnavailableRecordingProvider.capabilities()
        return mapOf(
            "apiLevel" to Build.VERSION.SDK_INT,
            "manufacturer" to Build.MANUFACTURER,
            "model" to Build.MODEL,
            "brand" to Build.BRAND,
            "osRelease" to Build.VERSION.RELEASE,
            "roleAvailable" to RoleHelper.isRoleAvailable(context),
            "roleHeld" to RoleHelper.isDialerRoleHeld(context),
            "screeningAvailable" to RoleHelper.screeningRoleAvailable(context),
            "screeningHeld" to RoleHelper.screeningRoleHeld(context),
            "hasCallPhone" to (ContextCompat.checkSelfPermission(context, Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED),
            "hasReadContacts" to ContactsRepository.hasContactsPermission(context),
            "hasWriteContacts" to (ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_CONTACTS) == PackageManager.PERMISSION_GRANTED),
            "hasReadCallLog" to ContactsRepository.hasCallLogPermission(context),
            "hasPostNotifications" to (Build.VERSION.SDK_INT < 33 ||
                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED),
            "canUseFullScreenIntent" to canFsi,
            "vaultAvailable" to VaultCrypto.isAvailable(context),
            "segmentationAvailable" to segAvailable,
            "recording" to mapOf(
                "state" to rec.state, "manual" to rec.manual, "automatic" to rec.automatic,
                "routesSupported" to rec.routesSupported, "consentRequired" to rec.consentRequired,
                "announcementRequired" to rec.announcementRequired, "providerName" to rec.providerName,
                "reasonUnavailable" to rec.reasonUnavailable
            )
        )
    }

    private fun recordingCapsPayload(): Map<String, Any?> {
        val rec = UnavailableRecordingProvider.capabilities()
        return mapOf(
            "state" to rec.state, "manual" to rec.manual, "automatic" to rec.automatic,
            "routesSupported" to rec.routesSupported, "consentRequired" to rec.consentRequired,
            "announcementRequired" to rec.announcementRequired, "providerName" to rec.providerName,
            "reasonUnavailable" to rec.reasonUnavailable
        )
    }

    private fun diagnostics(context: Context): Map<String, Any?> {
        // Redacted by design (spec 9): no numbers, names, or recordings.
        val caps = capabilities(context)
        val accounts = runCatching { CallRepository.phoneAccounts(context) }.getOrDefault(emptyList())
        return mapOf(
            "apiLevel" to caps["apiLevel"], "model" to caps["model"],
            "brand" to caps["brand"], "osRelease" to caps["osRelease"],
            "roleHeld" to caps["roleHeld"], "roleAvailable" to caps["roleAvailable"],
            "screeningHeld" to caps["screeningHeld"],
            "canUseFullScreenIntent" to caps["canUseFullScreenIntent"],
            "hasCallPhone" to caps["hasCallPhone"],
            "hasReadContacts" to caps["hasReadContacts"],
            "hasReadCallLog" to caps["hasReadCallLog"],
            "hasPostNotifications" to caps["hasPostNotifications"],
            "vaultAvailable" to caps["vaultAvailable"],
            "segmentationAvailable" to caps["segmentationAvailable"],
            "recordingState" to (caps["recording"] as? Map<*, *>)?.get("state"),
            "accountCount" to accounts.size,
            "accountLabels" to accounts.map { it.label },
            "dbVersion" to 1,
            "activeCallCount" to CallRepository.snapshot().size
        )
    }

    private fun handleSavePoster(context: Context, args: Any?, result: MethodChannel.Result) {
        val a = args as? Map<*, *> ?: return result.error(HaloError.SYSTEM_REJECTED, "Missing arguments", null)
        val projectJson = a["projectJson"]?.toString() ?: "{}"
        val contactRef = a["contactRef"]?.toString()
        @Suppress("UNCHECKED_CAST")
        val posterBytes = a["posterBytes"] as? ByteArray
        @Suppress("UNCHECKED_CAST")
        val thumbBytes = a["thumbBytes"] as? ByteArray
        @Suppress("UNCHECKED_CAST")
        val maskBytes = a["maskBytes"] as? ByteArray
        @Suppress("UNCHECKED_CAST")
        val sourceBytes = a["sourceBytes"] as? ByteArray
        bgCall(result) {
            val db = HaloDatabase.getInstance(context)
            val project = JSONObject(projectJson)
            val id = db.savePoster(project, contactRef?.ifBlank { null })
            if (posterBytes != null) PosterFiles.writeAtomic(PosterFiles.posterFile(context, id), posterBytes)
            if (thumbBytes != null) PosterFiles.writeAtomic(PosterFiles.thumbFile(context, id), thumbBytes)
            if (maskBytes != null) PosterFiles.writeAtomic(PosterFiles.maskFile(context, id), maskBytes)
            if (sourceBytes != null) {
                val src = File(PosterFiles.sourcesDir(context), "$id.src")
                PosterFiles.writeAtomic(src, sourceBytes)
            }
            mapOf("posterId" to id, "id" to id)
        }
    }

    private fun handleSegment(context: Context, args: Any?, result: MethodChannel.Result) {
        val a = args as? Map<*, *> ?: return result.error(HaloError.MODEL_UNAVAILABLE, "Missing arguments", null)
        val path = a["imagePath"]?.toString() ?: return result.error(HaloError.MODEL_UNAVAILABLE, "Missing image path", null)
        bg.execute {
            runCatching {
                val file = File(path)
                if (!file.exists()) throw HaloException(HaloError.MODEL_UNAVAILABLE, "Image file not found")
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, bounds)
                var sample = 1
                while (bounds.outWidth / (sample * 2) >= 1600 && bounds.outHeight / (sample * 2) >= 1600) sample *= 2
                val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                val bitmap = BitmapFactory.decodeFile(path, opts)
                    ?: throw HaloException(HaloError.MODEL_UNAVAILABLE, "Could not decode image")
                val digest = MessageDigest.getInstance("SHA-256")
                digest.update(file.readBytes().take(1024 * 1024).toByteArray())
                val cacheKey = digest.digest().joinToString("") { "%02x".format(it) }
                Segmentation.segment(bitmap) { mask, error ->
                    if (mask == null) {
                        replyError(result, HaloError.MODEL_UNAVAILABLE, error ?: "Segmentation failed")
                    } else {
                        bg.execute {
                            runCatching {
                                val maskFile = File(PosterFiles.masksDir(context), "seg_$cacheKey.png")
                                val stream = maskFile.outputStream()
                                mask.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, stream)
                                stream.close()
                                // Persist a private source copy so the mask stays paired with its image.
                                val srcCopy = File(PosterFiles.sourcesDir(context), "seg_$cacheKey.src")
                                if (!srcCopy.exists()) file.copyTo(srcCopy, overwrite = false)
                                reply(result) {
                                    result.success(mapOf("maskPath" to maskFile.absolutePath, "cacheKey" to cacheKey))
                                }
                            }.onFailure { e -> replyError(result, HaloError.UNKNOWN, e.message) }
                        }
                    }
                }
            }.onFailure { e ->
                if (e is HaloException) replyError(result, e.code, e.message)
                else replyError(result, HaloError.MODEL_UNAVAILABLE, e.message ?: "Segmentation unavailable")
            }
        }
    }

    /** JSONObject/JSONArray -> plain Map/List for MethodChannel (keeps numbers typed). */
    fun jsonToMap(value: Any?): Any? = when (value) {
        is JSONObject -> {
            val map = mutableMapOf<String, Any?>()
            val keys = value.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val v = value.get(k)
                map[k] = jsonToMap(if (v == JSONObject.NULL) null else v)
            }
            map
        }
        is org.json.JSONArray -> List(value.length()) { jsonToMap(value.get(it)) }
        else -> value
    }
}
