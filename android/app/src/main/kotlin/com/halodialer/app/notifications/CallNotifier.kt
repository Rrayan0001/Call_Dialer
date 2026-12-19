package com.halodialer.app.notifications

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import androidx.core.app.NotificationCompat
import com.halodialer.app.callui.IncomingCallActivity
import com.halodialer.app.callui.OngoingCallActivity
import com.halodialer.app.storage.HaloDatabase
import com.halodialer.app.telecom.CallSnapshotDto
import com.halodialer.app.telecom.HaloCallState

/**
 * Call notifications (spec 5.3): Notification.CallStyle on API 31+, compatible
 * fallback below. Respects DND/keyguard privacy settings; never bypasses auth.
 */
object CallNotifier {
    private const val CHANNEL_INCOMING = "halo_incoming"
    private const val CHANNEL_ONGOING = "halo_ongoing"
    private const val NOTIF_INCOMING = 1001
    private const val NOTIF_ONGOING = 1002

    fun ensureChannels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(CHANNEL_INCOMING) == null) {
            nm.createNotificationChannel(NotificationChannel(
                CHANNEL_INCOMING, "Incoming calls", NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Incoming call alerts"
                setBypassDnd(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        }
        if (nm.getNotificationChannel(CHANNEL_ONGOING) == null) {
            nm.createNotificationChannel(NotificationChannel(
                CHANNEL_ONGOING, "Ongoing call", NotificationManager.IMPORTANCE_LOW
            ).apply { description = "Shows while a call is active" })
        }
    }

    private fun displayTitle(context: Context, snap: CallSnapshotDto): String {
        val privacy = runCatching { HaloDatabase.getInstance(context).getSetting("lockPrivacy") }.getOrNull()
        val name = snap.callerLabel ?: snap.number ?: "Unknown caller"
        return when (privacy) {
            "nameOnly" -> name
            "generic" -> "Phone call"
            else -> name
        }
    }

    private fun actionIntent(context: Context, action: String, sessionId: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, CallActionReceiver::class.java).apply {
            this.action = action
            putExtra(CallActionReceiver.EXTRA_SESSION_ID, sessionId)
        }
        return PendingIntent.getBroadcast(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun activityIntent(context: Context, cls: Class<*>, sessionId: String, requestCode: Int, extraKey: String): PendingIntent {
        val intent = Intent(context, cls).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(extraKey, sessionId)
        }
        return PendingIntent.getActivity(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun showIncoming(context: Context, snap: CallSnapshotDto) {
        ensureChannels(context)
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val title = displayTitle(context, snap)
        val subtitle = when {
            snap.isEmergency -> "Emergency call"
            snap.accountLabel != null -> "via ${snap.accountLabel}"
            snap.direction == "incoming" -> "Incoming call"
            else -> snap.state
        }
        val answerPI = actionIntent(context, CallActionReceiver.ACTION_ANSWER, snap.sessionId, 11)
        val rejectPI = actionIntent(context, CallActionReceiver.ACTION_REJECT, snap.sessionId, 12)
        val fsiPI = activityIntent(context, IncomingCallActivity::class.java, snap.sessionId, 13, com.halodialer.app.callui.CallActivityBase.EXTRA_SESSION_ID)

        val builder = NotificationCompat.Builder(context, CHANNEL_INCOMING)
            .setSmallIcon(android.R.drawable.sym_call_incoming)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setOngoing(true)
            .setAutoCancel(false)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setFullScreenIntent(fsiPI, true)
            .setContentIntent(fsiPI)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // AndroidX compat CallStyle (NotificationCompat.Builder only accepts compat styles).
            val person = androidx.core.app.Person.Builder()
                .setName(title)
                .setImportant(true)
                .build()
            builder.setStyle(NotificationCompat.CallStyle.forIncomingCall(person, answerPI, rejectPI))
            builder.setContentTitle(title)
            builder.setContentText(subtitle)
        } else {
            builder.setContentTitle(title)
            builder.setContentText(subtitle)
            builder.addAction(android.R.drawable.ic_menu_call, "Answer", answerPI)
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Decline", rejectPI)
        }
        runCatching { nm.notify(NOTIF_INCOMING, builder.build()) }
    }

    fun showOngoing(context: Context, snapshots: List<CallSnapshotDto>) {
        ensureChannels(context)
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val live = snapshots.firstOrNull { it.state == HaloCallState.ACTIVE }
            ?: snapshots.firstOrNull { HaloCallState.isLive(it.state) }
        nm.cancel(NOTIF_INCOMING)
        if (live == null) { nm.cancel(NOTIF_ONGOING); return }
        val title = displayTitle(context, live)
        val stateText = when (live.state) {
            HaloCallState.ACTIVE -> "Ongoing call"
            HaloCallState.DIALING -> "Dialing…"
            HaloCallState.RINGING -> "Ringing…"
            HaloCallState.HOLDING -> "On hold"
            else -> "Call in progress"
        }
        val returnPI = activityIntent(context, OngoingCallActivity::class.java, live.sessionId, 21, com.halodialer.app.callui.CallActivityBase.EXTRA_SESSION_ID)
        val hangupPI = actionIntent(context, CallActionReceiver.ACTION_HANGUP, live.sessionId, 22)
        val builder = NotificationCompat.Builder(context, CHANNEL_ONGOING)
            .setSmallIcon(android.R.drawable.sym_call_outgoing)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setContentTitle(title)
            .setContentText(if (live.accountLabel != null) "$stateText · ${live.accountLabel}" else stateText)
            .setOngoing(true)
            .setContentIntent(returnPI)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "End call", hangupPI)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Compat ongoing style: primary action returns to the call UI,
            // secondary action ends the call.
            val person = androidx.core.app.Person.Builder().setName(title).setImportant(true).build()
            runCatching {
                builder.setStyle(NotificationCompat.CallStyle.forOngoingCall(person, returnPI))
            }
        }
        runCatching { nm.notify(NOTIF_ONGOING, builder.build()) }
    }

    fun cancelAll(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        nm.cancel(NOTIF_INCOMING); nm.cancel(NOTIF_ONGOING)
    }
}
