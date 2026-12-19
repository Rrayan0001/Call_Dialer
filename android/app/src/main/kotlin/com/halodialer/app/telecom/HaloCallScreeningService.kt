package com.halodialer.app.telecom

import android.telecom.Call
import android.telecom.CallScreeningService
import com.halodialer.app.storage.HaloDatabase
import com.halodialer.app.contacts.NumberNormalizer

/**
 * Local spam screening (spec 7). Only user-blocked numbers are rejected;
 * unknown numbers are never treated as spam on their own.
 * Emergency and restricted numbers are always allowed through.
 */
class HaloCallScreeningService : CallScreeningService() {

    override fun onScreenCall(callDetails: Call.Details) {
        val handle = callDetails.handle
        val number = handle?.schemeSpecificPart
        val response = when {
            number == null -> allow()
            CallRepository.isLikelyEmergencyNumber(number) -> allow()
            handle.scheme != "tel" -> allow()
            else -> {
                val blocked = runCatching {
                    HaloDatabase.getInstance(applicationContext).blockedNumbers()
                        .any { NumberNormalizer.matches(it, number) }
                }.getOrDefault(false)
                if (blocked) {
                    CallResponse.Builder()
                        .setDisallowCall(true)
                        .setRejectCall(true)
                        .setSkipCallLog(false)
                        .setSkipNotification(false)
                        .build()
                } else allow()
            }
        }
        respondToCall(callDetails, response)
    }

    private fun allow() = CallResponse.Builder()
        .setDisallowCall(false)
        .setRejectCall(false)
        .build()
}
