package com.example.jws_alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.media.RingtoneManager
import android.content.Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
import android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION
import android.content.Intent.CATEGORY_OPENABLE
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterFragmentActivity
import com.example.jws_alarm.alarm.AlarmForegroundService
import com.example.jws_alarm.alarm.AlarmReceiver
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.result.ActivityResult
import kotlin.system.exitProcess

class MainActivity : FlutterFragmentActivity() {
  private var pendingResult: MethodChannel.Result? = null
  private var pendingPicker: String? = null
  private var previewPlayer: MediaPlayer? = null
  private var lastAutoRoutedAlarmId: String? = null
  private var inkChannel: DigitalInkChannel? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    applyLockScreenFlagsIfAlarmIntent(intent)
    super.onCreate(savedInstanceState)
  }

  override fun onPostResume() {
    super.onPostResume()
    maybeAutoRouteToRinging()
  }

  private val ringtonePickerLauncher = registerForActivityResult(
    ActivityResultContracts.StartActivityForResult()
  ) { res: ActivityResult ->
    val r = pendingResult
    val kind = pendingPicker
    pendingResult = null
    pendingPicker = null
    if (r == null || kind != "ringtone") return@registerForActivityResult
    if (res.resultCode != Activity.RESULT_OK) {
      r.success(null)
      return@registerForActivityResult
    }
    val uri: Uri? = res.data?.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
    r.success(uri?.toString())
  }

  private val audioFilePickerLauncher = registerForActivityResult(
    ActivityResultContracts.StartActivityForResult()
  ) { res: ActivityResult ->
    val r = pendingResult
    val kind = pendingPicker
    pendingResult = null
    pendingPicker = null
    if (r == null || kind != "audio") return@registerForActivityResult
    if (res.resultCode != Activity.RESULT_OK) {
      r.success(null)
      return@registerForActivityResult
    }
    val uri: Uri? = res.data?.data
    if (uri != null) {
      try {
        val flags = res.data?.flags ?: 0
        val takeFlags = flags and (FLAG_GRANT_READ_URI_PERMISSION or FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        contentResolver.takePersistableUriPermission(uri, takeFlags)
      } catch (_: Throwable) {}
    }
    r.success(uri?.toString())
  }

  override fun getInitialRoute(): String {
    // flutter_local_notifications가 띄운 알림 탭: intent extra "payload"에 알람ID가 들어옴
    // 네이티브 전체화면/알람: intent extra "alarmId" 사용
    val alarmId = intent?.getStringExtra(AlarmForegroundService.EXTRA_ALARM_ID)
    val payload = intent?.getStringExtra("payload")
    // 런처로 "앱을 다시 실행"한 경우에는 intent에 alarmId가 없을 수 있어
    // 네이티브 prefs에 저장된 "현재 울리는 알람"을 fallback으로 사용.
    val stored = getCurrentAlarmId()
    val id = if (!alarmId.isNullOrBlank()) alarmId else if (!payload.isNullOrBlank()) payload else stored
    lastAutoRoutedAlarmId = id
    // 잠금 해제 후에는 버튼 화면만 띄우고(자동 카메라 X) 사용자가 눌러 촬영하도록 한다.
    return if (id.isNullOrBlank()) "/" else "/ring?id=$id&compact=1"
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    applyLockScreenFlagsIfAlarmIntent(intent)
    val alarmId = intent.getStringExtra(AlarmForegroundService.EXTRA_ALARM_ID)
    val payload = intent.getStringExtra("payload")
    val stored = getCurrentAlarmId()
    val id = if (!alarmId.isNullOrBlank()) alarmId else if (!payload.isNullOrBlank()) payload else stored
    if (!id.isNullOrBlank()) {
      lastAutoRoutedAlarmId = id
      try {
        flutterEngine?.navigationChannel?.pushRoute("/ring?id=$id&compact=1")
      } catch (_: Throwable) {
        // ignore
      }
    }
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    inkChannel = DigitalInkChannel(applicationContext)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jws_alarm/ink")
      .setMethodCallHandler { call, result ->
        val handled = inkChannel?.handle(call, result) ?: false
        if (!handled) result.notImplemented()
      }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jws_alarm/alarm")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "getCurrentAlarmId" -> {
            result.success(getCurrentAlarmId())
          }
          "scheduleAlarm" -> {
            val id = call.argument<String>("id") ?: ""
            val triggerAt = call.argument<Number>("triggerAtMillis")?.toLong() ?: 0L
            val soundType = call.argument<String>("soundType") ?: "alarm"
            val phrase = call.argument<String>("phrase") ?: ""
            val lockVolume = call.argument<Boolean>("lockVolumeWhileRinging") ?: true
            val soundUri = call.argument<String>("soundUri")
            scheduleExactAlarm(id, triggerAt, soundType, phrase, lockVolume, soundUri)
            result.success(null)
          }
          "cancelAlarm" -> {
            val id = call.argument<String>("id") ?: ""
            cancelExactAlarm(id)
            result.success(null)
          }
          "stopCurrentAlarm" -> {
            stopCurrentAlarm()
            result.success(null)
          }
          "playPreview" -> {
            val soundType = call.argument<String>("soundType") ?: "alarm"
            val soundUri = call.argument<String>("soundUri")
            val forceMax = call.argument<Boolean>("forceMaxVolume") ?: true
            playPreview(soundType, soundUri, forceMax)
            result.success(null)
          }
          "stopPreview" -> {
            stopPreview()
            result.success(null)
          }
          "pickRingtoneUri" -> {
            if (pendingResult != null) {
              result.error("BUSY", "Picker already active", null)
              return@setMethodCallHandler
            }
            pendingResult = result
            pendingPicker = "ringtone"
            val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
              putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_RINGTONE)
              putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
              putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
              putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "벨소리 선택")
            }
            ringtonePickerLauncher.launch(intent)
          }
          "pickAudioFileUri" -> {
            if (pendingResult != null) {
              result.error("BUSY", "Picker already active", null)
              return@setMethodCallHandler
            }
            pendingResult = result
            pendingPicker = "audio"
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
              addCategory(CATEGORY_OPENABLE)
              type = "audio/*"
              addFlags(FLAG_GRANT_READ_URI_PERMISSION)
              addFlags(FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
            audioFilePickerLauncher.launch(intent)
          }
          "openExactAlarmSettings" -> {
            openExactAlarmSettings()
            result.success(null)
          }
          "openIgnoreBatteryOptimizations" -> {
            openIgnoreBatteryOptimizations()
            result.success(null)
          }
          "openDndAccessSettings" -> {
            openDndAccessSettings()
            result.success(null)
          }
          "exitAppCompletely" -> {
            exitAppCompletely()
            result.success(null)
          }
          else -> result.notImplemented()
        }
      }
  }

  private fun getCurrentAlarmId(): String? {
    return try {
      val prefs = getSharedPreferences(AlarmForegroundService.PREFS_NAME, Context.MODE_PRIVATE)
      prefs.getString(AlarmForegroundService.PREFS_KEY_CURRENT_ALARM_ID, null)
    } catch (_: Throwable) {
      null
    }
  }

  override fun onDestroy() {
    try {
      stopPreview()
    } catch (_: Throwable) {}
    super.onDestroy()
  }

  private fun scheduleExactAlarm(id: String, triggerAtMillis: Long, soundType: String, phrase: String, lockVolume: Boolean, soundUri: String?) {
    val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
    val pi = alarmPendingIntent(id, soundType, phrase, lockVolume, soundUri)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      if (!alarmManager.canScheduleExactAlarms()) {
        // Android 12+에서 정확 알람 권한이 없으면 setExact*가 무시/제한될 수 있음.
        // 대신 setAlarmClock()은 예외로 허용되므로, 알람 시점에 OCR 화면이 뜨도록 fallback.
        try {
          val showIntent = Intent(this, AlarmRingingActivity::class.java).apply {
            putExtra(AlarmForegroundService.EXTRA_ALARM_ID, id)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
          }
          val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
          val showPi = PendingIntent.getActivity(this, (id.hashCode() and 0x7fffffff), showIntent, flags)
          alarmManager.setAlarmClock(AlarmManager.AlarmClockInfo(triggerAtMillis, showPi), pi)
          return
        } catch (_: Throwable) {
          return
        }
      }
    }

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
    } else {
      @Suppress("DEPRECATION")
      alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
    }
  }

  private fun cancelExactAlarm(id: String) {
    val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
    val pi = alarmPendingIntent(id, "alarm", "", true, null)
    alarmManager.cancel(pi)
    pi.cancel()
  }

  private fun stopCurrentAlarm() {
    val stopIntent = Intent(this, AlarmForegroundService::class.java).apply {
      action = AlarmForegroundService.ACTION_STOP
    }
    startService(stopIntent)
  }

  private fun playPreview(soundType: String, soundUri: String?, forceMaxVolume: Boolean) {
    stopPreview()

    val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
    if (forceMaxVolume) {
      try {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        audio.setStreamVolume(AudioManager.STREAM_ALARM, max, 0)
      } catch (_: Throwable) {}
    }

    val uri: Uri = when (soundType) {
      "androidPickedRingtone", "androidPickedAudio" -> {
        val parsed = try { if (soundUri.isNullOrBlank()) null else Uri.parse(soundUri) } catch (_: Throwable) { null }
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
    previewPlayer = mp
    try {
      mp.setAudioAttributes(attrs)
      mp.setDataSource(this, uri)
      mp.isLooping = true
      mp.prepare()
      mp.start()
    } catch (_: Throwable) {
      stopPreview()
    }
  }

  private fun stopPreview() {
    val p = previewPlayer ?: return
    previewPlayer = null
    try { p.stop() } catch (_: Throwable) {}
    try { p.release() } catch (_: Throwable) {}
  }

  private fun alarmPendingIntent(id: String, soundType: String, phrase: String, lockVolume: Boolean, soundUri: String?): PendingIntent {
    val intent = Intent(this, AlarmReceiver::class.java).apply {
      putExtra(AlarmForegroundService.EXTRA_ALARM_ID, id)
      putExtra(AlarmForegroundService.EXTRA_SOUND_TYPE, soundType)
      putExtra(AlarmForegroundService.EXTRA_PHRASE, phrase)
      putExtra(AlarmForegroundService.EXTRA_LOCK_VOLUME, lockVolume)
      putExtra(AlarmForegroundService.EXTRA_SOUND_URI, soundUri)
    }
    val requestCode = (id.hashCode() and 0x7fffffff)
    val flags = PendingIntent.FLAG_UPDATE_CURRENT or
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
    return PendingIntent.getBroadcast(this, requestCode, intent, flags)
  }

  private fun openExactAlarmSettings() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      try {
        startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM))
        return
      } catch (_: Throwable) {}
    }
    // fallback
    try {
      startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
        data = Uri.fromParts("package", packageName, null)
      })
    } catch (_: Throwable) {}
  }

  private fun openIgnoreBatteryOptimizations() {
    try {
      val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !pm.isIgnoringBatteryOptimizations(packageName)) {
        startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
          data = Uri.parse("package:$packageName")
        })
        return
      }
    } catch (_: Throwable) {}
    try {
      startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
    } catch (_: Throwable) {}
  }

  private fun openDndAccessSettings() {
    try {
      startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
    } catch (_: Throwable) {}
  }

  private fun exitAppCompletely() {
    try {
      runOnUiThread {
        try {
          // 최근 앱에서 제거까지 최대한 시도
          finishAndRemoveTask()
        } catch (_: Throwable) {
          try { finishAffinity() } catch (_: Throwable) {}
        }
        // 일부 기기에서는 finish류만으로 프로세스가 남아 있을 수 있어 강제 종료도 함께 수행
        try {
          Process.killProcess(Process.myPid())
        } catch (_: Throwable) {}
        try {
          exitProcess(0)
        } catch (_: Throwable) {}
      }
    } catch (_: Throwable) {
      try { Process.killProcess(Process.myPid()) } catch (_: Throwable) {}
      try { exitProcess(0) } catch (_: Throwable) {}
    }
  }

  private fun applyLockScreenFlagsIfAlarmIntent(i: Intent?) {
    val alarmId = i?.getStringExtra(AlarmForegroundService.EXTRA_ALARM_ID)
    val payload = i?.getStringExtra("payload")
    val id = if (!alarmId.isNullOrBlank()) alarmId else payload
    val isAlarmLaunch = !id.isNullOrBlank()

    try {
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
        setShowWhenLocked(isAlarmLaunch)
        setTurnScreenOn(isAlarmLaunch)
      } else {
        @Suppress("DEPRECATION")
        if (isAlarmLaunch) {
          window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
              WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
              WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
          )
        } else {
          window.clearFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
              WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
              WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
          )
        }
      }
    } catch (_: Throwable) {}

    if (isAlarmLaunch) {
      try {
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
          km.requestDismissKeyguard(this, null)
        }
      } catch (_: Throwable) {}
    }
  }

  private fun maybeAutoRouteToRinging() {
    val id = getCurrentAlarmId()
    if (id.isNullOrBlank()) {
      lastAutoRoutedAlarmId = null
      return
    }
    if (id == lastAutoRoutedAlarmId) return
    lastAutoRoutedAlarmId = id
    try {
      flutterEngine?.navigationChannel?.pushRoute("/ring?id=$id&compact=1")
    } catch (_: Throwable) {
      // ignore
    }
  }
}
