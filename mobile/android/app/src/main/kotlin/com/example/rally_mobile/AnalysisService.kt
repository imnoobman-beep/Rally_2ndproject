package com.example.rally_mobile

import android.app.*
import android.content.Intent
import android.os.*
import androidx.core.app.NotificationCompat

class AnalysisService : Service() {
    private var lock: PowerManager.WakeLock? = null
    private val channel = "rally_analysis"
    private val manager get() = getSystemService(NotificationManager::class.java)

    override fun onBind(intent: Intent?) = null

    private fun notification(percent: Int, message: String? = null): Notification {
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        return NotificationCompat.Builder(this, channel)
            .setSmallIcon(android.R.drawable.stat_notify_sync)
            .setContentTitle("RALLY · 경기 분석")
            .setContentText(message ?: "기기에서 분석 중 $percent%")
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(message == null)
            .setAutoCancel(message != null)
            .apply { if (message == null) setProgress(100, percent, false) }
            .build()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, "경기 분석", NotificationManager.IMPORTANCE_LOW))
        }
        startForeground(71, notification(0))
        if (lock == null) {
            lock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Rally:analysis")
                .apply { acquire(6L * 60 * 60 * 1000) }
        }
        active = this
        return START_NOT_STICKY
    }

    fun update(percent: Int) {
        manager.notify(71, notification(percent.coerceIn(0,99)))
    }

    fun finish(message: String?) {
        if (message != null) manager.notify(72, notification(100, message))
        stopSelf()
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf()
    }

    override fun onDestroy() {
        if (active === this) active = null
        lock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }

    companion object {
        var active: AnalysisService? = null
            private set
    }
}
