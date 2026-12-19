package com.halodialer.app.telecom

import android.content.Context
import android.content.Intent
import android.os.Build
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.CallEndpoint
import android.telecom.InCallService
import com.halodialer.app.callui.IncomingCallActivity
import com.halodialer.app.notifications.CallNotifier

/**
 * Halo InCallService (spec 5.2). Registers/unregisters Call.Callback for every call,
 * keeps [CallRepository] authoritative, posts notifications, and tries to present
 * the native incoming UI. The full-screen notification PendingIntent is the
 * documented fallback when a direct background launch is refused by the OEM.
 */
class HaloInCallService : InCallService() {

    companion object {
        @Volatile var appContext: Context? = null
    }

    override fun onCreate() {
        super.onCreate()
        appContext = applicationContext
        CallRepository.service = this
    }

    override fun onDestroy() {
        CallRepository.releaseProximity()
        if (CallRepository.service === this) CallRepository.service = null
        super.onDestroy()
    }

    override fun onCallAdded(call: Call) {
        super.onCallAdded(call)
        CallRepository.register(call)
        val snapshot = CallRepository.snapshot()
        val snap = snapshot.firstOrNull { it.sessionId == CallRepository.sessionIdFor(call) }
        if (snap != null && HaloCallState.isRinging(snap.state)) {
            CallNotifier.showIncoming(this, snap)
            tryPresentIncomingUi(snap.sessionId)
        } else {
            CallNotifier.showOngoing(this, snapshot)
            tryPresentOngoingUi(snap?.sessionId)
        }
    }

    override fun onCallRemoved(call: Call) {
        super.onCallRemoved(call)
        CallRepository.unregister(call)
        val snapshot = CallRepository.snapshot()
        if (snapshot.isEmpty()) {
            CallNotifier.cancelAll(this)
        } else {
            CallNotifier.showOngoing(this, snapshot)
        }
    }

    @Deprecated("Legacy audio state; kept for pre-API-34 routing (spec 5.2)")
    override fun onCallAudioStateChanged(audioState: CallAudioState) {
        super.onCallAudioStateChanged(audioState)
        CallRepository.audioMuted = audioState.isMuted
        CallRepository.legacyRoute = legacyRouteName(audioState.route)
        CallRepository.publish()
    }

    override fun onMuteStateChanged(muted: Boolean) {
        super.onMuteStateChanged(muted)
        CallRepository.audioMuted = muted
        CallRepository.publish()
    }

    override fun onCallEndpointChanged(callEndpoint: CallEndpoint) {
        super.onCallEndpointChanged(callEndpoint)
        CallRepository.currentEndpoint = callEndpoint
        CallRepository.publish()
    }

    override fun onAvailableCallEndpointsChanged(callEndpoints: MutableList<CallEndpoint>) {
        super.onAvailableCallEndpointsChanged(callEndpoints)
        CallRepository.availableEndpoints = callEndpoints.toList()
        CallRepository.publish()
    }

    override fun onBringToForeground(showDialpad: Boolean) {
        super.onBringToForeground(showDialpad)
        // Bring the relevant call activity forward; never auto-answer anything.
        val snap = CallRepository.foreground() ?: return
        if (HaloCallState.isRinging(snap.state)) {
            tryPresentIncomingUi(snap.sessionId)
        } else {
            tryPresentOngoingUi(snap.sessionId)
        }
    }

    override fun onSilenceRinger() {
        super.onSilenceRinger()
        // System/setAudioRoute handling owns ringing; silencing is a no-op here by design:
        // we do not own the ringtone (no IN_CALL_SERVICE_RINGING, spec 5.1).
    }

    private fun tryPresentOngoingUi(sessionId: String?) {
        val intent = Intent(this, com.halodialer.app.callui.OngoingCallActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP,
            )
            if (sessionId != null) {
                putExtra(com.halodialer.app.callui.CallActivityBase.EXTRA_SESSION_ID, sessionId)
            }
        }
        runCatching { startActivity(intent) }
    }

    private fun tryPresentIncomingUi(sessionId: String) {
        val intent = Intent(this, IncomingCallActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(com.halodialer.app.callui.CallActivityBase.EXTRA_SESSION_ID, sessionId)
        }
        runCatching { startActivity(intent) }
        // If the OEM refuses the background launch, the FSI notification remains the
        // working path (CallNotifier). Nothing else to do — never loop or spin.
    }
}
