package com.vvtech.phone_agent

import android.app.Activity
import android.app.Service
import android.app.job.JobParameters
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.telecom.Call
import android.telecom.CallScreeningService
import android.util.AtomicFile
import androidx.annotation.RequiresApi
import androidx.core.app.CoreComponentFactory
import java.io.File
import java.io.IOException

internal object StartupPrivacy {
    const val CHANNEL = "phone_agent/startup_privacy"
    private const val ACCEPTED = "v1"
    private fun record(context: Context) =
        AtomicFile(File(context.noBackupFilesDir, "startup-privacy-consent"))

    fun accepted(context: Context): Boolean =
        try { record(context).readFully().decodeToString() == ACCEPTED }
        catch (_: IOException) { false }

    fun accept(context: Context) {
        val record = record(context)
        val stream = record.startWrite()
        try {
            stream.write(ACCEPTED.encodeToByteArray())
            stream.fd.sync()
            record.finishWrite(stream)
        } catch (e: IOException) {
            record.failWrite(stream)
            throw e
        }
        check(accepted(context))
    }

    @Volatile var businessStarted = false
        private set

    fun markBusinessStarted(context: Context) {
        // Before API 28 there is no component factory. Start with the vendor
        // entries disabled and expose them only once this installation consents.
        if (Build.VERSION.SDK_INT < 28) enableLegacyEntries(context)
        businessStarted = true
    }

    private fun enableLegacyEntries(context: Context) {
        val prefs = context.getSharedPreferences("startup_privacy_components", Context.MODE_PRIVATE)
        if (prefs.getBoolean("enabled_v1", false)) return
        val manager = context.packageManager
        for (name in receivers + activities + screeningService + transportJob) {
            val component = ComponentName(context, name)
            if (manager.getComponentEnabledSetting(component) == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT) {
                manager.setComponentEnabledSetting(component,
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            }
        }
        prefs.edit().putBoolean("enabled_v1", true).commit()
    }

    const val screeningService = "com.weway.chaken.incallsdk.ChakenCallScreeningService"
    const val transportJob = "com.google.android.datatransport.runtime.scheduling.jobscheduling.JobInfoSchedulerService"
    val receivers = setOf(
        "com.google.android.datatransport.runtime.scheduling.jobscheduling.AlarmManagerSchedulerBroadcastReceiver",
        "com.weway.chaken.api.impl.PreciseCallReceiver",
        "com.weway.chaken.incallsdk.PhoneStateReceiver",
        "com.weway.chaken.incallsdk.utils.SimStateReceiver",
    )
    val activities = setOf(
        "com.weway.chaken.incallsdk.MainActivity",
        "com.weway.chaken.incallsdk.AgreementActivity",
        "com.weway.chaken.incallsdk.NewSplashActivity",
        "com.weway.chaken.incallsdk.SettingActivity",
        "com.weway.chaken.incallsdk.AboutUsActivity",
        "com.weway.chaken.incallsdk.SettingFinishActivity",
        "com.weway.chaken.incallsdk.WebBrowserActivity",
        "com.weway.chaken.incallsdk.SelectSimLoginActivity",
        "com.weway.chaken.incallsdk.login.CountrySelectActivity",
        "com.weway.chaken.incallsdk.login.LoginActivity",
        "com.alipay.sdk.app.PayResultActivity",
        "com.alipay.sdk.app.AlipayResultActivity",
    )
}

/** Keep the vendor component identities (including the current screening role). */
@RequiresApi(28)
class StartupPrivacyComponentFactory : CoreComponentFactory() {
    override fun instantiateReceiver(cl: ClassLoader, name: String, intent: Intent?): BroadcastReceiver =
        if (!StartupPrivacy.businessStarted && name in StartupPrivacy.receivers) {
            object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) = Unit
            }
        } else super.instantiateReceiver(cl, name, intent)

    override fun instantiateService(cl: ClassLoader, name: String, intent: Intent?): Service =
        if (StartupPrivacy.businessStarted) super.instantiateService(cl, name, intent)
        else when (name) {
            StartupPrivacy.screeningService -> object : CallScreeningService() {
                override fun onScreenCall(details: Call.Details) {
                    respondToCall(details, CallResponse.Builder().build())
                }
            }
            StartupPrivacy.transportJob -> object : JobService() {
                override fun onStartJob(params: JobParameters): Boolean = false
                override fun onStopJob(params: JobParameters): Boolean = false
            }
            else -> super.instantiateService(cl, name, intent)
        }

    override fun instantiateActivity(cl: ClassLoader, name: String, intent: Intent?): Activity =
        if (!StartupPrivacy.businessStarted && name in StartupPrivacy.activities) PrivacyRedirectActivity()
        else super.instantiateActivity(cl, name, intent)
}

private class PrivacyRedirectActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        })
        finish()
    }
}
