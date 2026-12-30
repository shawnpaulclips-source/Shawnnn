package com.shawnpaul.godhand

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.view.MotionEvent
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout

enum class Touch { DOWN, MOVE, UP }

/** Live world data from world.js. Called on the WebView's JavaScript thread. */
interface WorldFeed {
    fun size(w: Int, h: Int)
    fun terrain(data: String, x0: Int, y0: Int, step: Int, n: Int)
    fun buildings(data: String, x0: Int, y0: Int, step: Int, n: Int)
    fun units(data: String, x0: Int, y0: Int, step: Int, n: Int)
    fun effects(data: String, x0: Int, y0: Int, step: Int, n: Int)
    fun fps(value: Int)
    /** Number for a piece of the game's art, or -1 when there is no model for it. */
    fun model(key: String): Int
    fun palette(colors: IntArray): Int
}

/** Hosts the game page. Pointer events are handed to [onPointer] instead of the page, so hands stay in charge. */
@SuppressLint("SetJavaScriptEnabled", "ViewConstructor")
class GameView(
    context: Context,
    private val files: GameFiles,
    private val feed: WorldFeed,
    private val onPointer: (Touch, Float, Float) -> Unit,
) : FrameLayout(context) {
    private val card = CreditsCard(context)
    private var web: WebView? = null
    private var worldReady = false
    @Volatile private var scale = 1f

    init {
        setBackgroundColor(Color.BLACK)
        addView(card, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        card.show()
        if (files.available) start() else card.status(
            "No game files found.\nCopy your game zip to\n${files.dropPath.path}\nthen reopen the app.")
    }

    private fun start() {
        card.status("Shaping the world…")
        val view = WebView(context)
        view.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            useWideViewPort = true
            loadWithOverviewMode = true
            mediaPlaybackRequiresUserGesture = false
        }
        view.setBackgroundColor(Color.BLACK)
        view.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false)
        view.addJavascriptInterface(Host(), "QuestHost")
        view.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(v: WebView, r: WebResourceRequest) =
                files.respond(r.url.host, r.url.path)

            override fun onRenderProcessGone(v: WebView, detail: RenderProcessGoneDetail): Boolean {
                removeView(v)
                v.destroy()
                web = null
                worldReady = false
                scale = 0.75f
                card.show()
                start()
                card.status("The game ran out of memory.\nRestarting at a lower resolution…")
                return true
            }
        }
        web = view
        addView(view, 0, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        view.loadUrl("https://${GameFiles.HOST}/")
    }

    fun js(call: String) { web?.evaluateJavascript("window.QuestBridge&&QuestBridge.$call", null) }

    fun world(call: String) { web?.evaluateJavascript("window.QuestWorld&&QuestWorld.$call", null) }

    fun setScale(value: Float) { scale = value; js("setScale($value)") }

    fun showCredits() { card.status(""); card.show(); card.hideAfter(6000) }

    fun pause() { js("cancel()"); js("save()"); web?.onPause() }

    fun resume() { web?.onResume() }

    fun close() { web?.destroy(); web = null }

    override fun dispatchTouchEvent(e: MotionEvent): Boolean {
        val kind = when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> Touch.DOWN
            MotionEvent.ACTION_MOVE -> Touch.MOVE
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> Touch.UP
            else -> return true
        }
        send(kind, e)
        return true
    }

    override fun dispatchGenericMotionEvent(e: MotionEvent): Boolean {
        if (e.actionMasked == MotionEvent.ACTION_HOVER_MOVE || e.actionMasked == MotionEvent.ACTION_HOVER_ENTER) {
            send(Touch.MOVE, e)
        }
        return true
    }

    private fun send(kind: Touch, e: MotionEvent) {
        if (worldReady && width > 0 && height > 0) onPointer(kind, e.x / width, e.y / height)
    }

    private inner class Host {
        @JavascriptInterface fun renderScale() = scale

        @JavascriptInterface fun onSize(w: Int, h: Int) = feed.size(w, h)

        @JavascriptInterface fun onTerrain(data: String, x0: Int, y0: Int, step: Int, n: Int) =
            feed.terrain(data, x0, y0, step, n)

        @JavascriptInterface fun onBuildings(data: String, x0: Int, y0: Int, step: Int, n: Int) =
            feed.buildings(data, x0, y0, step, n)

        @JavascriptInterface fun onUnits(data: String, x0: Int, y0: Int, step: Int, n: Int) =
            feed.units(data, x0, y0, step, n)

        @JavascriptInterface fun onEffects(data: String, x0: Int, y0: Int, step: Int, n: Int) =
            feed.effects(data, x0, y0, step, n)

        @JavascriptInterface fun model(key: String): Int = feed.model(key)

        @JavascriptInterface fun palette(colors: String): Int =
            feed.palette(colors.split(',').map { it.toInt() }.toIntArray())

        @JavascriptInterface fun onFps(value: Int) = feed.fps(value)

        @JavascriptInterface fun mods(): String = org.json.JSONArray(files.mods()).toString()

        @JavascriptInterface fun onWorld() {
            post { worldReady = true; card.status("The world is yours."); card.hideAfter(2500) }
        }
    }
}
