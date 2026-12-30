package com.shawnpaul.godhand

import com.meta.spatial.core.Entity
import com.meta.spatial.core.Pose
import com.meta.spatial.core.Query
import com.meta.spatial.core.Vector3
import com.meta.spatial.runtime.ButtonBits
import com.meta.spatial.toolkit.AvatarBody
import com.meta.spatial.toolkit.Controller
import com.meta.spatial.toolkit.Transform
import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.ln

/**
 * Turns both hands into the game's mouse.
 * Right hand (or any fingertip on the board): aim, pinch to use the held power, hold to keep painting.
 * Left pinch and move: drag the world. Both hands pinched: pull apart to zoom in, together to zoom out.
 * With the 3D world out, the same gestures act on it, twisting both hands turns it, and a right pinch over it
 * uses the held power on the marked tile.
 */
class HandControl(private val send: (String) -> Unit, private val world: (String) -> Unit) {
    private class Pointer(val kind: Touch, val u: Float, val v: Float)
    private enum class Mode { POINT, PAN, ZOOM }

    private val queue = ConcurrentLinkedQueue<Pointer>()
    private var mode = Mode.POINT
    private var pressed = false
    private var lastLeft = Vector3(0f)
    private var lastSpan = 0f
    private var stickTicks = 0
    private var lastAngle = 0f
    private var boardIdle = 0
    private var painting = false
    private var pinchedElsewhere = false
    private var lastTile: Pair<Int, Int>? = null
    private var altHeld = false
    private var walkFrom = Vector3(0f)

    /** While set, the left hand steers a possessed creature instead of moving the world. */
    var walking = false
        set(value) { field = value; send("walk(0,0)") }

    /** "inspect", "follow" or "possess": what the next right pinch does to the creature it points at. */
    var armed: String? = null

    private fun takeArmed(): String? = armed?.also {
        armed = null
        if (it == "possess") walking = true
    }

    fun pointer(kind: Touch, u: Float, v: Float) { queue.add(Pointer(kind, u, v)) }

    /** [size] is the board's size in metres as currently scaled. */
    fun tick(board: Pose, width: Float, height: Float, dockBusy: Boolean, diorama: Diorama?) {
        val body = Query.where { has(AvatarBody.id) }.eval()
            .mapNotNull { it.tryGetComponent<AvatarBody>() }.firstOrNull { it.isPlayerControlled }
        val left = body?.leftHand?.tryGetComponent<Controller>()?.takeIf { it.isActive }?.buttonState ?: 0
        val right = body?.rightHand?.tryGetComponent<Controller>()?.takeIf { it.isActive }?.buttonState ?: 0
        val leftPinch = !dockBusy && left and (ButtonBits.ButtonX or ButtonBits.ButtonTriggerL) != 0
        val rightPinch = !dockBusy && right and (ButtonBits.ButtonA or ButtonBits.ButtonTriggerR) != 0
        val leftAt = position(body?.leftHand)
        val rightAt = position(body?.rightHand)

        // Once zooming, stay out of pointing until both hands let go, or releasing one hand would fire a power.
        val next = when {
            leftPinch && rightPinch && leftAt != null && rightAt != null -> Mode.ZOOM
            mode == Mode.ZOOM && (leftPinch || rightPinch) -> Mode.ZOOM
            leftPinch && leftAt != null -> Mode.PAN
            else -> Mode.POINT
        }.let { if (walking) Mode.POINT else it }
        if (next != mode) enter(next, leftAt, rightAt, diorama != null)
        if (queue.isEmpty()) boardIdle++ else boardIdle = 0
        diorama?.ignoredHand = body?.leftHand
        if (diorama != null) point(diorama, rightAt, rightPinch)

        if (walking) walk(board, leftPinch, leftAt, left)
        val alt = right and (ButtonBits.ButtonB or ButtonBits.ButtonSqueezeR) != 0
        if (alt && !altHeld) lastTile?.takeIf { diorama != null }?.let { world("pick(${it.first},${it.second},'inspect')") } ?: send("alt()")
        altHeld = alt

        when (mode) {
            Mode.POINT -> drain()
            Mode.PAN -> {
                queue.clear()
                val moved = leftAt!! - lastLeft
                lastLeft = leftAt
                if (diorama != null) diorama.grab(moved)
                else send("panBy(${moved.dot(board.right()) / width * PAN_GAIN},${-moved.dot(board.up()) / height * PAN_GAIN})")
            }
            Mode.ZOOM -> {
                queue.clear()
                if (leftPinch && rightPinch && leftAt != null && rightAt != null) {
                    val span = leftAt.distanceTo(rightAt).coerceAtLeast(0.02f)
                    val angle = heading(leftAt, rightAt)
                    if (diorama != null) {
                        diorama.zoom(span / lastSpan)
                        diorama.turn(Math.IEEEremainder((angle - lastAngle).toDouble(), 360.0).toFloat())
                    } else send("zoom(${ln(span / lastSpan) * ZOOM_GAIN})")
                    lastSpan = span
                    lastAngle = angle
                }
            }
        }
        sticks(right, diorama)
    }

    private fun point(diorama: Diorama, rightAt: Vector3?, pinch: Boolean) {
        if (mode != Mode.POINT) { stopPainting(); diorama.mark(null); return }
        if (!pinch) pinchedElsewhere = false
        val onBoard = boardIdle < BOARD_IDLE_TICKS && !painting
        val tile = if (onBoard) null else diorama.target(rightAt, allowReach = true)
        diorama.mark(tile)
        // A pinch that starts on the game board or in empty air never spills onto the world when the hand moves.
        if (pinch && !painting && (tile == null || pressed)) pinchedElsewhere = true
        if (!pinch) stopPainting()
        else if (tile != null && !pinchedElsewhere && (!painting || tile != lastTile)) {
            takeArmed()?.let {
                pinchedElsewhere = true
                world("pick(${tile.first},${tile.second},'$it')")
                return
            }
            painting = true
            world("press(${tile.first},${tile.second})")
        }
        if (!pinch && tile != null && tile != lastTile) world("hover(${tile.first},${tile.second})")
        lastTile = tile
    }

    private fun walk(board: Pose, pinch: Boolean, at: Vector3?, buttons: Int) {
        if (!pinch || at == null) walkFrom = at ?: walkFrom
        val pull = if (pinch && at != null) at - walkFrom else Vector3(0f)
        val flat = Vector3(board.forward().x, 0f, board.forward().z).normalize()
        fun stick(plus: Int, minus: Int) = (if (buttons and plus != 0) 1f else 0f) - (if (buttons and minus != 0) 1f else 0f)
        val dx = pull.dot(board.right()) / WALK_REACH + stick(ButtonBits.ButtonThumbLR, ButtonBits.ButtonThumbLL)
        val dy = (pull.dot(flat) + pull.y) / WALK_REACH + stick(ButtonBits.ButtonThumbLU, ButtonBits.ButtonThumbLD)
        send("walk($dx,$dy)")
    }

    private fun stopPainting() {
        if (painting) world("release()")
        painting = false
    }

    private fun heading(a: Vector3, b: Vector3) =
        Math.toDegrees(kotlin.math.atan2(b.x - a.x, b.z - a.z).toDouble()).toFloat()

    private fun enter(next: Mode, leftAt: Vector3?, rightAt: Vector3?, inWorld: Boolean) {
        if (mode == Mode.PAN && !inWorld) send("panEnd()")
        pressed = false
        when (next) {
            Mode.POINT -> Unit
            Mode.PAN -> { lastLeft = leftAt!!; send(if (inWorld) "cancel()" else "panStart()") }
            Mode.ZOOM -> {
                lastSpan = leftAt!!.distanceTo(rightAt!!).coerceAtLeast(0.02f)
                lastAngle = heading(leftAt, rightAt)
                send("cancel()")
            }
        }
        mode = next
    }

    private fun drain() {
        var hover: Pointer? = null
        while (true) {
            val p = queue.poll() ?: break
            when (p.kind) {
                Touch.MOVE -> hover = p
                Touch.DOWN -> {
                    hover = null
                    val pick = takeArmed()
                    if (pick != null) send("pick(${p.u},${p.v},'$pick')")
                    else { pressed = true; send("down(${p.u},${p.v})") }
                }
                Touch.UP -> {
                    hover?.let { send("move(${it.u},${it.v})") }
                    hover = null
                    if (pressed) send("up()")
                    pressed = false
                }
            }
        }
        hover?.let { send("move(${it.u},${it.v})") }
    }

    private fun sticks(right: Int, diorama: Diorama?) {
        val direction = when {
            right and ButtonBits.ButtonThumbRU != 0 -> 1
            right and ButtonBits.ButtonThumbRD != 0 -> -1
            else -> 0
        }
        if (direction == 0) { stickTicks = 0; return }
        if (diorama != null) diorama.zoom(1f + direction * 0.02f)
        else if (stickTicks++ % STICK_REPEAT == 0) send("zoom($direction)")
    }

    private fun position(hand: Entity?): Vector3? = hand?.tryGetComponent<Transform>()?.transform?.t

    private companion object {
        const val PAN_GAIN = 1.4f
        const val ZOOM_GAIN = 7f
        const val WALK_REACH = 0.08f
        const val STICK_REPEAT = 8
        const val BOARD_IDLE_TICKS = 6
    }
}
