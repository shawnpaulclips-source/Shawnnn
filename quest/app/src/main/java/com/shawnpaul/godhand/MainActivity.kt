package com.shawnpaul.godhand

import android.os.Bundle
import com.meta.spatial.core.Entity
import com.meta.spatial.core.PerformanceLevel
import com.meta.spatial.core.Pose
import com.meta.spatial.core.Quaternion
import com.meta.spatial.core.SpatialFeature
import com.meta.spatial.core.SpatialSDKExperimentalAPI
import com.meta.spatial.core.Vector3
import com.meta.spatial.runtime.ReferenceSpace
import com.meta.spatial.toolkit.AppSystemActivity
import com.meta.spatial.toolkit.DpPerMeterDisplayOptions
import com.meta.spatial.toolkit.Panel
import com.meta.spatial.toolkit.PanelRegistration
import com.meta.spatial.toolkit.QuadShapeOptions
import com.meta.spatial.toolkit.Scale
import com.meta.spatial.toolkit.SceneObjectSystem
import com.meta.spatial.toolkit.Transform
import com.meta.spatial.toolkit.UIPanelSettings
import com.meta.spatial.toolkit.ViewPanelRegistration
import com.meta.spatial.vr.VRFeature

class MainActivity : AppSystemActivity(), DockActions, WorldFeed {
    private enum class View(val next: String) { WORLD("Table view"), TABLE("Wall view"), WALL("3D world") }

    private lateinit var files: GameFiles
    private val models by lazy { files.models() }
    private var game: GameView? = null
    private var dock: DockView? = null
    private var board: Entity? = null
    private var tray: Entity? = null
    private var boardPose = Pose()
    private var view = View.WORLD
    @Volatile private var diorama: Diorama? = null
    private var showRoom = true
    private var size = SCREEN_SCALE
    private var sharpness = 1
    private var ticks = 0
    private var worldSize: Pair<Int, Int>? = null
    private val hands = HandControl(
        { call -> runOnUiThread { game?.js(call) } }, { call -> runOnUiThread { game?.world(call) } })

    override fun registerFeatures(): List<SpatialFeature> = listOf(VRFeature(this))

    override fun onCreate(savedInstanceState: Bundle?) {
        files = GameFiles(applicationContext)
        super.onCreate(savedInstanceState)
    }

    override fun registerPanels(): List<PanelRegistration> = listOf(
        ViewPanelRegistration(
            R.id.game_panel,
            { _, context -> GameView(context, files, this, hands::pointer).also { game = it } },
            { UIPanelSettings(shape = QuadShapeOptions(BOARD_W, BOARD_H), display = DpPerMeterDisplayOptions(800f)) },
        ),
        ViewPanelRegistration(
            R.id.dock_panel,
            { _, context -> DockView(context, this).also { dock = it } },
            { UIPanelSettings(shape = QuadShapeOptions(DOCK_W, DOCK_H), display = DpPerMeterDisplayOptions(1100f)) },
        ),
    )

    @OptIn(SpatialSDKExperimentalAPI::class)
    override fun onSceneReady() {
        super.onSceneReady()
        scene.setReferenceSpace(ReferenceSpace.LOCAL_FLOOR)
        scene.enablePassthrough(showRoom)
        // Quest 3 can hold high clocks all session. The GPU half of that is only granted while the room is hidden.
        spatial.setPerformanceLevel(PerformanceLevel.SUSTAINED_HIGH)
        scene.setPreferredDisplayRate(72f)
        board = Entity.create(Panel(R.id.game_panel), Transform(), Scale())
        tray = Entity.create(Panel(R.id.dock_panel), Transform(), Scale())
        diorama = Diorama(scene, systemManager.findSystem<SceneObjectSystem>(), models) { x0, y0, step, n ->
            runOnUiThread { game?.world("watch($x0,$y0,$step,$n)") }
        }.also { it.show(true) }
        recenter()
    }

    override fun size(w: Int, h: Int) = runOnUiThread { worldSize = w to h }
    override fun terrain(data: String, x0: Int, y0: Int, step: Int, n: Int) { diorama?.onTerrain(data, x0, y0, step, n) }
    override fun buildings(data: String, x0: Int, y0: Int, step: Int, n: Int) { diorama?.onBuildings(data, x0, y0, step, n) }
    override fun units(data: String, x0: Int, y0: Int, step: Int, n: Int) { diorama?.onUnits(data, x0, y0, step, n) }

    override fun effects(data: String, x0: Int, y0: Int, step: Int, n: Int) { diorama?.onEffects(data, x0, y0, step, n) }
    override fun model(key: String) = models.id(key)
    override fun palette(colors: IntArray) = models.palette(colors)
    override fun fps(value: Int) = runOnUiThread { dock?.fps(value) }

    override fun onSceneTick() {
        super.onSceneTick()
        // Head tracking needs a moment after launch before its pose can be trusted.
        if (++ticks == SETTLE_TICKS) recenter()
        val world = diorama?.takeIf { view == View.WORLD }
        hands.tick(boardPose, BOARD_W * size, BOARD_H * size, dock?.touched == true, world)
        worldSize?.let { (w, h) -> diorama?.worldSize(w, h) }
        world?.tick()
    }

    override fun onRecenter(isUserInitiated: Boolean) {
        super.onRecenter(isUserInitiated)
        recenter()
    }

    override fun recenter() {
        val head = scene.getViewerPose()
        val forward = head.forward().let { Vector3(it.x, 0f, it.z) }
            .let { if (it.length() < 0.01f) Vector3(0f, 0f, 1f) else it.normalize() }
        val offset = when (view) {
            View.WORLD -> forward * 1.2f + Vector3(0f, 0.02f, 0f)
            View.TABLE -> forward * 0.55f + Vector3(0f, -0.42f, 0f)
            View.WALL -> forward * 1.7f + Vector3(0f, -0.05f, 0f)
        }
        diorama?.place(Pose(head.t + forward * 0.6f + Vector3(0f, -0.52f, 0f), Quaternion.fromDirection(forward, Vector3(0f, 1f, 0f))))
        boardPose = Pose(head.t + offset, Quaternion.fromDirection(offset.normalize(), Vector3(0f, 1f, 0f)))
        layout()
    }

    private fun layout() {
        board?.setComponents(Transform(boardPose), Scale(Vector3(size)))
        val dockScale = if (view == View.WALL) 1.5f else 0.62f
        val gap = BOARD_H * size / 2 + DOCK_H * dockScale / 2 + 0.015f
        // Raised slightly towards the player so it never fights the board for depth.
        val at = boardPose.t - boardPose.up() * gap - boardPose.forward() * 0.02f
        tray?.setComponents(Transform(Pose(at, boardPose.q)), Scale(Vector3(dockScale)))
    }

    override fun zoom(notches: Int) {
        if (view == View.WORLD) diorama?.zoom(if (notches > 0) 1.25f else 0.8f)
        else game?.js("zoom($notches)")
    }

    override fun key(name: String, code: String, keyCode: Int) { game?.js("tap('$name','$code',$keyCode)") }

    override fun type(char: Char) {
        val quoted = if (char == '\'' || char == '\\') "\\$char" else "$char"
        game?.js("type('$quoted')")
    }

    override fun arm(what: String) { hands.armed = what }

    override fun speed(notches: Int) { game?.js("modWheel('Control','ControlLeft',17,$notches)") }

    override fun brush(notches: Int) { game?.js("modWheel('Alt','AltLeft',18,$notches)") }

    override fun toggleWalk(): String {
        if (!hands.walking && hands.armed != "possess") {
            hands.armed = "possess"
            return "Release"
        }
        if (hands.walking) key("g", "KeyG", 71)
        hands.armed = null
        hands.walking = false
        return "Possess"
    }

    override fun nextView(): String {
        view = View.entries[(view.ordinal + 1) % View.entries.size]
        size = when (view) { View.WORLD -> SCREEN_SCALE; View.TABLE -> TABLE_SCALE; View.WALL -> WALL_SCALE }
        diorama?.show(view == View.WORLD)
        recenter()
        return view.next
    }

    override fun resize(factor: Float) {
        size = (size * factor).coerceIn(0.35f, 2.5f)
        layout()
    }

    override fun toggleRoom(): String {
        showRoom = !showRoom
        scene.enablePassthrough(showRoom)
        return if (showRoom) "Hide room" else "Show room"
    }

    override fun cycleSharpness(): String {
        sharpness = (sharpness + 1) % SHARPNESS.size
        val (label, scale) = SHARPNESS[sharpness]
        game?.setScale(scale)
        return label
    }

    override fun credits() { game?.showCredits() }

    override fun onPause() { game?.pause(); super.onPause() }

    override fun onResume() { super.onResume(); game?.resume() }

    override fun onSpatialShutdown() { game?.close(); super.onSpatialShutdown() }

    private companion object {
        const val BOARD_W = 1.6f
        const val BOARD_H = 0.9f
        const val DOCK_W = 1.0f
        const val DOCK_H = 0.25f
        const val SCREEN_SCALE = 0.62f
        const val TABLE_SCALE = 0.6f
        const val WALL_SCALE = 1.4f
        const val SETTLE_TICKS = 45
        val SHARPNESS = listOf("Fast" to 0.75f, "Balanced" to 1f, "Sharp" to 1.5f)
    }
}
