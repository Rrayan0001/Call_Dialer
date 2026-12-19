package com.halodialer.app.telecom

import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.os.Build

/** Default-dialer role helpers (spec 5.1). Never silently change the default. */
object RoleHelper {
    fun isRoleAvailable(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val rm = context.getSystemService(RoleManager::class.java) ?: return false
        return rm.isRoleAvailable(RoleManager.ROLE_DIALER)
    }

    fun isDialerRoleHeld(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val rm = context.getSystemService(RoleManager::class.java) ?: return false
        return rm.isRoleHeld(RoleManager.ROLE_DIALER)
    }

    /** Intent for the system role-request UI; caller must re-check isRoleHeld afterwards. */
    fun createRequestIntent(context: Context): Intent? {
        if (!isRoleAvailable(context)) return null
        val rm = context.getSystemService(RoleManager::class.java) ?: return null
        return rm.createRequestRoleIntent(RoleManager.ROLE_DIALER)
    }

    fun screeningRoleAvailable(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val rm = context.getSystemService(RoleManager::class.java) ?: return false
        return runCatching { rm.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) }.getOrDefault(false)
    }

    fun screeningRoleHeld(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val rm = context.getSystemService(RoleManager::class.java) ?: return false
        return runCatching { rm.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) }.getOrDefault(false)
    }
}
