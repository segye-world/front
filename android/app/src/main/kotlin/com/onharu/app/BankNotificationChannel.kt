package com.onharu.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** 은행 알림 자동 수집의 상태와 모은 거래를 Flutter 화면에 전달한다. */
class BankNotificationChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val store = BankTransactionStore(activity)
    private val notifier = CollectedTransactionNotifier(activity)
    private val listener = ComponentName(activity, BankNotificationListener::class.java)

    init {
        MethodChannel(messenger, "com.onharu.app/bank_notifications").setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (_: Exception) {
                result.error("BANK_NOTIFICATIONS", "은행 알림 수집을 처리하지 못했습니다.", null)
            }
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(
                mapOf(
                    "enabled" to store.isEnabled,
                    "accessGranted" to isAccessGranted(),
                    "alertAllowed" to notifier.isAllowed,
                    "apps" to FinanceApps.namesByGroup(),
                ),
            )
            "setEnabled" -> {
                store.isEnabled = call.arguments as Boolean
                if (!store.isEnabled) notifier.cancel()
                result.success(null)
            }
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            "takeOpenRequest" -> result.success(takeOpenRequest())
            "dismissAlert" -> {
                // 그사이 새로 모인 내역이 있으면 아직 보지 않았으므로 남긴다.
                if (store.read().isEmpty()) notifier.cancel()
                result.success(null)
            }
            "read" -> result.success(store.read())
            "remove" -> {
                store.remove((call.arguments as List<*>).filterIsInstance<String>())
                result.success(null)
            }
            "clear" -> {
                store.clear()
                notifier.cancel()
                takeOpenRequest()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** 팝업 알림을 눌러 열었는지. 한 번만 true 이다. */
    private fun takeOpenRequest(): Boolean {
        val intent = activity.intent
        if (intent?.action != CollectedTransactionNotifier.ACTION_OPEN_INBOX) return false
        intent.action = Intent.ACTION_MAIN
        // 최근 앱 목록에서 다시 열면 예전에 누른 알림이 그대로 전달된다.
        return intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
    }

    private fun isAccessGranted(): Boolean =
        Settings.Secure.getString(activity.contentResolver, "enabled_notification_listeners")
            .orEmpty()
            .split(':')
            .any { ComponentName.unflattenFromString(it) == listener }

    private fun openSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                activity.startActivity(
                    Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                        .putExtra(
                            Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                            listener.flattenToString(),
                        ),
                )
                return
            } catch (_: ActivityNotFoundException) {
                // 온하루 상세 화면이 없는 기기는 아래 목록 화면을 연다.
            } catch (_: SecurityException) {
            }
        }
        activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
    }
}
