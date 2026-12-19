package com.halodialer.app.telecom

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.telecom.Call
import android.telecom.CallEndpoint
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import androidx.core.content.ContextCompat
import java.util.IdentityHashMap
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executor

/**
 * Authoritative owner of active call state (spec 2.1 / 5.2).
 * Kotlin owns call state; Flutter consumes immutable snapshots, never its own copy.
 * Session IDs are ephemeral UUIDs per Call object — never a phone number.
 */
object CallRepository {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val calls = IdentityHashMap<Call, String>()
    private val callbacks = IdentityHashMap<Call, Call.Callback>()
    @Volatile var revision: Long = 0
        private set
    @Volatile var service: HaloInCallService? = null
    @Volatile var currentEndpoint: CallEndpoint? = null
    @Volatile var availableEndpoints: List<CallEndpoint> = emptyList()
    @Volatile var audioMuted: Boolean = false
    @Volatile var legacyRoute: String = "unknown"

    private var proximityLock: PowerManager.WakeLock? = null

    val listeners = CopyOnWriteArrayList<(List<CallSnapshotDto>) -> Unit>()

    private val callCallback = object : Call.Callback() {
        override fun onStateChanged(call: Call, state: Int) = publish()
        override fun onDetailsChanged(call: Call, details: Call.Details) = publish()
        override fun onConferenceableCallsChanged(call: Call, conferenceableCalls: MutableList<Call>) = publish()
        override fun onParentChanged(call: Call, parent: Call?) = publish()
        override fun onChildrenChanged(call: Call, children: MutableList<Call>) = publish()
    }

    @Synchronized
    fun register(call: Call): String {
        val id = calls.getOrPut(call) { UUID.randomUUID().toString() }
        if (!callbacks.containsKey(call)) {
            callbacks[call] = callCallback
            call.registerCallback(callCallback)
        }
        publish()
        return id
    }

    @Synchronized
    fun unregister(call: Call) {
        callbacks[call]?.let { runCatching { call.unregisterCallback(it) } }
        callbacks.remove(call)
        calls.remove(call)
        publish()
    }

    fun sessionIdFor(call: Call): String? = synchronized(calls) { calls[call] }

    fun findBySession(sessionId: String): Call? = synchronized(calls) {
        calls.entries.firstOrNull { it.value == sessionId }?.key
    }

    fun allCalls(): List<Call> = synchronized(calls) { ArrayList(calls.keys) }

    fun snapshot(): List<CallSnapshotDto> {
        val context = HaloInCallService.appContext ?: return emptyList()
        val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        return allCalls().map { call -> toDto(call, telecom) }
    }

    fun foreground(): CallSnapshotDto? {
        val snaps = snapshot()
        return snaps.firstOrNull { it.state == HaloCallState.ACTIVE }
            ?: snaps.firstOrNull { HaloCallState.isRinging(it.state) }
            ?: snaps.firstOrNull { HaloCallState.isLive(it.state) }
    }

    fun ringing(): CallSnapshotDto? = snapshot().firstOrNull { HaloCallState.isRinging(it.state) }

    private fun toDto(call: Call, telecom: TelecomManager): CallSnapshotDto {
        val details = call.details
        val state = HaloCallState.fromTelecom(call.state)
        val caps = capabilityNames(details)
        val accountHandle = details?.accountHandle
        val accountLabel = accountLabel(telecom, accountHandle)
        val direction = directionOf(details)
        val number = details?.handle?.schemeSpecificPart
        val callerLabel = details?.contactDisplayName ?: details?.callerDisplayName
        val parentId = call.parent?.let { sessionIdFor(it) }
        val isConference = details?.hasProperty(Call.Details.PROPERTY_CONFERENCE) == true ||
            details?.hasProperty(Call.Details.PROPERTY_GENERIC_CONFERENCE) == true
        val isEmergency = details?.hasProperty(Call.Details.PROPERTY_NETWORK_IDENTIFIED_EMERGENCY_CALL) == true ||
            details?.hasProperty(Call.Details.PROPERTY_EMERGENCY_CALLBACK_MODE) == true ||
            number?.let { isLikelyEmergencyNumber(it) } == true
        return CallSnapshotDto(
            sessionId = sessionIdFor(call) ?: "unknown",
            state = state,
            number = number,
            callerLabel = callerLabel,
            direction = direction,
            isEmergency = isEmergency,
            connectTimeMillis = details?.connectTimeMillis ?: 0L,
            capabilities = caps,
            canHold = caps.contains("hold"),
            canMerge = caps.contains("mergeConference"),
            canSwap = caps.contains("swapConference"),
            canConference = call.conferenceableCalls.isNotEmpty() || caps.contains("mergeConference"),
            isConferenceParent = isConference,
            parentSessionId = parentId,
            accountId = accountHandle?.id,
            accountLabel = accountLabel,
            isMuted = audioMuted,
            audioRoute = currentEndpoint?.let { endpointTypeName(it.endpointType) } ?: legacyRoute,
            revision = revision
        )
    }

    private fun directionOf(details: Call.Details?): String {
        if (details == null) return "unknown"
        // getCallDirection() added in API 31; minSdk is 29 so gate at runtime.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return when (details.callDirection) {
                Call.Details.DIRECTION_INCOMING -> "incoming"
                Call.Details.DIRECTION_OUTGOING -> "outgoing"
                else -> "unknown"
            }
        }
        return "unknown"
    }

    private fun accountLabel(telecom: TelecomManager, handle: PhoneAccountHandle?): String? {
        if (handle == null) return null
        return runCatching {
            telecom.getPhoneAccount(handle)?.label?.toString()
        }.getOrNull()
    }

    /** Emergency short codes: never force a SIM for these; let the system route them. */
    fun isLikelyEmergencyNumber(raw: String): Boolean {
        val digits = raw.filter { it.isDigit() }
        return digits in setOf("911", "112", "999", "000", "08", "110", "118", "119", "120")
    }

    fun publish() {
        revision++
        val snap = snapshot()
        updateProximity(snap)
        val rev = revision
        mainHandler.post {
            listeners.forEach { runCatching { it(snap.map { s -> s.copy(revision = rev) }) } }
        }
    }

    /**
     * Owns ear-proximity screening for every live non-ringing call, independent of
     * whether Flutter, the native ongoing activity, or only the notification is
     * visible. Speaker and headset routes deliberately do not blank the screen.
     */
    @Suppress("DEPRECATION")
    private fun updateProximity(snaps: List<CallSnapshotDto>) {
        val wanted = snaps.any { snap ->
            snap.state in setOf(
                HaloCallState.DIALING,
                HaloCallState.CONNECTING,
                HaloCallState.SELECT_PHONE_ACCOUNT,
                HaloCallState.ACTIVE,
                HaloCallState.HOLDING,
            ) && snap.audioRoute !in setOf("speaker", "wiredHeadset", "bluetooth", "streaming")
        }
        if (!wanted) {
            releaseProximity()
            return
        }
        if (proximityLock?.isHeld == true) return
        val context = HaloInCallService.appContext ?: return
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        proximityLock = runCatching {
            powerManager.newWakeLock(
                PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK,
                "com.halodialer.app:call-proximity",
            ).apply {
                setReferenceCounted(false)
                acquire()
            }
        }.getOrNull()
    }

    fun releaseProximity() {
        runCatching { if (proximityLock?.isHeld == true) proximityLock?.release() }
        proximityLock = null
    }

    fun endpoints(): List<EndpointDto> {
        val current = currentEndpoint
        return availableEndpoints.map { ep ->
            EndpointDto(
                id = ep.identifier.toString(),
                name = ep.endpointName?.toString() ?: endpointTypeName(ep.endpointType),
                type = endpointTypeName(ep.endpointType),
                isCurrent = ep == current
            )
        }
    }

    // ---- Commands (spec 5.2). All validate current state and throw typed errors. ----

    fun requireCall(sessionId: String, vararg allowedStates: String): Call {
        val call = findBySession(sessionId)
            ?: throw HaloException(HaloError.STALE_CALL, "Call no longer exists (stale session)")
        val state = HaloCallState.fromTelecom(call.state)
        if (allowedStates.isNotEmpty() && state !in allowedStates)
            throw HaloException(HaloError.SYSTEM_REJECTED, "Command not valid in state $state")
        return call
    }

    fun answer(sessionId: String, videoState: Int = android.telecom.VideoProfile.STATE_AUDIO_ONLY) {
        val call = requireCall(sessionId, HaloCallState.RINGING, HaloCallState.NEW)
        runCatching { call.answer(videoState) }
            .getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message ?: "answer failed") }
        publish()
    }

    fun reject(sessionId: String, message: String? = null, respondViaText: Boolean = false) {
        val call = requireCall(sessionId, HaloCallState.RINGING, HaloCallState.NEW, HaloCallState.DIALING, HaloCallState.CONNECTING)
        runCatching {
            when {
                message != null && respondViaText -> call.reject(true, message)
                message != null -> call.reject(true, message)
                else -> call.reject(false, null as String?)
            }
        }.getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message ?: "reject failed") }
        publish()
    }

    fun disconnect(sessionId: String) {
        val call = findBySession(sessionId)
            ?: throw HaloException(HaloError.STALE_CALL, "Call no longer exists")
        runCatching { call.disconnect() }
            .getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message ?: "disconnect failed") }
        publish()
    }

    fun hold(sessionId: String) {
        val call = requireCall(sessionId, HaloCallState.ACTIVE)
        if (!capabilityNames(call.details).contains("hold"))
            throw HaloException(HaloError.UNSUPPORTED, "Hold is not supported for this call")
        runCatching { call.hold() }.getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
        publish()
    }

    fun unhold(sessionId: String) {
        val call = requireCall(sessionId, HaloCallState.HOLDING)
        runCatching { call.unhold() }.getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
        publish()
    }

    fun merge(sessionId: String) {
        val call = requireCall(sessionId, HaloCallState.ACTIVE, HaloCallState.HOLDING)
        runCatching {
            if (call.conferenceableCalls.isNotEmpty()) call.conference(call.conferenceableCalls.first())
            else call.mergeConference()
        }.getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
        publish()
    }

    fun swap(sessionId: String) {
        val call = requireCall(sessionId, HaloCallState.ACTIVE, HaloCallState.HOLDING)
        runCatching { call.swapConference() }
            .getOrElse { throw HaloException(HaloError.UNSUPPORTED, it.message ?: "Swap unavailable") }
        publish()
    }

    fun setMuted(muted: Boolean) {
        val svc = service ?: throw HaloException(HaloError.UNSUPPORTED, "InCallService not bound yet")
        runCatching { svc.setMuted(muted) }
            .getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
        audioMuted = muted
        publish()
    }

    /** Request an audio endpoint. API 34+ uses CallEndpoint; earlier falls back to legacy routes. */
    fun requestEndpoint(endpointId: String) {
        val svc = service ?: throw HaloException(HaloError.UNSUPPORTED, "InCallService not bound yet")
        if (Build.VERSION.SDK_INT >= 34) {
            val ep = availableEndpoints.firstOrNull { it.identifier.toString() == endpointId }
                ?: throw HaloException(HaloError.UNSUPPORTED, "Endpoint not currently available")
            requestEndpointModern(svc, ep)
        } else {
            requestEndpointLegacy(svc, endpointId)
        }
    }

    @SuppressLint("NewApi")
    private fun requestEndpointModern(svc: HaloInCallService, ep: CallEndpoint) {
        val executor = Executor { command -> mainHandler.post(command) }
        runCatching {
            svc.requestCallEndpointChange(ep, executor, object : android.os.OutcomeReceiver<Void, android.telecom.CallEndpointException> {
                override fun onResult(result: Void?) { publish() }
                override fun onError(error: android.telecom.CallEndpointException) { publish() }
            })
        }.getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
    }

    private fun requestEndpointLegacy(svc: HaloInCallService, typeName: String) {
        val route = when (typeName) {
            "speaker" -> android.telecom.CallAudioState.ROUTE_SPEAKER
            "wiredHeadset" -> android.telecom.CallAudioState.ROUTE_WIRED_HEADSET
            "bluetooth" -> android.telecom.CallAudioState.ROUTE_BLUETOOTH
            else -> android.telecom.CallAudioState.ROUTE_EARPIECE
        }
        @Suppress("DEPRECATION")
        runCatching { svc.setAudioRoute(route) }
            .getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
        legacyRoute = typeName
        publish()
    }

    fun startDtmf(sessionId: String, digit: Char) {
        val call = requireCall(sessionId)
        runCatching { call.playDtmfTone(digit) }
            .getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message) }
    }

    fun stopDtmf(sessionId: String) {
        val call = requireCall(sessionId)
        runCatching { call.stopDtmfTone() }
    }

    /**
     * Place a cellular call through TelecomManager (spec 5.2).
     * [accountId] is a preferred SIM handle id; validated here, system decides on refusal.
     * Emergency numbers never get a forced account handle.
     */
    fun placeCall(context: Context, number: String, accountId: String? = null) {
        if (!RoleHelper.isDialerRoleHeld(context))
            throw HaloException(HaloError.ROLE_MISSING, "Halo is not the default phone app")
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CALL_PHONE) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED)
            throw HaloException(HaloError.PERMISSION_DENIED, "CALL_PHONE permission not granted")
        val cleaned = number.trim()
        if (cleaned.isEmpty()) throw HaloException(HaloError.SYSTEM_REJECTED, "Empty number")
        val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val bundle = Bundle()
        val emergency = isLikelyEmergencyNumber(cleaned)
        if (!emergency && accountId != null) {
            val handle = findAccountHandle(telecom, accountId)
                ?: throw HaloException(HaloError.NO_ACCOUNT, "Preferred SIM account is unavailable")
            bundle.putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, handle)
        }
        bundle.putInt(TelecomManager.EXTRA_START_CALL_WITH_VIDEO_STATE, android.telecom.VideoProfile.STATE_AUDIO_ONLY)
        val uri = Uri.parse("tel:" + Uri.encode(cleaned))
        runCatching { telecom.placeCall(uri, bundle) }
            .getOrElse { throw HaloException(HaloError.SYSTEM_REJECTED, it.message ?: "placeCall failed") }
    }

    fun findAccountHandle(telecom: TelecomManager, accountId: String): PhoneAccountHandle? {
        return runCatching {
            telecom.callCapablePhoneAccounts.firstOrNull { it.id == accountId }
        }.getOrNull()
    }

    fun phoneAccounts(context: Context): List<PhoneAccountDto> {
        val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val handles = runCatching { telecom.callCapablePhoneAccounts }.getOrDefault(emptyList())
        return handles.map { handle ->
            val account = runCatching { telecom.getPhoneAccount(handle) }.getOrNull()
            PhoneAccountDto(
                id = handle.id,
                label = account?.label?.toString() ?: handle.id,
                isEnabled = account?.isEnabled ?: false,
                isVideoCapable = ((account?.capabilities ?: 0) and android.telecom.PhoneAccount.CAPABILITY_VIDEO_CALLING) != 0
            )
        }
    }
}
