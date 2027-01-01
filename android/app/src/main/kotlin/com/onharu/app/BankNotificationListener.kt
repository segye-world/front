package com.onharu.app

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** 금융사 앱의 입출금·결제 알림을 읽어 확인 대기 거래로 모은다. 앱이 꺼져 있어도 시스템이 실행한다. */
class BankNotificationListener : NotificationListenerService() {
    private val store by lazy { BankTransactionStore(this) }
    private val notifier by lazy { CollectedTransactionNotifier(this) }

    // 앱이 같은 알림을 다시 띄워도 한 번만 모은다. 원문을 남기지 않도록 메모리에만 둔다.
    private val handled = object : LinkedHashMap<Any, Unit>() {
        override fun removeEldestEntry(eldest: Map.Entry<Any, Unit>) = size > MAX_HANDLED
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        // 금융사 앱이 아니면 제목과 본문을 꺼내지 않는다.
        val source = FinanceApps.nameOf(sbn.packageName) ?: return
        try {
            if (store.isEnabled) collect(sbn, source)
        } catch (_: Exception) {
            // 알림 내용이 로그에 남지 않도록 버린다.
        }
    }

    private fun collect(sbn: StatusBarNotification, source: String) {
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val title = notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val body = (notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: notification.extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()

        val receivedAt = LocalDateTime.ofInstant(
            Instant.ofEpochMilli(notification.`when`.takeIf { it > 0 } ?: sbn.postTime),
            ZoneId.systemDefault(),
        ).truncatedTo(ChronoUnit.SECONDS)
        val transaction = BankNotificationParser.parse(title, body, receivedAt) ?: return

        // 내용이 같아도 시각이 다르면 다른 거래다. 같은 알림을 다시 만들면 when 이 바뀌므로 본문의 시각을 먼저 본다.
        val time: Any = transaction.time.takeIf { it != receivedAt } ?: notification.`when`
        val id = Triple(sbn.key, "$title\n$body".hashCode(), time)
        if (id in handled) return
        val added = store.add(transaction, source)
        handled[id] = Unit
        if (added) notifier.show(store.read().map { it.getValue("direction") as String })
    }

    private companion object {
        const val MAX_HANDLED = 200
    }
}
