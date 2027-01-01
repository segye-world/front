package com.onharu.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class FinanceAppsTest {
    @Test
    fun `메신저와 문자, 포털 앱은 읽지 않는다`() {
        val others = listOf(
            "com.kakao.talk",
            "com.nhn.android.search",
            "com.samsung.android.messaging",
            "com.google.android.apps.messaging",
            "com.android.mms",
            "org.telegram.messenger",
            "jp.naver.line.android",
        )
        others.forEach { assertNull(it, FinanceApps.nameOf(it)) }
    }

    @Test
    fun `앱 이름은 서로 겹치지 않는다`() {
        val names = FinanceApps.namesByGroup().values.flatten()
        assertEquals(names.size, names.toSet().size)
        assertNotNull(FinanceApps.nameOf("com.kakaobank.channel"))
    }
}
