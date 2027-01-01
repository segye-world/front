package com.onharu.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/** 금융 앱 알림에서 거래를 모으면 화면 위에 팝업 알림을 띄운다. 앱이 꺼져 있어도 띄울 수 있게 Flutter 를 쓰지 않는다. */
class CollectedTransactionNotifier(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** 사용자가 온하루 알림이나 이 채널을 끄지 않았는지. */
    val isAllowed: Boolean
        get() = manager.areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                manager.getNotificationChannel(CHANNEL_ID)?.importance != NotificationManager.IMPORTANCE_NONE)

    /** [directions] 는 앱이 아직 가져가지 않은 거래의 수입·지출 구분이다. */
    fun show(directions: List<String>) {
        if (directions.isEmpty()) return
        manager.notify(TAG, ID, build(summaryOf(directions)))
    }

    fun cancel() = manager.cancel(TAG, ID)

    private fun build(text: String): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // 중요도가 높아야 화면 위에 팝업으로 뜬다.
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "수집된 내역 알림", NotificationManager.IMPORTANCE_HIGH)
                    .apply { description = "금융 앱 알림에서 지출·수입 내역을 모으면 알려드려요" },
            )
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        return builder
            .setSmallIcon(R.drawable.ic_stat_notify)
            .setContentTitle("확인할 지출·수입 내역이 있어요")
            .setContentText(text)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(openInbox())
            .setAutoCancel(true)
            .build()
    }

    private fun openInbox(): PendingIntent = PendingIntent.getActivity(
        context,
        ID,
        Intent(context, MainActivity::class.java)
            .setAction(ACTION_OPEN_INBOX)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP,
            ),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val ACTION_OPEN_INBOX = "com.onharu.app.OPEN_TRANSACTION_INBOX"
        private const val CHANNEL_ID = "collected_transactions"

        // 할 일 알림(0부터의 순번, 1000000)과 겹치지 않게 한다.
        private const val TAG = "collected_transactions"
        private const val ID = 2_000_000

        /** 잠금 화면에 보일 수 있어 금액과 앱 이름은 넣지 않는다. */
        fun summaryOf(directions: List<String>): String {
            val income = directions.count { it == "income" }
            val expense = directions.size - income
            val counts = listOfNotNull(
                "지출 ${expense}건".takeIf { expense > 0 },
                "수입 ${income}건".takeIf { income > 0 },
            ).joinToString()
            return "${counts}을 모았어요. 눌러서 확인해 주세요."
        }
    }
}
