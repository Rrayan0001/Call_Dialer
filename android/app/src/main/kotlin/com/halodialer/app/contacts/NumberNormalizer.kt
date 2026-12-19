package com.halodialer.app.contacts

import android.telephony.PhoneNumberUtils
import java.util.Locale

/**
 * Region-aware-as-possible number matching (spec 5.4). Keeps digits + leading '+',
 * falls back to suffix comparison, and refuses to guess on ambiguous short inputs.
 */
object NumberNormalizer {

    fun normalize(raw: String?, defaultCountryIso: String = Locale.getDefault().country): String {
        if (raw.isNullOrBlank()) return ""
        val trimmed = raw.trim()
        val formatted = PhoneNumberUtils.formatNumberToE164(trimmed, defaultCountryIso)
        if (formatted != null) return formatted
        val digits = trimmed.filter { it.isDigit() || it == '+' }
        // 00 international prefix -> +
        return if (digits.startsWith("00")) "+" + digits.drop(2) else digits
    }

    /** True when [a] and [b] denote the same subscriber number (ignoring formatting). */
    fun matches(a: String?, b: String?): Boolean {
        if (a.isNullOrBlank() || b.isNullOrBlank()) return false
        val na = normalize(a); val nb = normalize(b)
        if (na == nb) return true
        val da = na.filter { it.isDigit() }; val db = nb.filter { it.isDigit() }
        if (da.isEmpty() || db.isEmpty()) return false
        // Suffix match only when both are long enough to be unambiguous (country code + subscriber).
        val shorter = minOf(da.length, db.length)
        return shorter >= 10 && (da.endsWith(db) || db.endsWith(da))
    }

    /** Digits-only key for T9 / index lookups. */
    fun digitsKey(raw: String?): String = raw?.filter { it.isDigit() } ?: ""
}
