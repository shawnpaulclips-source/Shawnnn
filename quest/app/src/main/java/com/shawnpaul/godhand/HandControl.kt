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
 */
class HandControl(private val send: (String) -> Unit) {
    private class Pointer(val kind: Touch, val u: Float, val v: Float)
    private enum class Mode { POINT, PAN, ZOOM }

    private val queue = ConcurrentLinkedQueue<Pointer>()
    private var mode = Mode.POINT
    private var pressed = false
    private var lastLeft = Vector3(0f)
    private var lastSpan = 0f
    private var stickTicks = 0

    fun pointer(kind: Touch, u: Float, v: Float) { queue.add(Pointer(kind, u, v)) }

    /** [size] is the board's size in metres as currently scaled. */
    fun tick(board: Pose, width: Float, height: Float, dockBusy: Boolean) {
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
        }
        if (next != mode) enter(next, leftAt, rightAt)

        when (mode) {
            Mode.POINT -> drain()
            Mode.PAN -> {
                queue.clear()
                val moved = leftAt!! - lastLeft
                lastLeft = leftAt
                send("panBy(${moved.dot(board.right()) / width * PAN_GAIN},${-moved.dot(board.up()) / height * PAN_GAIN})")
            }
            Mode.ZOOM -> {
                queue.clear()
                if (leftPinch && rightPinch && leftAt != null && rightAt != null) {
                    val span = leftAt.distanceTo(rightAt).coerceAtLeast(0.02f)
                    send("zoom(${ln(span / lastSpan) * ZOOM_GAIN})")
                    lastSpan = span
                }
            }
        }
        sticks(right)
    }

    private fun enter(next: Mode, leftAt: Vector3?, rightAt: Vector3?) {
        if (mode == Mode.PAN) send("panEnd()")
        pressed = false
        when (next) {
            Mode.POINT -> Unit
            Mode.PAN -> { lastLeft = leftAt!!; send("panStart()") }
            Mode.ZOOM -> { lastSpan = leftAt!!.distanceTo(rightAt!!).coerceAtLeast(0.02f); send("cancel()") }
        }
        mode = next
    }

    private fun drain() {
        var hover: Pointer? = null
        while (true) {
            val p = queue.poll() ?: break
            when (p.kind) {
                Touch.MOVE -> hover = p
                Touch.DOWN -> { hover = null; pressed = true; send("down(${p.u},${p.v})") }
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

    private fun sticks(right: Int) {
        val direction = when {
            right and ButtonBits.ButtonThumbRU != 0 -> 1
            right and ButtonBits.ButtonThumbRD != 0 -> -1
            else -> 0
        }
        if (direction == 0) { stickTicks = 0; return }
        if (stickTicks++ % STICK_REPEAT == 0) send("zoom($direction)")
    }

    private fun position(hand: Entity?): Vector3? = hand?.tryGetComponent<Transform>()?.transform?.t

    private companion object {
        const val PAN_GAIN = 1.4f
        const val ZOOM_GAIN = 7f
        const val STICK_REPEAT = 8
    }
}
