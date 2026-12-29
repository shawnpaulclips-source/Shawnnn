package com.shawnpaul.godhand

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.animation.DecelerateInterpolator
import android.widget.LinearLayout
import android.widget.TextView

object Ink {
    val basalt = Color.parseColor("#14120F")
    val slate = Color.parseColor("#2A2620")
    val parchment = Color.parseColor("#EADFC6")
    val dust = Color.parseColor("#A89C84")
    val ember = Color.parseColor("#E5813B")
}

fun Context.dp(value: Int) = (value * resources.displayMetrics.density).toInt()

/** Developer card shown while the world loads and from the dock's Credits button. */
class CreditsCard(context: Context) : LinearLayout(context) {
    private val status = line("", 20f, Ink.dust)
    private val parts: List<View>
    private val dismiss = Runnable {
        animate().alpha(0f).setDuration(600).withEndAction { visibility = View.GONE }
    }

    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER
        background = GradientDrawable(GradientDrawable.Orientation.TL_BR, intArrayOf(Ink.slate, Ink.basalt))
        val rule = View(context).apply { setBackgroundColor(Ink.ember) }
        parts = listOf(
            line("VR EDITION BY", 18f, Ink.dust).apply { letterSpacing = 0.35f },
            line("Shawn Paul", 76f, Ink.parchment).apply { typeface = Typeface.create("serif", Typeface.BOLD) },
            rule,
            line("Original game: WorldBox by Maxim Karpenko", 20f, Ink.parchment),
            line("Unofficial personal build", 16f, Ink.dust),
            status,
        )
        parts.forEach {
            val size = if (it === rule) LayoutParams(context.dp(120), context.dp(3))
            else LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
            size.setMargins(0, context.dp(8), 0, context.dp(8))
            addView(it, size)
        }
    }

    private fun line(value: String, size: Float, ink: Int) = TextView(context).apply {
        text = value
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(ink)
    }

    fun status(value: String) { status.text = value }

    fun show() {
        removeCallbacks(dismiss)
        animate().cancel()
        visibility = View.VISIBLE
        alpha = 1f
        parts.forEachIndexed { i, v ->
            v.alpha = 0f
            v.translationY = context.dp(24).toFloat()
            v.animate().alpha(1f).translationY(0f).setStartDelay(120L * i).setDuration(520)
                .setInterpolator(DecelerateInterpolator(2f)).start()
        }
    }

    fun hideAfter(ms: Long) { removeCallbacks(dismiss); postDelayed(dismiss, ms) }
}
