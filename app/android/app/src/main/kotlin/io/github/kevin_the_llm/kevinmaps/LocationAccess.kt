package io.github.kevin_the_llm.kevinmaps

import android.Manifest
import android.app.AppOpsManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process

/** Whether the person ever allowed the app to see where they are. */
fun hasLocationPermission(context: Context): Boolean =
    context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

/**
 * Whether Android gives the location right now. The permission is only for while the app is in
 * use, and Android ends an app that starts to follow the location outside of that.
 */
fun maySeeLocationNow(context: Context): Boolean {
    if (!hasLocationPermission(context)) return false
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return true
    val appOps = context.getSystemService(AppOpsManager::class.java)
    val answer = appOps.unsafeCheckOpNoThrow(
        AppOpsManager.OPSTR_FINE_LOCATION,
        Process.myUid(),
        context.packageName,
    )
    return answer == AppOpsManager.MODE_ALLOWED
}
