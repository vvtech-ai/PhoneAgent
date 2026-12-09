package com.vvtech.phone_agent

import android.app.Activity
import android.app.Application
import android.content.res.AssetManager
import android.graphics.Typeface
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.constraintlayout.widget.ConstraintLayout
import com.weway.chaken.incallsdk.R.id as TrustedCallerId
import kotlin.math.roundToInt

/** Shared host-side typography for the vendor's native settings page. */
internal class TrustedCallerSettingsTypography private constructor(assets: AssetManager) :
    Application.ActivityLifecycleCallbacks {

    private val typefaces: Map<Int, Typeface?> by lazy {
        textRules.values.map { it.weight }.distinct().associateWith { weight ->
            try {
                Typeface.Builder(assets, "flutter_assets/phoneagent/fonts/NotoSansSC.ttf")
                    .setWeight(weight)
                    .setFontVariationSettings("'wght' $weight")
                    .build()
            } catch (_: RuntimeException) {
                null
            }
        }
    }

    override fun onActivityResumed(activity: Activity) {
        if (activity.javaClass.name != SETTINGS_ACTIVITY || typefaces.values.all { it == null }) return
        for ((id, rule) in textRules) {
            val text = activity.findViewById<View>(id) as? TextView ?: continue
            val face = typefaces[rule.weight] ?: continue
            if (text.typeface != face || text.paint.isFakeBoldText) {
                text.setTypeface(face, Typeface.NORMAL)
            }
            if (!rule.keepFontPadding && text.includeFontPadding) text.includeFontPadding = false
            if (rule.description) text.setLineSpacing(text.dp(DESCRIPTION_LINE_GAP).toFloat(), 1f)
            applyConstraints(text, rule)
        }

        val banner = activity.findViewById<View>(TrustedCallerId.container_banner) as? ConstraintLayout
            ?: return
        val params = banner.layoutParams
        if (params.height > 0) {
            // The SDK's fixed height remains the minimum at normal font sizes.
            banner.minHeight = maxOf(banner.minHeight, params.height)
            params.height = ViewGroup.LayoutParams.WRAP_CONTENT
            banner.layoutParams = params
        }
    }

    private fun applyConstraints(text: TextView, rule: TextRule) {
        val params = text.layoutParams as? ConstraintLayout.LayoutParams ?: return
        val topMargin = rule.topGap?.let { text.dp(it) } ?: params.topMargin
        if (topMargin == params.topMargin && !rule.constrainWidth && rule.endBefore == null &&
            rule.baselineWith == null) return

        params.topMargin = topMargin
        if (rule.constrainWidth || rule.endBefore != null) params.constrainedWidth = true
        rule.endBefore?.let {
            params.endToStart = it
            params.horizontalBias = 0f
            params.marginEnd = text.dp(STATUS_GAP)
        }
        rule.baselineWith?.let {
            params.topToTop = ConstraintLayout.LayoutParams.UNSET
            params.baselineToBaseline = it
        }
        text.layoutParams = params
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivityStopped(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) = Unit

    private data class TextRule(
        val weight: Int,
        val topGap: Int? = null,
        val description: Boolean = false,
        val constrainWidth: Boolean = false,
        val endBefore: Int? = null,
        val baselineWith: Int? = null,
        val keepFontPadding: Boolean = false,
    )

    companion object {
        private const val SETTINGS_ACTIVITY = "com.weway.chaken.incallsdk.SettingActivity"
        private const val DESCRIPTION_LINE_GAP = 2
        private const val STATUS_GAP = 8

        private val description = TextRule(weight = 400, topGap = 3, description = true)
        private val state = TextRule(weight = 400)
        private val textRules = mapOf(
            TrustedCallerId.banner_title1 to TextRule(weight = 600, constrainWidth = true),
            TrustedCallerId.banner_title2 to TextRule(weight = 500, topGap = 4, constrainWidth = true),
            TrustedCallerId.tx_grant_permission to TextRule(weight = 700, endBefore = TrustedCallerId.switch_permission),
            TrustedCallerId.tx_why_permisison to description,
            TrustedCallerId.tx_call_permission to TextRule(weight = 700, topGap = 20, endBefore = TrustedCallerId.state_call_permission),
            TrustedCallerId.tx_why_call_permission to description,
            TrustedCallerId.state_call_permission to state.copy(baselineWith = TrustedCallerId.tx_call_permission),
            TrustedCallerId.tx_default_app_permission to TextRule(weight = 700, endBefore = TrustedCallerId.state_default_app_permission),
            TrustedCallerId.why_default_app_permission to description,
            TrustedCallerId.state_default_app_permission to state.copy(baselineWith = TrustedCallerId.tx_default_app_permission),
            TrustedCallerId.tx_floating_permission to TextRule(weight = 700, endBefore = TrustedCallerId.state_floating_permission),
            TrustedCallerId.why_floating_permission to description,
            TrustedCallerId.state_floating_permission to state.copy(baselineWith = TrustedCallerId.tx_floating_permission),
            TrustedCallerId.tx_lock_per to TextRule(weight = 700, endBefore = TrustedCallerId.arrow_lock_per),
            TrustedCallerId.why_tx_lock_per to description,
            TrustedCallerId.tx_contact_permission to TextRule(weight = 700, endBefore = TrustedCallerId.state_contact_permission),
            TrustedCallerId.why_contact_permission to description,
            TrustedCallerId.state_contact_permission to state,
            TrustedCallerId.tx_my_phone_num to TextRule(weight = 700, endBefore = TrustedCallerId.tx_state_set_nums),
            TrustedCallerId.why_my_phone_num to description,
            TrustedCallerId.tx_state_set_nums to state,
            TrustedCallerId.tx_up_log_or_about_us to TextRule(weight = 700, endBefore = TrustedCallerId.tx_version),
            TrustedCallerId.tx_version to state,
            TrustedCallerId.tv_skip to state.copy(keepFontPadding = true),
        )

        fun install(app: Application) {
            app.registerActivityLifecycleCallbacks(TrustedCallerSettingsTypography(app.assets))
        }

        private fun View.dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()
    }
}
