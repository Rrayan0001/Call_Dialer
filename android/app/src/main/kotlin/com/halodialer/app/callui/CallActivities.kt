package com.halodialer.app.callui

import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.halodialer.app.R
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.halodialer.app.contacts.ContactsRepository
import com.halodialer.app.notifications.CallNotifier
import com.halodialer.app.storage.HaloDatabase
import com.halodialer.app.storage.PosterFiles
import com.halodialer.app.telecom.CallRepository
import com.halodialer.app.telecom.CallSnapshotDto
import com.halodialer.app.telecom.HaloCallState
import com.halodialer.app.telecom.HaloException
import java.util.Locale
import java.util.concurrent.Executors

/**
 * Native call screens (spec 3.3 / 5.3). Independent of Flutter startup:
 * poster is a pre-rendered cached file loaded here with an instant placeholder.
 * Controls dispatch to CallRepository only — no optimistic fake toggles.
 */
abstract class CallActivityBase : android.app.Activity() {

    companion object {
        const val EXTRA_SESSION_ID = "sessionId"
        private val bg = Executors.newFixedThreadPool(2)
        private val main = Handler(Looper.getMainLooper())
    }

    protected lateinit var posterView: ImageView
    protected lateinit var initialsView: TextView
    protected lateinit var nameView: TextView
    protected lateinit var subView: TextView
    protected lateinit var stateView: TextView
    protected lateinit var simBadge: TextView
    protected lateinit var controlsHost: LinearLayout
    protected var sessionId: String? = null
    protected var firstActiveUptime: Long = 0L
    private val elapsedTicker = object : Runnable {
        override fun run() {
            updateElapsed()
            main.postDelayed(this, 500)
        }
    }

    protected abstract fun buildControls(host: LinearLayout, snap: CallSnapshotDto?)
    protected abstract fun isIncomingMode(): Boolean

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        sessionId = intent?.getStringExtra(EXTRA_SESSION_ID)
        buildLayout()
        CallRepository.listeners.add(snapshotListener)
        refreshFromRepository()
        main.post(elapsedTicker)
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra(EXTRA_SESSION_ID)?.let { sessionId = it }
        refreshFromRepository()
    }

    override fun onDestroy() {
        CallRepository.listeners.remove(snapshotListener)
        main.removeCallbacks(elapsedTicker)
        super.onDestroy()
    }

    private val snapshotListener: (List<CallSnapshotDto>) -> Unit = { snaps ->
        render(snaps)
    }

    private fun buildLayout() {
        val root = android.widget.FrameLayout(this).apply {
            layoutParams = ViewGroup.LayoutParams(matchParent(), matchParent())
            background = GradientDrawable(GradientDrawable.Orientation.TR_BL,
                intArrayOf(Color.parseColor("#050505"), Color.parseColor("#171716"), Color.parseColor("#242423")))
        }
        posterView = ImageView(this).apply {
            layoutParams = android.widget.FrameLayout.LayoutParams(matchParent(), matchParent())
            scaleType = ImageView.ScaleType.CENTER_CROP
        }
        root.addView(posterView)

        // Readability scrim (local contrast gradient, spec 4.2 layer stack).
        val scrim = View(this).apply {
            layoutParams = android.widget.FrameLayout.LayoutParams(matchParent(), matchParent())
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(
                    Color.argb(70, 0, 0, 0), Color.TRANSPARENT,
                    Color.TRANSPARENT, Color.argb(170, 0, 0, 0)
                )
            )
        }
        root.addView(scrim)

        initialsView = TextView(this).apply {
            textSize = 64f; setTextColor(Color.WHITE); gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(matchParent(), 0, 1f)
        }

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutParams = android.widget.FrameLayout.LayoutParams(matchParent(), matchParent())
            setPadding(dp(24), dp(48), dp(24), dp(24))
        }
        simBadge = TextView(this).apply {
            textSize = 13f; setTextColor(Color.WHITE); gravity = Gravity.CENTER
            background = pillBg(Color.argb(170, 20, 20, 19))
            setPadding(dp(12), dp(4), dp(12), dp(4))
            visibility = View.GONE
        }
        column.addView(simBadge)

        nameView = TextView(this).apply {
            textSize = 34f; setTextColor(Color.WHITE); gravity = Gravity.CENTER
            typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
            maxLines = 2; ellipsize = android.text.TextUtils.TruncateAt.END
            setShadowLayer(12f, 0f, 2f, Color.argb(160, 0, 0, 0))
            layoutParams = LinearLayout.LayoutParams(matchParent(), ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(10) }
        }
        column.addView(nameView)

        subView = TextView(this).apply {
            textSize = 17f; setTextColor(Color.argb(220, 255, 255, 255)); gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(matchParent(), ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4) }
        }
        column.addView(subView)

        stateView = TextView(this).apply {
            textSize = 16f; setTextColor(Color.argb(200, 255, 255, 255)); gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(matchParent(), ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(6) }
        }
        column.addView(stateView, 1)

        column.addView(android.widget.FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(matchParent(), 0, 1f)
            initialsView.layoutParams = android.widget.FrameLayout.LayoutParams(dp(120), dp(120), Gravity.CENTER)
            initialsView.textSize = 44f
            initialsView.background = GradientDrawable(GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.parseColor("#555551"), Color.parseColor("#242423"))).apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(1), Color.argb(42, 255, 255, 255))
            }
            addView(initialsView)
            addOnLayoutChangeListener { _, _, top, _, bottom, _, _, _, _ ->
                initialsView.alpha = if (bottom - top >= dp(124)) 1f else 0f
            }
        })

        controlsHost = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(matchParent(), ViewGroup.LayoutParams.WRAP_CONTENT)
        }
        column.addView(controlsHost)
        root.addView(column)
        setContentView(root)

        ViewCompat.setOnApplyWindowInsetsListener(root) { v, insets ->
            val sys = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            column.setPadding(sys.left + dp(16), sys.top + dp(12), sys.right + dp(16), sys.bottom + dp(16))
            insets
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        }
    }

    protected fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()
    protected fun matchParent() = ViewGroup.LayoutParams.MATCH_PARENT

    fun pillBg(color: Int): GradientDrawable = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(999).toFloat()
        setColor(color)
    }

    fun circleButton(label: String, color: Int, sizeDp: Int = 72, textSize: Float = 15f): Button =
        Button(this).apply {
            text = label; this.textSize = textSize; setTextColor(Color.WHITE)
            setPadding(0, 0, 0, 0)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL; setColor(color)
            }
            layoutParams = LinearLayout.LayoutParams(dp(sizeDp), dp(sizeDp)).apply {
                marginStart = dp(14); marginEnd = dp(14)
            }
            isAllCaps = false
            contentDescription = label
        }

    protected fun receiver(answer: Boolean, label: String) = android.widget.ImageButton(this).apply {
        contentDescription = label
        layoutParams = LinearLayout.LayoutParams(dp(76), dp(76)).apply {
            marginStart = dp(20); marginEnd = dp(20)
        }
        setImageResource(com.halodialer.app.R.drawable.halo_receiver)
        setColorFilter(if (answer) Color.BLACK else Color.WHITE)
        if (!answer) rotation = 135f
        background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor(if (answer) "#FFFFFF" else "#111110"))
            setStroke(dp(1), Color.argb(54, 255, 255, 255))
        }
    }

    fun smallAction(label: String): Button = Button(this).apply {
        text = label; textSize = 14f; setTextColor(Color.WHITE); isAllCaps = false
        background = pillBg(Color.argb(190, 28, 28, 27)).apply {
            setStroke(dp(1), Color.argb(60, 255, 255, 255))
        }
        minHeight = dp(56); setPadding(dp(6), dp(8), dp(6), dp(8))
        contentDescription = label
    }

    protected fun refreshFromRepository() = render(CallRepository.snapshot())

    protected fun currentSnap(snaps: List<CallSnapshotDto>): CallSnapshotDto? {
        val sid = sessionId
        return snaps.firstOrNull { it.sessionId == sid }
            ?: snaps.firstOrNull { it.state == HaloCallState.ACTIVE }
            ?: snaps.firstOrNull { HaloCallState.isRinging(it.state) }
            ?: snaps.firstOrNull { HaloCallState.isLive(it.state) }
    }

    private var posterLoadedFor: String? = null

    protected fun render(snaps: List<CallSnapshotDto>) {
        val snap = currentSnap(snaps)
        if (snap == null) {
            finish()
            return
        }
        if (isIncomingMode() && !HaloCallState.isRinging(snap.state)) {
            if (!isFinishing && snap.sessionId == sessionId && HaloCallState.isLive(snap.state)) {
                startActivity(android.content.Intent(this, OngoingCallActivity::class.java).apply {
                    putExtra(EXTRA_SESSION_ID, snap.sessionId)
                    addFlags(android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP or android.content.Intent.FLAG_ACTIVITY_CLEAR_TOP)
                })
            }
            finish()
            return
        }
        sessionId = snap.sessionId
        if (HaloCallState.isTerminal(snap.state)) {
            CallNotifier.showOngoing(this, snaps.filter { HaloCallState.isLive(it.state) })
            if (snaps.none { HaloCallState.isLive(it.state) }) finish()
            return
        }
        if (snap.state == HaloCallState.ACTIVE && firstActiveUptime == 0L) {
            firstActiveUptime = SystemClock.elapsedRealtime()
        }
        if (snap.state != HaloCallState.ACTIVE && firstActiveUptime != 0L) {
            firstActiveUptime = 0L
        }
        val displayName = snap.callerLabel ?: snap.number ?: "Unknown caller"
        nameView.text = displayName
        subView.text = if (snap.callerLabel != null && snap.number != null) snap.number else ""
        initialsView.text = if (isIncomingMode() && snap.callerLabel != null) initialsOf(displayName) else ""
        subView.visibility = if (subView.text.isEmpty()) View.GONE else View.VISIBLE
        if (snap.accountLabel != null) {
            simBadge.visibility = View.VISIBLE
            simBadge.text = snap.accountLabel
        } else simBadge.visibility = View.GONE
        stateView.text = stateLabel(snap)
        updateElapsed(snap)
        controlsHost.removeAllViews()
        buildControls(controlsHost, snap)
        loadPosterFor(snap)
        // Keep the ongoing notification reconciled with real state.
        if (HaloCallState.isLive(snap.state) && !HaloCallState.isRinging(snap.state)) {
            CallNotifier.showOngoing(this, snaps)
        }
    }

    private fun stateLabel(snap: CallSnapshotDto): String = when (snap.state) {
        HaloCallState.RINGING, HaloCallState.NEW -> "Incoming call"
        HaloCallState.DIALING -> "Dialing…"
        HaloCallState.CONNECTING -> "Connecting…"
        HaloCallState.SELECT_PHONE_ACCOUNT -> "Selecting SIM…"
        HaloCallState.ACTIVE -> "Active"
        HaloCallState.HOLDING -> "On hold"
        HaloCallState.DISCONNECTING -> "Ending…"
        else -> snap.state.replaceFirstChar { it.uppercase() }
    }

    private fun updateElapsed() {
        val snap = currentSnap(CallRepository.snapshot()) ?: return
        updateElapsed(snap)
    }

    private fun updateElapsed(snap: CallSnapshotDto) {
        if (snap.state != HaloCallState.ACTIVE) return
        // Telecom connectTimeMillis is epoch wall-clock. Prefer it when sane,
        // otherwise fall back to a monotonic clock from first ACTIVE sighting (spec 5.2).
        val nowWall = System.currentTimeMillis()
        val shown = when {
            snap.connectTimeMillis > 0L && snap.connectTimeMillis <= nowWall -> nowWall - snap.connectTimeMillis
            firstActiveUptime > 0L -> SystemClock.elapsedRealtime() - firstActiveUptime
            else -> 0L
        }.coerceAtLeast(0)
        stateView.text = formatElapsed(shown)
    }

    private fun formatElapsed(ms: Long): String {
        val totalSec = (ms / 1000).coerceAtLeast(0)
        val h = totalSec / 3600; val m = (totalSec % 3600) / 60; val s = totalSec % 60
        return if (h > 0) String.format(Locale.US, "%d:%02d:%02d", h, m, s)
        else String.format(Locale.US, "%02d:%02d", m, s)
    }

    private fun initialsOf(name: String): String =
        name.split("\\s+".toRegex()).filter { it.isNotEmpty() }.take(2)
            .joinToString("") { it.first().uppercaseChar().toString() }
            .ifBlank { "?" }

    private fun loadPosterFor(snap: CallSnapshotDto) {
        val number = snap.number
        val key = snap.sessionId + number
        if (posterLoadedFor == key) return
        posterLoadedFor = key
        posterView.setImageDrawable(null)
        nameView.visibility = View.VISIBLE
        initialsView.visibility = if (isIncomingMode() && snap.callerLabel != null) View.VISIBLE else View.INVISIBLE
        if (number == null) return
        val context = applicationContext
        bg.execute {
            var renderedPoster = false
            val bitmap = runCatching {
                val contact = ContactsRepository.lookupByNumber(context, number)
                val lookupKey = contact?.lookupKey
                val db = HaloDatabase.getInstance(context)
                val posterId = db.activePosterForLookup(lookupKey)
                    ?: db.contactPref(null, number)?.optString("activePosterId")?.ifBlank { null }
                val file = posterId?.let { PosterFiles.posterFile(context, it) }
                decodeSampled(file?.takeIf { it.exists() }?.absolutePath)?.also { renderedPoster = true }
                    ?: contact?.photoUri?.let { uri ->
                        runCatching {
                            context.contentResolver.openInputStream(android.net.Uri.parse(uri))?.use { input ->
                                val bytes = input.readBytes()
                                BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                            }
                        }.getOrNull()
                    }
            }.getOrNull()
            main.post {
                if (bitmap != null && !isDestroyed && posterLoadedFor == key) {
                    posterView.setImageBitmap(bitmap)
                    if (renderedPoster) {
                        nameView.visibility = View.GONE
                        posterView.contentDescription = nameView.text
                    }
                    initialsView.visibility = View.INVISIBLE
                }
            }
        }
    }

    private fun decodeSampled(path: String?): android.graphics.Bitmap? {
        if (path == null) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val targetW = resources.displayMetrics.widthPixels.coerceAtLeast(720)
        val targetH = resources.displayMetrics.heightPixels.coerceAtLeast(1280)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= targetW && bounds.outHeight / (sample * 2) >= targetH) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample; inPreferredConfig = android.graphics.Bitmap.Config.ARGB_8888 }
        return runCatching { BitmapFactory.decodeFile(path, opts) }.getOrNull()
    }

    protected fun runCommand(refresh: Boolean = true, block: () -> Unit) {
        try { block() } catch (e: HaloException) {
            android.widget.Toast.makeText(this, e.message ?: "Action unavailable", android.widget.Toast.LENGTH_SHORT).show()
        } catch (e: Exception) {
            android.widget.Toast.makeText(this, "Action failed", android.widget.Toast.LENGTH_SHORT).show()
        }
        if (refresh) refreshFromRepository()
    }
}

class IncomingCallActivity : CallActivityBase() {
    override fun isIncomingMode() = true

    override fun buildControls(host: LinearLayout, snap: CallSnapshotDto?) {
        if (snap == null) return
        val sid = snap.sessionId
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT)
        }
        val decline = receiver(false, "Decline").apply {
            layoutParams = LinearLayout.LayoutParams(dp(68),dp(68)).apply { marginEnd = dp(14) }
            setOnClickListener { runCommand { CallRepository.reject(sid) } }
        }
        val accept = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, dp(72), 1f)
            setPadding(dp(5), 0, dp(25), 0)
            background = pillBg(Color.argb(175, 22, 22, 21)).apply { setStroke(dp(1), Color.argb(78,255,255,255)) }
            addView(ImageView(context).apply {
                setImageResource(R.drawable.halo_receiver)
                setColorFilter(Color.BLACK)
                background = pillBg(Color.WHITE)
                scaleType = ImageView.ScaleType.CENTER
            }, dp(62), dp(62))
            addView(TextView(context).apply {
                text = "Answer"; gravity = Gravity.CENTER; textSize = 18f; setTextColor(Color.WHITE)
            }, LinearLayout.LayoutParams(0, matchParent(), 1f))
            contentDescription = "Answer"
        }
        accept.setOnClickListener { runCommand { CallRepository.answer(sid) } }
        row.addView(decline); row.addView(accept)

        val msgRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(16) }
        }
        val replies = runCatching { CallRepository.findBySession(sid)?.cannedTextResponses }.getOrNull().orEmpty()
        val messageBtn = smallAction("Message")
        messageBtn.setOnClickListener {
            android.app.AlertDialog.Builder(this).setTitle("Decline with a message")
                .setItems(replies.toTypedArray()) { _, index ->
                    runCommand { CallRepository.reject(sid, replies[index], respondViaText = true) }
                }.setNegativeButton("Cancel",null).show()
        }
        msgRow.addView(messageBtn)
        if (replies.isNotEmpty() && resources.configuration.screenHeightDp > 430) host.addView(msgRow)
        row.setPadding(0, dp(16), 0, 0)
        host.addView(row)
        // Accessible button equivalents are the primary controls above (spec 9:
        // swipe-to-answer is never the only path; TalkBack labels come from contentDescription).
    }
}

class OngoingCallActivity : CallActivityBase() {
    override fun isIncomingMode() = false
    private var padFor: String? = null

    override fun buildControls(host: LinearLayout, snap: CallSnapshotDto?) {
        if (snap == null) return
        val sid = snap.sessionId
        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL
        }
        scroll.addView(panel)
        host.addView(scroll)

        // Keypad (DTMF) panel — hidden until toggled, real play/stop tones only.
        val keypadPanel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
            visibility = if (padFor == sid) View.VISIBLE else View.GONE
            layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT)
        }
        val digits = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#")
        for (r in 0 until 4) {
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
            for (c in 0 until 3) {
                val d = digits[r * 3 + c]
                val btn = circleButton(d, Color.argb(140, 56, 56, 54), sizeDp = 58, textSize = 20f)
                btn.layoutParams = (btn.layoutParams as LinearLayout.LayoutParams).apply {
                    width = dp(62); height = dp(62); topMargin = dp(6); bottomMargin = dp(6)
                }
                btn.setOnTouchListener { _, ev ->
                    when (ev.action) {
                        android.view.MotionEvent.ACTION_DOWN -> runCommand(false) { CallRepository.startDtmf(sid, d[0]) }
                        android.view.MotionEvent.ACTION_UP, android.view.MotionEvent.ACTION_CANCEL ->
                            runCommand(false) { CallRepository.stopDtmf(sid) }
                    }
                    true
                }
                row.addView(btn)
            }
            keypadPanel.addView(row)
        }
        panel.addView(keypadPanel)

        // Endpoint (audio route) panel: confirmed routes only, from Telecom.
        val endpointPanel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT)
        }
        val endpoints = CallRepository.endpoints()
        if (endpoints.isEmpty()) {
            endpointPanel.addView(TextView(this).apply {
                text = "Audio route: ${snap.audioRoute} (endpoint list unavailable on this Android version)"
                setTextColor(Color.WHITE); textSize = 14f
            })
        } else {
            endpoints.forEach { ep ->
                val b = smallAction(if (ep.isCurrent) "● ${ep.name}" else ep.name)
                b.layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                    topMargin = dp(6); bottomMargin = dp(6)
                }
                b.setOnClickListener { runCommand { CallRepository.requestEndpoint(ep.id) } }
                endpointPanel.addView(b)
            }
        }
        panel.addView(endpointPanel)

        val compact = resources.configuration.screenHeightDp < 480
        val diameter = dp(if (compact) 50 else 68)
        fun control(row: LinearLayout, label: String, icon: Int, selected: Boolean = false,
                    enabled: Boolean = true, action: () -> Unit) {
            val cell = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                contentDescription = label
                isEnabled = enabled
                alpha = if (enabled) 1f else .45f
                if (enabled) setOnClickListener { action() }
            }
            cell.addView(ImageView(this).apply {
                setImageResource(icon)
                setColorFilter(
                    if (selected || icon == R.drawable.halo_receiver) Color.BLACK else Color.WHITE,
                )
                if (icon == R.drawable.halo_receiver) rotation = 135f
                scaleType = ImageView.ScaleType.CENTER
                background = pillBg(when {
                    icon == R.drawable.halo_receiver -> Color.WHITE
                    selected -> Color.WHITE
                    else -> Color.argb(42, 255, 255, 255)
                }).apply { setStroke(dp(1), Color.argb(54,255,255,255)) }
            }, diameter, diameter)
            cell.addView(TextView(this).apply {
                text = label; gravity = Gravity.CENTER; textSize = 14f; setTextColor(Color.WHITE)
                setPadding(0,dp(5),0,0); setShadowLayer(5f,0f,1f,Color.BLACK)
            })
            row.addView(cell)
        }
        val row1 = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER
            visibility = if (padFor == sid) View.GONE else View.VISIBLE
        }
        control(row1, "Audio", R.drawable.call_audio, snap.audioRoute.equals("speaker", true)) {
            endpointPanel.visibility = if (endpointPanel.visibility == View.GONE) View.VISIBLE else View.GONE
        }
        val held = snap.state == HaloCallState.HOLDING
        control(row1, if (held) "Resume" else "Hold", if (held) android.R.drawable.ic_media_play else android.R.drawable.ic_media_pause,
            held, held || (snap.canHold && snap.state == HaloCallState.ACTIVE)) {
            runCommand { if (held) CallRepository.unhold(sid) else CallRepository.hold(sid) }
        }
        control(row1, if (snap.isMuted) "Unmute" else "Mute", R.drawable.call_mute, snap.isMuted) {
            runCommand { CallRepository.setMuted(!snap.isMuted) }
        }
        panel.addView(row1)

        if (snap.isConferenceParent || snap.parentSessionId != null) {
            panel.addView(TextView(this).apply {
                text = "Conference call"; setTextColor(Color.WHITE); textSize = 14f
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(8) }
            })
        }

        val endRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(matchParent(), android.view.ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(18) }
        }
        control(endRow, "More", R.drawable.call_more) {
            val actions = mutableListOf<Pair<String, () -> Unit>>()
            if (snap.canMerge || snap.canConference) actions.add("Merge calls" to { runCommand { CallRepository.merge(sid) } })
            if (snap.canSwap) actions.add("Swap calls" to { runCommand { CallRepository.swap(sid) } })
            actions.add("Minimize call" to { finish() })
            android.app.AlertDialog.Builder(this).setItems(actions.map { it.first }.toTypedArray()) { _, i -> actions[i].second() }
                .setNegativeButton("Cancel",null).show()
        }
        control(endRow, "End", R.drawable.halo_receiver) { runCommand { CallRepository.disconnect(sid) } }
        control(endRow, if (padFor == sid) "Hide" else "Keypad", R.drawable.call_pad, padFor == sid) {
            padFor = if (padFor == sid) null else sid
            refreshFromRepository()
        }
        host.addView(endRow)
    }
}
