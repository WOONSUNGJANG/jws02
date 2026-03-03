package com.example.jws_alarm.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.ActivityOptions
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.example.jws_alarm.MainActivity
import com.example.jws_alarm.R

class AlarmForegroundService : Service() {
  private var player: MediaPlayer? = null
  private var volumeLockHandler: Handler? = null
  private var volumeLockRunnable: Runnable? = null

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    when (intent?.action) {
      ACTION_STOP -> {
        setCurrentAlarmId(null)
        stopVolumeLock()
        stopPlayback()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        return START_NOT_STICKY
      }
      ACTION_START -> {
        val alarmId = intent.getStringExtra(EXTRA_ALARM_ID) ?: ""
        val soundType = intent.getStringExtra(EXTRA_SOUND_TYPE) ?: "alarm"
        val phrase = intent.getStringExtra(EXTRA_PHRASE) ?: ""
        val lockVolume = intent.getBooleanExtra(EXTRA_LOCK_VOLUME, true)
        val soundUriStr = intent.getStringExtra(EXTRA_SOUND_URI)
        setCurrentAlarmId(if (alarmId.isBlank()) null else alarmId)

        startForeground(NOTIF_ID, buildNotification(alarmId, phrase))
        startPlayback(soundType, soundUriStr)
        if (lockVolume) startVolumeLock()
        // Android 14+ 에서는 백그라운드에서 startActivity가 강하게 차단될 수 있어
        // 알림(전체화면 인텐트/탭) 경로로만 UI 진입을 유도한다.
        return START_STICKY
      }
      else -> return START_NOT_STICKY
    }
  }

  private fun startVolumeLock() {
    if (volumeLockHandler != null) return
    val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
    val max = try {
      audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)
    } catch (_: Throwable) {
      return
    }
    val handler = Handler(Looper.getMainLooper())
    volumeLockHandler = handler
    val r = object : Runnable {
      override fun run() {
        if (player == null) {
          stopVolumeLock()
          return
        }
        try {
          val cur = audio.getStreamVolume(AudioManager.STREAM_ALARM)
          if (cur < max) {
            audio.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
          }
        } catch (_: Throwable) {
          // ignore
        }
        handler.postDelayed(this, 250L)
      }
    }
    volumeLockRunnable = r
    handler.post(r)
  }

  private fun stopVolumeLock() {
    val h = volumeLockHandler ?: return
    val r = volumeLockRunnable
    volumeLockHandler = null
    volumeLockRunnable = null
    try {
      if (r != null) h.removeCallbacks(r) else h.removeCallbacksAndMessages(null)
    } catch (_: Throwable) {
      // ignore
    }
  }

  private fun setCurrentAlarmId(id: String?) {
    try {
      val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
      prefs.edit().apply {
        if (id == null) remove(PREFS_KEY_CURRENT_ALARM_ID) else putString(PREFS_KEY_CURRENT_ALARM_ID, id)
        apply()
      }
    } catch (_: Throwable) {
      // ignore
    }
  }

  private fun buildNotification(alarmId: String, phrase: String): Notification {
    val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val ch = NotificationChannel(
        NOTIF_CHANNEL_ID,
        "알람(네이티브)",
        NotificationManager.IMPORTANCE_HIGH
      ).apply {
        description = "정확 알람 포그라운드 서비스"
        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
      }
      mgr.createNotificationChannel(ch)
    }

    val fullScreenIntent = Intent(this, MainActivity::class.java).apply {
      putExtra(EXTRA_ALARM_ID, alarmId)
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
    val fullScreenPi = buildLaunchPendingIntent(this, fullScreenIntent, piFlags)

    return NotificationCompat.Builder(this, NOTIF_CHANNEL_ID)
      .setSmallIcon(R.mipmap.ic_launcher)
      .setContentTitle("알람")
      // 문장 노출 방지: 잠금화면/알림에서 해제 문장이 보이지 않게 고정 메시지 사용
      .setContentText("알람 시간이 되었어요.")
      .setPriority(NotificationCompat.PRIORITY_MAX)
      .setCategory(NotificationCompat.CATEGORY_ALARM)
      .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
      .setOngoing(true)
      .setAutoCancel(false)
      .setFullScreenIntent(fullScreenPi, true)
      .setContentIntent(fullScreenPi)
      .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
      .build()
  }

  private fun buildLaunchPendingIntent(context: Context, intent: Intent, flags: Int): PendingIntent {
    // Android 14+ (특히 16/target 36)에서 풀스크린/콘텐츠 PendingIntent로 Activity를 띄울 때
    // creator opt-in이 없으면 BAL_BLOCK 되는 케이스가 있어 ActivityOptions로 허용 모드 지정.
    return if (Build.VERSION.SDK_INT >= 34) {
      try {
        val opts = ActivityOptions.makeBasic()
        opts.setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
        PendingIntent.getActivity(context, 0, intent, flags, opts.toBundle())
      } catch (_: Throwable) {
        PendingIntent.getActivity(context, 0, intent, flags)
      }
    } else {
      PendingIntent.getActivity(context, 0, intent, flags)
    }
  }

  private fun startPlayback(soundType: String, soundUriStr: String?) {
    stopPlayback()

    val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
    try {
      val max = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)
      audio.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
    } catch (_: Throwable) {
      // 일부 기기에서는 제한될 수 있음
    }

    val uri: Uri = when (soundType) {
      "androidPickedRingtone", "androidPickedAudio" -> {
        val parsed = try { if (soundUriStr.isNullOrBlank()) null else Uri.parse(soundUriStr) } catch (_: Throwable) { null }
        parsed ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
      }
      "ringtone" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
      "notification" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
      else -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
    }

    val attrs = AudioAttributes.Builder()
      .setUsage(AudioAttributes.USAGE_ALARM)
      .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
      .build()

    val mp = MediaPlayer()
    player = mp
    try {
      mp.setAudioAttributes(attrs)
      mp.setDataSource(this, uri)
      mp.isLooping = true
      mp.prepare()
      mp.start()
    } catch (_: Throwable) {
      try {
        mp.reset()
        mp.setAudioStreamType(AudioManager.STREAM_ALARM)
        mp.setDataSource(this, uri)
        mp.isLooping = true
        mp.prepare()
        mp.start()
      } catch (_: Throwable) {
        stopPlayback()
      }
    }
  }

  private fun stopPlayback() {
    val p = player ?: return
    player = null
    try {
      p.stop()
    } catch (_: Throwable) {}
    try {
      p.release()
    } catch (_: Throwable) {}
  }

  override fun onDestroy() {
    try {
      stopVolumeLock()
    } catch (_: Throwable) {}
    try {
      stopPlayback()
    } catch (_: Throwable) {}
    super.onDestroy()
  }

  companion object {
    const val ACTION_START = "com.example.jws_alarm.alarm.START"
    const val ACTION_STOP = "com.example.jws_alarm.alarm.STOP"

    const val EXTRA_ALARM_ID = "alarmId"
    const val EXTRA_SOUND_TYPE = "soundType"
    const val EXTRA_PHRASE = "phrase"
    const val EXTRA_LOCK_VOLUME = "lockVolumeWhileRinging"
    const val EXTRA_SOUND_URI = "soundUri"

    const val PREFS_NAME = "alarm_state"
    const val PREFS_KEY_CURRENT_ALARM_ID = "current_alarm_id"

    private const val NOTIF_CHANNEL_ID = "alarm_native_channel"
    private const val NOTIF_ID = 7401
    private const val TAG = "JWS_ALARM_NATIVE"
  }
}

