package com.example.jws_alarm

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

class AlarmRingingActivity : FlutterFragmentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
      setShowWhenLocked(true)
      setTurnScreenOn(true)
    } else {
      @Suppress("DEPRECATION")
      window.addFlags(
        WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
          WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
          WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
      )
    }

    try {
      val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        km.requestDismissKeyguard(this, null)
      }
    } catch (_: Throwable) {
      // ignore
    }

    super.onCreate(savedInstanceState)
  }

  override fun getInitialRoute(): String {
    val id = intent?.getStringExtra("alarmId")
    // 잠금 화면/알람 진입은 "간편 UI(큰 문장 + 사진찍기 버튼)"로 통일
    return if (id.isNullOrBlank()) "/ring?compact=1" else "/ring?id=$id&compact=1"
  }
}

