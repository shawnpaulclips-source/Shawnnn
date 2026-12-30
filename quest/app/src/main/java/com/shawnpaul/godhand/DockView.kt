package com.shawnpaul.godhand

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.drawable.GradientDrawable
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView

interface DockActions {
    fun zoom(notches: Int)
    fun key(name: String, code: String, keyCode: Int)
    fun type(char: Char)
    fun nextView(): String
    fun resize(factor: Float)
    fun recenter()
    fun toggleRoom(): String
    fun cycleSharpness(): String
    fun credits()
    fun arm(what: String)
    fun speed(notches: Int)
    fun brush(notches: Int)
    fun toggleWalk(): String
}

@SuppressLint("ViewConstructor", "SetTextI18n")
class DockView(context: Context, private val actions: DockActions) : LinearLayout(context) {
    /** True while a hand is pressing the dock, so that pinch isn't also read as a world grab. */
    @Volatile var touched = false
        private set

    private val meter = TextView(context).apply { text = "-- fps"; textSize = 15f; gravity = Gravity.CENTER; setTextColor(Ink.dust) }

    /** Shows how fast the game itself is running. */
    fun fps(value: Int) { meter.text = "$value fps" }

    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER
        setPadding(context.dp(16), context.dp(12), context.dp(16), context.dp(12))
        background = plate(Ink.basalt, Ink.slate, 28)
        row(
            button("Pause") { actions.key(" ", "Space", 32) },
            button("Close window") { actions.key("Escape", "Escape", 27) },
            button("Zoom out") { actions.zoom(-1) },
            button("Zoom in") { actions.zoom(1) },
            typing(),
        )
        row(
            button("Inspect") { actions.arm("inspect") },
            button("Slower") { actions.speed(-1) },
            button("Faster") { actions.speed(1) },
            button("Brush -") { actions.brush(-1) },
            button("Brush +") { actions.brush(1) },
            button("Follow") { actions.arm("follow") },
            button("Possess") { it.text = actions.toggleWalk() },
            button("Jump") { actions.key(" ", "Space", 32) },
            button("Hide UI") { actions.key("h", "KeyH", 72) },
        )
        row(
            button("Table view") { it.text = actions.nextView() },
            button("Smaller") { actions.resize(1 / 1.15f) },
            button("Bigger") { actions.resize(1.15f) },
            button("Recenter") { actions.recenter() },
            button("Hide room") { it.text = actions.toggleRoom() },
            button("Balanced") { it.text = actions.cycleSharpness() },
            button("Credits") { actions.credits() },
            meter,
        )
    }

    override fun dispatchTouchEvent(e: MotionEvent): Boolean {
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> touched = true
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> touched = false
        }
        return super.dispatchTouchEvent(e)
    }

    private fun row(vararg views: TextView) {
        val line = LinearLayout(context)
        views.forEach {
            val size = LayoutParams(0, LayoutParams.MATCH_PARENT, 1f)
            size.setMargins(context.dp(5), context.dp(5), context.dp(5), context.dp(5))
            line.addView(it, size)
        }
        addView(line, LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f))
    }

    private fun plate(fill: Int, edge: Int, radius: Int) = GradientDrawable().apply {
        setColor(fill)
        setStroke(context.dp(2), edge)
        cornerRadius = context.dp(radius).toFloat()
    }

    private fun button(label: String, onPress: (TextView) -> Unit) = TextView(context).apply {
        text = label
        textSize = 17f
        gravity = Gravity.CENTER
        isClickable = true
        isFocusable = true
        setTextColor(Ink.parchment)
        background = plate(Ink.slate, Ink.slate, 16)
        setOnHoverListener { v, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_HOVER_ENTER -> {
                    background = plate(Ink.slate, Ink.ember, 16)
                    v.animate().scaleX(1.05f).scaleY(1.05f).setDuration(120).start()
                }
                MotionEvent.ACTION_HOVER_EXIT -> {
                    background = plate(Ink.slate, Ink.slate, 16)
                    v.animate().scaleX(1f).scaleY(1f).setDuration(160).start()
                }
            }
            false
        }
        setOnClickListener {
            background = plate(Ink.ember, Ink.ember, 16)
            setTextColor(Ink.basalt)
            postDelayed({
                background = plate(Ink.slate, Ink.slate, 16)
                setTextColor(Ink.parchment)
            }, 160)
            onPress(this)
        }
    }

    /** Text typed here is replayed into the game as key presses, for naming worlds and creatures. */
    private fun typing() = EditText(context).apply {
        hint = "Type into game"
        textSize = 17f
        gravity = Gravity.CENTER
        setSingleLine()
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or
            InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
        imeOptions = EditorInfo.IME_ACTION_DONE
        setTextColor(Ink.parchment)
        setHintTextColor(Ink.dust)
        background = plate(Ink.basalt, Ink.dust, 16)
        setOnFocusChangeListener { _, focused ->
            background = plate(Ink.basalt, if (focused) Ink.ember else Ink.dust, 16)
        }
        setOnClickListener {
            requestFocus()
            context.getSystemService(InputMethodManager::class.java).showSoftInput(this, 0)
        }
        addTextChangedListener(object : TextWatcher {
            private var before = ""
            override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) { before = s.toString() }
            override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            override fun afterTextChanged(s: Editable) {
                val now = s.toString()
                if (now.isEmpty() && !hasFocus()) return
                val same = before.commonPrefixWith(now).length
                repeat(before.length - same) { actions.key("Backspace", "Backspace", 8) }
                now.drop(same).forEach(actions::type)
            }
        })
        setOnEditorActionListener { _, id, e ->
            val done = id == EditorInfo.IME_ACTION_DONE || e?.keyCode == KeyEvent.KEYCODE_ENTER
            if (done) {
                actions.key("Enter", "Enter", 13)
                clearFocus()
                text.clear()
            }
            done
        }
    }
}
