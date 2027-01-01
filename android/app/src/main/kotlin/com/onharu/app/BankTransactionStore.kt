package com.onharu.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.security.SecureRandom

/**
 * 알림에서 읽은 거래를 앱이 가져갈 때까지 둔다. 원문에는 계좌번호와 잔액이 있으므로 읽어 낸 값만 저장한다.
 *
 * 로그아웃(clear)한 뒤에 저장되지 않도록 수집 여부 확인과 저장을 같은 잠금 안에서 한다.
 */
class BankTransactionStore(context: Context) {
    private val preferences =
        context.applicationContext.getSharedPreferences("onharu_bank_notifications", Context.MODE_PRIVATE)

    /** 사용자가 지금 읽는 앱의 범위에 동의하고 자동 수집을 켰는지. 켜기 전에는 어떤 알림도 읽지 않는다. */
    var isEnabled: Boolean
        get() = synchronized(lock) { preferences.getInt(KEY_CONSENT, 0) == CONSENT_VERSION }
        set(value) = synchronized(lock) {
            check(preferences.edit().putInt(KEY_CONSENT, if (value) CONSENT_VERSION else 0).commit())
        }

    /** 수집이 꺼져 있어 저장하지 않았으면 false 이다. */
    fun add(transaction: BankTransaction, source: String): Boolean = synchronized(lock) {
        if (!isEnabled) return@synchronized false
        val item = JSONObject()
            .put("id", newId())
            .put("direction", transaction.direction)
            .put("amount", transaction.amount)
            .put("time", transaction.time.toString())
            .put("source", source)
        save((items() + item).takeLast(MAX_ITEMS))
        true
    }

    fun read(): List<Map<String, Any>> = synchronized(lock) {
        items().map { item -> FIELDS.filter(item::has).associateWith { item.get(it) } }
    }

    fun remove(ids: Collection<String>) = synchronized(lock) {
        save(items().filterNot { it.getString("id") in ids })
    }

    /** 다음 사용자에게 보이지 않도록 모은 거래를 지우고 수집도 끈다. */
    fun clear() = synchronized(lock) {
        check(preferences.edit().clear().commit())
    }

    private fun items(): List<JSONObject> {
        val stored = JSONArray(preferences.getString(KEY_ITEMS, null) ?: "[]")
        return List(stored.length()) { stored.getJSONObject(it) }
    }

    private fun save(items: List<JSONObject>) {
        check(preferences.edit().putString(KEY_ITEMS, JSONArray(items).toString()).commit())
    }

    private fun newId(): String =
        ByteArray(16).also { SecureRandom().nextBytes(it) }.joinToString("") { "%02x".format(it) }

    private companion object {
        val lock = Any()
        val FIELDS = listOf("id", "direction", "amount", "time", "source")
        const val KEY_CONSENT = "consent"

        // 읽는 앱의 범위를 넓히면 올린다. 다시 동의하기 전까지 수집하지 않는다. (1: 은행, 2: 은행·카드·간편결제·증권)
        const val CONSENT_VERSION = 2
        const val KEY_ITEMS = "items"

        // 앱을 오래 열지 않아도 저장 공간이 계속 늘지 않게 최근 거래만 둔다.
        const val MAX_ITEMS = 500
    }
}
