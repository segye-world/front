package com.onharu.app

import java.time.DateTimeException
import java.time.LocalDateTime

data class BankTransaction(val direction: String, val amount: Long, val time: LocalDateTime)

/**
 * 은행 앱 알림에서 거래 한 건을 읽는다. 거래가 아니거나 읽지 못하면 null 이다.
 *
 * 앱이 꺼져 있어도 원문을 저장하지 않고 바로 읽어야 해서 lib/services/transaction_parser.dart 의 규칙을 옮겨 두었다.
 * 규칙을 바꾸면 양쪽을 함께 고치고, test/fixtures/bank_notifications.json 에 예시를 추가한다.
 */
object BankNotificationParser {
    private const val NUMBER = """(\d{1,3}(?:,\d{3})+|\d+)"""
    private const val DIRECTION = """(?:입금|(?<!입)출금)"""

    private val notTransaction = Regex("""인증번호|\(광고\)|예정|거절|실패|한도\s*초과""")
    private val balance = Regex("""(?:잔액|누적(?:\s*(?:이용)?\s*금액)?)\s*[\d,]*\s*원?""")
    private val direction = Regex("""입금|(?<!입)출금""")
    private val payment = Regex("""승인|결제""")
    private val amountAfterDirection = Regex("""$DIRECTION\]?\s*$NUMBER\s*원""")
    private val amountWithWon = Regex("""(?<![\d,])$NUMBER\s*원""")
    private val bareAmountAfterDirection = Regex("""$DIRECTION\]?\s*$NUMBER(?=\s|$)""")
    private val dateTime =
        Regex("""(?<!\d)(?:(\d{4})[./])?(\d{1,2})[./](\d{1,2})\s+(\d{1,2}):(\d{2})""")

    fun parse(title: String, body: String, receivedAt: LocalDateTime): BankTransaction? {
        val text = "$title\n$body".replace(balance, " ")
        if (notTransaction.containsMatchIn(text) || "취소" in text) return null

        val directions = direction.findAll(text).map { it.value }.toMutableSet()
        // 카드·간편결제 알림에는 입금·출금이 없으므로 승인·결제를 지출로 본다.
        if (directions.isEmpty() && payment.containsMatchIn(text)) directions += "출금"
        val amount = (amountAfterDirection.find(text)
            ?: amountWithWon.find(text)
            ?: bareAmountAfterDirection.find(text))
            ?.groupValues?.get(1)?.replace(",", "")?.toLongOrNull()
        if (directions.size != 1 || amount == null || amount <= 0) return null

        val isIncome = directions.single() == "입금"
        if (isIncome && amount == 1L) return null // 계좌 확인용 1원 입금

        return BankTransaction(if (isIncome) "income" else "expense", amount, timeOf(text, receivedAt))
    }

    private fun timeOf(text: String, receivedAt: LocalDateTime): LocalDateTime {
        val (year, month, day, hour, minute) = dateTime.find(text)?.destructured ?: return receivedAt
        return try {
            val time = LocalDateTime.of(
                year.toIntOrNull() ?: receivedAt.year,
                month.toInt(), day.toInt(), hour.toInt(), minute.toInt(),
            )
            // 12월 31일 거래의 알림이 1월 1일에 도착하면 지난해 거래다.
            if (year.isEmpty() && time.isAfter(receivedAt.plusDays(1))) time.minusYears(1) else time
        } catch (_: DateTimeException) {
            receivedAt
        }
    }
}
