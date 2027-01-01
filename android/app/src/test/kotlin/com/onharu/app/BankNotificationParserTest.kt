package com.onharu.app

import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDateTime

// Dart 의 TransactionParser 와 같은 예시로 검증해 두 규칙이 어긋나지 않게 한다.
class BankNotificationParserTest {
    @Test
    fun readsSharedExamplesLikeDartParser() {
        val cases = JSONArray(File("../../test/fixtures/bank_notifications.json").readText())
        assertTrue(cases.length() > 0)

        for (i in 0 until cases.length()) {
            val case = cases.getJSONObject(i)
            val expected = case.optJSONObject("expected")?.let {
                BankTransaction(
                    it.getString("direction"),
                    it.getLong("amount"),
                    LocalDateTime.parse(it.getString("time")),
                )
            }
            val actual = BankNotificationParser.parse(
                case.getString("title"),
                case.getString("body"),
                LocalDateTime.parse(case.optString("receivedAt", "2026-11-20T09:00")),
            )
            assertEquals(case.getString("name"), expected, actual)
        }
    }
}
