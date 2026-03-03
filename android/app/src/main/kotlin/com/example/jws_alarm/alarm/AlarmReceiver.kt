package com.example.jws_alarm.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat

class AlarmReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    val serviceIntent = Intent(context, AlarmForegroundService::class.java).apply {
      action = AlarmForegroundService.ACTION_START
      putExtra(AlarmForegroundService.EXTRA_ALARM_ID, intent.getStringExtra(AlarmForegroundService.EXTRA_ALARM_ID))
      putExtra(AlarmForegroundService.EXTRA_SOUND_TYPE, intent.getStringExtra(AlarmForegroundService.EXTRA_SOUND_TYPE))
      putExtra(AlarmForegroundService.EXTRA_PHRASE, intent.getStringExtra(AlarmForegroundService.EXTRA_PHRASE))
      putExtra(AlarmForegroundService.EXTRA_LOCK_VOLUME, intent.getBooleanExtra(AlarmForegroundService.EXTRA_LOCK_VOLUME, true))
      putExtra(AlarmForegroundService.EXTRA_SOUND_URI, intent.getStringExtra(AlarmForegroundService.EXTRA_SOUND_URI))
    }
    ContextCompat.startForegroundService(context, serviceIntent)
  }
}

