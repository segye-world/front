package com.onharu.app

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** 은행 앱의 입출금 알림을 읽어 확인 대기 거래로 모은다. 앱이 꺼져 있어도 시스템이 실행한다. */
class BankNotificationListener : NotificationListenerService() {
    private val store by lazy { BankTransactionStore(this) }

    // 은행 앱이 같은 알림을 다시 띄워도 한 번만 모은다. 원문을 남기지 않도록 메모리에만 둔다.
    private val handled = object : LinkedHashMap<String, Int>() {
        override fun removeEldestEntry(eldest: Map.Entry<String, Int>) = size > MAX_HANDLED
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        // 은행 앱이 아니면 제목과 본문을 꺼내지 않는다.
        if (sbn.packageName !in BANK_PACKAGES) return
        try {
            if (store.isEnabled) collect(sbn)
        } catch (_: Exception) {
            // 알림 내용이 로그에 남지 않도록 버린다.
        }
    }

    private fun collect(sbn: StatusBarNotification) {
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val title = notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val body = (notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: notification.extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()

        val content = "$title\n$body".hashCode()
        if (handled[sbn.key] == content) return

        val postedAt = LocalDateTime.ofInstant(Instant.ofEpochMilli(sbn.postTime), ZoneId.systemDefault())
            .truncatedTo(ChronoUnit.SECONDS)
        BankNotificationParser.parse(title, body, postedAt)?.let(store::add)
        handled[sbn.key] = content
    }

    private companion object {
        const val MAX_HANDLED = 200

        // 은행 앱만 둔다. 문자 앱에는 다른 사람과 나눈 대화가 있으므로 넣지 않는다.
        val BANK_PACKAGES = setOf(
            "nh.smart.banking", // NH스마트뱅킹
            "com.nh.mobilenoti", // NH스마트알림
            "com.kakaobank.channel", // 카카오뱅크
            "com.shinhan.sbanking", // 신한 SOL
            "com.kbstar.kbbank", // KB스타뱅킹
            "com.kbstar.starpush", // KB스타알림
            "com.wooribank.smart.npib", // 우리WON뱅킹
        )
    }
}
