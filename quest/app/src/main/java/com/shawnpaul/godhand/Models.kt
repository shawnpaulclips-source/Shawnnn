package com.shawnpaul.godhand

import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.GZIPInputStream
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** One pose of a model: pixels bottom row first, 0 where empty. See tools/build_models.py for the codes. */
class Sprite(val w: Int, val h: Int, val anchorX: Float, val anchorY: Float, val pixels: ShortArray, val unit: Float = 1f) {
    fun at(x: Int, y: Int) = if (x in 0 until w && y in 0 until h) pixels[y * w + x].toInt() and 0xFFFF else 0

    /** Half resolution, each 2x2 block taking its most common pixel. */
    fun half(): Sprite {
        val nw = (w + 1) / 2; val nh = (h + 1) / 2
        val out = ShortArray(nw * nh) { k ->
            val x = k % nw * 2; val y = k / nw * 2
            val block = intArrayOf(at(x, y), at(x + 1, y), at(x, y + 1), at(x + 1, y + 1))
            val filled = block.filter { it != 0 }
            if (filled.size < 2) 0 else filled.maxBy { p -> filled.count { it == p } }.toShort()
        }
        if (out.all { it.toInt() == 0 }) return this
        return Sprite(nw, nh, anchorX / 2, anchorY / 2, out, unit * 2)
    }
}

/** Merged faces of a sculpted sprite, in pixels around its anchor. Each face is 12 corner floats plus axis and colour. */
class Sculpture(val corners: FloatArray, val normals: ByteArray, val colors: IntArray) {
    val faces get() = colors.size
}

enum class Shape { CREATURE, PLANT, BUILDING, BOAT }

/** Turns flat art into solid voxels: every pixel gets a depth from how wide the body is around it. */
object Sculptor {
    fun sculpt(s: Sprite, shape: Shape): Sculpture {
        val depth = depths(s, shape)
        fun d(x: Int, y: Int) = if (x in 0 until s.w && y in 0 until s.h) depth[y * s.w + x] else 0
        val corners = ArrayList<Float>(); val normals = ArrayList<Byte>(); val colors = ArrayList<Int>()
        fun face(normal: Int, color: Int, vararg c: Float) {
            for (k in 0 until 4) {
                corners.add((c[k * 3] - s.anchorX) * s.unit)
                corners.add((c[k * 3 + 1] - s.anchorY) * s.unit)
                corners.add(c[k * 3 + 2] * s.unit)
            }
            normals.add(normal.toByte()); colors.add(color)
        }
        // Front and back, merged along rows.
        for (y in 0 until s.h) {
            var x = 0
            while (x < s.w) {
                val c = s.at(x, y); val t = d(x, y)
                var e = x + 1
                if (c != 0) {
                    while (e < s.w && s.at(e, y) == c && d(e, y) == t) e++
                    val z = t / 2f; val a = x.toFloat(); val b = e.toFloat(); val lo = y.toFloat(); val hi = y + 1f
                    face(SOUTH, c, a, lo, -z, a, hi, -z, b, hi, -z, b, lo, -z)
                    face(NORTH, c, b, lo, z, b, hi, z, a, hi, z, a, lo, z)
                }
                x = e
            }
        }
        // Edges where a pixel stands deeper than its neighbour, merged along the edge.
        fun edges(normal: Int, dx: Int, dy: Int) {
            val upright = dx != 0
            for (line in 0 until if (upright) s.w else s.h) {
                val length = if (upright) s.h else s.w
                var p = 0
                while (p < length) {
                    fun px(q: Int) = if (upright) line else q
                    fun py(q: Int) = if (upright) q else line
                    val c = s.at(px(p), py(p)); val t = d(px(p), py(p)); val n = d(px(p) + dx, py(p) + dy)
                    var e = p + 1
                    if (c != 0 && n < t) {
                        while (e < length && s.at(px(e), py(e)) == c && d(px(e), py(e)) == t && d(px(e) + dx, py(e) + dy) == n) e++
                        val side = line + (if (dx + dy > 0) 1f else 0f); val a = p.toFloat(); val b = e.toFloat()
                        fun strip(z0: Float, z1: Float) =
                            if (upright) face(normal, c, side, a, z0, side, b, z0, side, b, z1, side, a, z1)
                            else face(normal, c, a, side, z0, a, side, z1, b, side, z1, b, side, z0)
                        if (n == 0) strip(-t / 2f, t / 2f) else { strip(-t / 2f, -n / 2f); strip(n / 2f, t / 2f) }
                    }
                    p = e
                }
            }
        }
        edges(EAST, 1, 0); edges(WEST, -1, 0); edges(UP, 0, 1); edges(DOWN, 0, -1)
        return Sculpture(corners.toFloatArray(), normals.toByteArray(), colors.toIntArray())
    }

    private fun depths(s: Sprite, shape: Shape): IntArray {
        val out = IntArray(s.w * s.h)
        for (y in 0 until s.h) for (x in 0 until s.w) {
            if (s.at(x, y) == 0) continue
            var l = x; while (s.at(l - 1, y) != 0) l--
            var r = x; while (s.at(r + 1, y) != 0) r++
            var b = y; while (s.at(x, b - 1) != 0) b--
            var t = y; while (s.at(x, t + 1) != 0) t++
            val row = (r - l + 1).toFloat(); val column = (t - b + 1).toFloat()
            val off = (x + 0.5f - (l + r + 1) / 2f) / (row / 2)
            val round = sqrt(max(0f, 1 - off * off))
            val deep = when (shape) {
                Shape.PLANT -> row * round
                Shape.CREATURE -> min(row, column) * 0.8f * round
                Shape.BOAT -> min(row, column) * 0.45f * round
                // Even steps keep walls flat where the outline wobbles by a pixel.
                Shape.BUILDING -> (row * 0.36f).roundToInt() * 2f
            }
            out[y * s.w + x] = max(1, deep.roundToInt())
        }
        return out
    }

    const val EAST = 0; const val WEST = 1; const val UP = 2; const val DOWN = 3; const val NORTH = 4; const val SOUTH = 5
}

/** The game's own art, looked up by the path the game uses and sculpted the first time each piece is seen. */
class Models(input: InputStream?) {
    private class Entry(val shape: Shape, val walk: Int, val frames: List<Sprite>) {
        val cut = arrayOfNulls<Sculpture>(frames.size * LEVELS)
    }

    private val ids = HashMap<String, Int>()
    private val entries = ArrayList<Entry>()
    private val palettes = ArrayList<IntArray>()
    val size get() = entries.size

    init { input?.use(::load) }

    private fun load(input: InputStream) {
        val b = ByteBuffer.wrap(GZIPInputStream(input).readBytes()).order(ByteOrder.LITTLE_ENDIAN)
        require(b.int == 0x314D4847) { "not a model file" }
        repeat(b.int) {
            val key = ByteArray(b.short.toInt()).also(b::get).decodeToString()
            val shape = Shape.entries[b.get().toInt()]
            val walk = b.get().toInt(); val swim = b.get().toInt()
            val frames = List(walk + swim) {
                val w = b.get().toInt() and 255; val h = b.get().toInt() and 255
                Sprite(w, h, b.float, b.float, ShortArray(w * h) { b.short })
            }
            ids[key] = entries.size
            entries.add(Entry(shape, walk, frames))
        }
    }

    /** Buildings may name a variant or a stage that has no art of its own, so nearby names are tried too. */
    fun id(key: String): Int = ids[key] ?: ids["${key}_0"] ?: ids[key.replace(Regex("\\d+$"), "0")] ?: -1

    @Synchronized fun palette(colors: IntArray): Int { palettes.add(colors); return palettes.size - 1 }

    @Synchronized private fun colors(id: Int) = palettes.getOrNull(id)

    fun sculpture(id: Int, stance: Int, beat: Int, level: Int): Sculpture {
        val e = entries[id]
        val swims = e.frames.size - e.walk
        val frame = when {
            stance == SWIM && swims > 0 -> e.walk + beat % swims
            stance == WALK -> beat % e.walk
            else -> 0
        }
        val slot = frame * LEVELS + level
        return e.cut[slot] ?: run {
            var s = e.frames[frame]
            repeat(level) { s = s.half() }
            Sculptor.sculpt(s, e.shape).also { e.cut[slot] = it }
        }
    }

    /** Resolves a pixel code to 0xBBGGRR with the owner's kingdom colours and the creature's own skin. */
    fun color(code: Int, kingdom: Int, skin: Int): Int = when {
        code and 0x8000 != 0 -> {
            fun up(v: Int) = (v and 31) * 255 / 31
            up(code shr 10) or (up(code shr 5) shl 8) or (up(code) shl 16)
        }
        code in 1..5 -> (colors(kingdom) ?: NEUTRAL)[min(code - 1, 4)]
        else -> (colors(skin) ?: HIDE)[(code - 6).coerceIn(0, 3)]
    }

    companion object {
        const val LEVELS = 3
        const val IDLE = 0; const val WALK = 1; const val SWIM = 2
        private val NEUTRAL = intArrayOf(0xB4C4D0, 0x9CACB8, 0x788894, 0x586470, 0x404A54)
        private val HIDE = intArrayOf(0x9CC4E8, 0x78A4D0, 0x5880AC, 0x3C5C80)
    }
}
