package com.halodialer.app.notifications

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.halodialer.app.telecom.CallRepository
import com.halodialer.app.telecom.HaloException

/**
 * Notification action handling (spec 5.3). Explicit-component broadcasts only,
 * session IDs validated against the live repository before any command runs.
 */
class CallActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_ANSWER = "com.halodialer.app.ANSWER"
        const val ACTION_REJECT = "com.halodialer.app.REJECT"
        const val ACTION_HANGUP = "com.halodialer.app.HANGUP"
        const val EXTRA_SESSION_ID = "sessionId"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val sessionId = intent?.getStringExtra(EXTRA_SESSION_ID) ?: return
        try {
            when (intent.action) {
                ACTION_ANSWER -> CallRepository.answer(sessionId)
                ACTION_REJECT -> CallRepository.reject(sessionId)
                ACTION_HANGUP -> CallRepository.disconnect(sessionId)
            }
        } catch (e: HaloException) {
            // Stale session or unsupported state: notification refresh will reconcile.
        }
    }
}
