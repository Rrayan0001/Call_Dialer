package com.halodialer.app.contacts

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CallLog
import android.provider.ContactsContract
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject

data class ContactDto(
    val id: String,
    val lookupKey: String,
    val displayName: String,
    val numbers: List<String>,
    val labels: List<String>,
    val photoUri: String?,
    val isFavorite: Boolean,
    val starred: Boolean
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("lookupKey", lookupKey); put("displayName", displayName)
        put("numbers", JSONArray(numbers)); put("labels", JSONArray(labels))
        put("photoUri", photoUri ?: JSONObject.NULL); put("isFavorite", isFavorite); put("starred", starred)
    }
}

data class CallLogDto(
    val id: String,
    val number: String,
    val cachedName: String?,
    val type: String, // incoming|outgoing|missed|rejected|blocked|voicemail|unknown
    val dateMillis: Long,
    val durationSeconds: Long,
    val phoneAccountId: String?
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("number", number)
        put("cachedName", cachedName ?: JSONObject.NULL); put("type", type)
        put("dateMillis", dateMillis); put("durationSeconds", durationSeconds)
        put("phoneAccountId", phoneAccountId ?: JSONObject.NULL)
    }
}

/** Contacts + call-log access via system providers (spec 5.4 / 8). Never duplicates OS history. */
object ContactsRepository {

    fun hasContactsPermission(context: Context) =
        ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED

    fun hasCallLogPermission(context: Context) =
        ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CALL_LOG) == PackageManager.PERMISSION_GRANTED

    /** Lookup display name/photo for a number; null when unknown (never guesses). */
    fun lookupByNumber(context: Context, number: String): ContactDto? {
        if (!hasContactsPermission(context)) return null
        val uri = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
        val projection = arrayOf(
            ContactsContract.PhoneLookup._ID,
            ContactsContract.PhoneLookup.LOOKUP_KEY,
            ContactsContract.PhoneLookup.DISPLAY_NAME,
            ContactsContract.PhoneLookup.PHOTO_URI,
            ContactsContract.PhoneLookup.STARRED
        )
        context.contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getString(0) ?: return null
                val numbers = numbersForContact(context, id)
                return ContactDto(
                    id = id,
                    lookupKey = cursor.getString(1) ?: "",
                    displayName = cursor.getString(2) ?: number,
                    numbers = numbers.map { it.first },
                    labels = numbers.map { it.second },
                    photoUri = cursor.getString(3),
                    isFavorite = cursor.getInt(4) != 0,
                    starred = cursor.getInt(4) != 0
                )
            }
        }
        return null
    }

    private fun numbersForContact(context: Context, contactId: String): List<Pair<String, String>> {
        val result = mutableListOf<Pair<String, String>>()
        val projection = arrayOf(ContactsContract.CommonDataKinds.Phone.NUMBER, ContactsContract.CommonDataKinds.Phone.TYPE)
        val selection = "${ContactsContract.CommonDataKinds.Phone.CONTACT_ID} = ?"
        context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI, projection, selection, arrayOf(contactId), null
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val num = cursor.getString(0) ?: continue
                val type = cursor.getInt(1)
                val label = when (type) {
                    ContactsContract.CommonDataKinds.Phone.TYPE_MOBILE -> "mobile"
                    ContactsContract.CommonDataKinds.Phone.TYPE_WORK -> "work"
                    ContactsContract.CommonDataKinds.Phone.TYPE_HOME -> "home"
                    else -> "other"
                }
                result.add(num to label)
            }
        }
        return result
    }

    /** Paginated contact list. [query] filters in SQL on display name. */
    fun queryContacts(context: Context, query: String?, limit: Int = 200, offset: Int = 0, starredOnly: Boolean = false): List<ContactDto> {
        if (!hasContactsPermission(context)) return emptyList()
        val projection = arrayOf(
            ContactsContract.Contacts._ID,
            ContactsContract.Contacts.LOOKUP_KEY,
            ContactsContract.Contacts.DISPLAY_NAME,
            ContactsContract.Contacts.PHOTO_URI,
            ContactsContract.Contacts.STARRED,
            ContactsContract.Contacts.HAS_PHONE_NUMBER
        )
        val selection = if (starredOnly) "${ContactsContract.Contacts.STARRED}=1" else if (query.isNullOrBlank()) null else "${ContactsContract.Contacts.DISPLAY_NAME} LIKE ?"
        val args = if (query.isNullOrBlank()) null else arrayOf("%$query%")
        val sort = "${ContactsContract.Contacts.DISPLAY_NAME} COLLATE NOCASE ASC"
        val result = mutableListOf<ContactDto>()
        context.contentResolver.query(
            ContactsContract.Contacts.CONTENT_URI, projection, selection, args, sort
        )?.use { cursor ->
            if (offset > 0) cursor.moveToPosition(offset - 1)
            while (result.size < limit && cursor.moveToNext()) {
                val id = cursor.getString(0) ?: continue
                if (cursor.getInt(5) == 0) continue
                val numbers = numbersForContact(context, id)
                if (numbers.isEmpty()) continue
                result.add(
                    ContactDto(
                        id = id,
                        lookupKey = cursor.getString(1) ?: "",
                        displayName = cursor.getString(2) ?: "",
                        numbers = numbers.map { it.first },
                        labels = numbers.map { it.second },
                        photoUri = cursor.getString(3),
                        isFavorite = cursor.getInt(4) != 0,
                        starred = cursor.getInt(4) != 0
                    )
                )
            }
        }
        return result
    }

    fun contactById(context: Context, contactId: String): ContactDto? =
        queryContacts(context, null, limit = 1000).firstOrNull { it.id == contactId }

    fun setFavorite(context: Context, contactId: String, favorite: Boolean): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_CONTACTS) != PackageManager.PERMISSION_GRANTED)
            return false
        val uri = ContentUris.withAppendedId(ContactsContract.Contacts.CONTENT_URI, contactId.toLongOrNull() ?: return false)
        val values = android.content.ContentValues().apply {
            put(ContactsContract.Contacts.STARRED, if (favorite) 1 else 0)
        }
        return runCatching { context.contentResolver.update(uri, values, null, null) > 0 }.getOrDefault(false)
    }

    /** Per-contact custom ringtone via the supported ContactsContract field (spec 7). */
    fun setRingtone(context: Context, contactId: String, ringtoneUri: String?): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_CONTACTS) != PackageManager.PERMISSION_GRANTED)
            return false
        val uri = ContentUris.withAppendedId(ContactsContract.Contacts.CONTENT_URI, contactId.toLongOrNull() ?: return false)
        val values = android.content.ContentValues().apply {
            put(ContactsContract.Contacts.CUSTOM_RINGTONE, ringtoneUri)
        }
        return runCatching { context.contentResolver.update(uri, values, null, null) > 0 }.getOrDefault(false)
    }

    fun queryCallLog(context: Context, filterType: String?, limit: Int = 200, offset: Int = 0): List<CallLogDto> {
        if (!hasCallLogPermission(context)) return emptyList()
        val projection = arrayOf(
            CallLog.Calls._ID, CallLog.Calls.NUMBER, CallLog.Calls.CACHED_NAME,
            CallLog.Calls.TYPE, CallLog.Calls.DATE, CallLog.Calls.DURATION,
            CallLog.Calls.PHONE_ACCOUNT_ID
        )
        val sort = "${CallLog.Calls.DATE} DESC"
        val result = mutableListOf<CallLogDto>()
        context.contentResolver.query(CallLog.Calls.CONTENT_URI, projection, null, null, sort)?.use { cursor ->
            if (offset > 0) cursor.moveToPosition(offset - 1)
            while (result.size < limit && cursor.moveToNext()) {
                val typeInt = cursor.getInt(3)
                val type = when (filterType) {
                    "missed" -> if (typeInt == CallLog.Calls.MISSED_TYPE) typeName(typeInt) else continue
                    "incoming" -> if (typeInt == CallLog.Calls.INCOMING_TYPE) typeName(typeInt) else continue
                    "outgoing" -> if (typeInt == CallLog.Calls.OUTGOING_TYPE) typeName(typeInt) else continue
                    else -> typeName(typeInt)
                }
                result.add(
                    CallLogDto(
                        id = cursor.getString(0) ?: continue,
                        number = cursor.getString(1) ?: "",
                        cachedName = cursor.getString(2),
                        type = type,
                        dateMillis = cursor.getLong(4),
                        durationSeconds = cursor.getLong(5),
                        phoneAccountId = cursor.getString(6)
                    )
                )
            }
        }
        return result
    }

    private fun typeName(typeInt: Int): String = when (typeInt) {
        CallLog.Calls.INCOMING_TYPE -> "incoming"
        CallLog.Calls.OUTGOING_TYPE -> "outgoing"
        CallLog.Calls.MISSED_TYPE -> "missed"
        CallLog.Calls.REJECTED_TYPE -> "rejected"
        CallLog.Calls.BLOCKED_TYPE -> "blocked"
        CallLog.Calls.VOICEMAIL_TYPE -> "voicemail"
        else -> "unknown"
    }

    fun deleteCallLogEntry(context: Context, id: String): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_CALL_LOG) != PackageManager.PERMISSION_GRANTED)
            return false
        val uri = ContentUris.withAppendedId(CallLog.Calls.CONTENT_URI, id.toLongOrNull() ?: return false)
        return runCatching { context.contentResolver.delete(uri, null, null) > 0 }.getOrDefault(false)
    }
}
