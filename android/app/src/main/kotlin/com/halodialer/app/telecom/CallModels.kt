package com.halodialer.app.telecom

import android.telecom.Call
import org.json.JSONArray
import org.json.JSONObject

/** Canonical string states shared with Flutter (spec 5.2). Unknown states stay safe. */
object HaloCallState {
    const val IDLE = "idle"
    const val NEW = "new"
    const val CONNECTING = "connecting"
    const val SELECT_PHONE_ACCOUNT = "selectingPhoneAccount"
    const val DIALING = "dialing"
    const val RINGING = "ringing"
    const val ACTIVE = "active"
    const val HOLDING = "holding"
    const val DISCONNECTING = "disconnecting"
    const val DISCONNECTED = "disconnected"
    const val PULLING = "pulling"
    const val UNKNOWN = "unknown"

    fun fromTelecom(state: Int): String = when (state) {
        Call.STATE_NEW -> NEW
        Call.STATE_CONNECTING -> CONNECTING
        Call.STATE_SELECT_PHONE_ACCOUNT -> SELECT_PHONE_ACCOUNT
        Call.STATE_DIALING -> DIALING
        Call.STATE_RINGING -> RINGING
        Call.STATE_ACTIVE -> ACTIVE
        Call.STATE_HOLDING -> HOLDING
        Call.STATE_DISCONNECTING -> DISCONNECTING
        Call.STATE_DISCONNECTED -> DISCONNECTED
        else -> UNKNOWN
    }

    fun isRinging(s: String) = s == RINGING || s == NEW
    fun isTerminal(s: String) = s == DISCONNECTED || s == IDLE
    fun isLive(s: String) = !isTerminal(s)
}

/** Typed command errors (spec 8). Never fabricate success. */
object HaloError {
    const val ROLE_MISSING = "roleMissing"
    const val PERMISSION_DENIED = "permissionDenied"
    const val UNSUPPORTED = "unsupported"
    const val STALE_CALL = "staleCall"
    const val NO_ACCOUNT = "noAccount"
    const val STORAGE_FULL = "storageFull"
    const val MODEL_UNAVAILABLE = "modelUnavailable"
    const val SYSTEM_REJECTED = "systemRejected"
    const val UNKNOWN = "unknown"
}

class HaloException(val code: String, message: String?) : Exception(message)

data class EndpointDto(
    val id: String,
    val name: String,
    val type: String, // earpiece|speaker|wired|bluetooth|streaming|unknown
    val isCurrent: Boolean
)

data class CallSnapshotDto(
    val sessionId: String,
    val state: String,
    val number: String?,
    val callerLabel: String?,
    val direction: String, // incoming|outgoing|unknown
    val isEmergency: Boolean,
    val connectTimeMillis: Long,
    val capabilities: List<String>,
    val canHold: Boolean,
    val canMerge: Boolean,
    val canSwap: Boolean,
    val canConference: Boolean,
    val isConferenceParent: Boolean,
    val parentSessionId: String?,
    val accountId: String?,
    val accountLabel: String?,
    val isMuted: Boolean,
    val audioRoute: String,
    val revision: Long
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("sessionId", sessionId); put("state", state)
        put("number", number ?: JSONObject.NULL)
        put("callerLabel", callerLabel ?: JSONObject.NULL)
        put("direction", direction); put("isEmergency", isEmergency)
        put("connectTimeMillis", connectTimeMillis)
        put("capabilities", JSONArray(capabilities))
        put("canHold", canHold); put("canMerge", canMerge); put("canSwap", canSwap)
        put("canConference", canConference); put("isConferenceParent", isConferenceParent)
        put("parentSessionId", parentSessionId ?: JSONObject.NULL)
        put("accountId", accountId ?: JSONObject.NULL)
        put("accountLabel", accountLabel ?: JSONObject.NULL)
        put("isMuted", isMuted); put("audioRoute", audioRoute); put("revision", revision)
    }
}

data class PhoneAccountDto(val id: String, val label: String, val isEnabled: Boolean, val isVideoCapable: Boolean)

fun capabilityNames(details: android.telecom.Call.Details?): List<String> {
    if (details == null) return emptyList()
    val caps = details.callCapabilities
    val result = mutableListOf<String>()
    fun has(bit: Int, name: String) { if (caps and bit != 0) result.add(name) }
    has(Call.Details.CAPABILITY_SUPPORT_HOLD, "hold")
    has(Call.Details.CAPABILITY_MERGE_CONFERENCE, "mergeConference")
    has(Call.Details.CAPABILITY_SWAP_CONFERENCE, "swapConference")
    has(Call.Details.CAPABILITY_SUPPORTS_VT_LOCAL_BIDIRECTIONAL, "videoCalling")
    has(Call.Details.CAPABILITY_MUTE, "mute")
    has(Call.Details.CAPABILITY_MANAGE_CONFERENCE, "manageConference")
    has(Call.Details.CAPABILITY_CAN_PULL_CALL, "canPullCall")
    return result
}

fun endpointTypeName(type: Int): String = when (type) {
    android.telecom.CallEndpoint.TYPE_EARPIECE -> "earpiece"
    android.telecom.CallEndpoint.TYPE_SPEAKER -> "speaker"
    android.telecom.CallEndpoint.TYPE_WIRED_HEADSET -> "wiredHeadset"
    android.telecom.CallEndpoint.TYPE_BLUETOOTH -> "bluetooth"
    android.telecom.CallEndpoint.TYPE_STREAMING -> "streaming"
    else -> "unknown"
}

fun legacyRouteName(route: Int): String = when (route) {
    android.telecom.CallAudioState.ROUTE_EARPIECE -> "earpiece"
    android.telecom.CallAudioState.ROUTE_SPEAKER -> "speaker"
    android.telecom.CallAudioState.ROUTE_WIRED_HEADSET -> "wiredHeadset"
    android.telecom.CallAudioState.ROUTE_BLUETOOTH -> "bluetooth"
    else -> "unknown"
}
