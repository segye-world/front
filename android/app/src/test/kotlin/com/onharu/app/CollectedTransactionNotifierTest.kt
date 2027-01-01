package com.onharu.app

import org.junit.Assert.assertEquals
import org.junit.Test

class CollectedTransactionNotifierTest {
    @Test
    fun `지출과 수입 건수를 알리고 없는 쪽은 뺀다`() {
        fun summary(vararg directions: String) = CollectedTransactionNotifier.summaryOf(directions.toList())

        assertEquals("지출 2건, 수입 1건을 모았어요. 눌러서 확인해 주세요.", summary("expense", "income", "expense"))
        assertEquals("지출 1건을 모았어요. 눌러서 확인해 주세요.", summary("expense"))
        assertEquals("수입 1건을 모았어요. 눌러서 확인해 주세요.", summary("income"))
    }
}
