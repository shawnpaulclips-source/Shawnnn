package com.shawnpaul.godhand

import kotlin.math.max
import kotlin.math.min

/** Colours live in a 256x128 texture holding every RGB555 value, so a vertex picks its colour with a UV. */
object Palette {
    const val WIDTH = 256
    const val HEIGHT = 128
    fun argb(index: Int): Int {
        fun up(v: Int) = v * 255 / 31
        return (0xFF shl 24) or (up(index shr 10 and 31) shl 16) or (up(index shr 5 and 31) shl 8) or up(index and 31)
    }
    fun index(rgb: Int, shade: Float): Int {
        fun part(shift: Int) = ((rgb shr shift and 255) * shade * 31f / 255f + 0.5f).toInt().coerceIn(0, 31)
        return (part(0) shl 10) or (part(8) shl 5) or part(16)
    }
}

/** Growable triangle soup. Colours are 0xBBGGRR, as the game stores them. */
class MeshBuilder(val maxVertices: Int, val maxIndices: Int) {
    val positions = FloatArray(maxVertices * 3)
    val normals = FloatArray(maxVertices * 3)
    val uvs = FloatArray(maxVertices * 2)
    val indices = IntArray(maxIndices)
    var vertices = 0; private set
    var used = 0; private set

    fun clear() { vertices = 0; used = 0 }

    fun hasRoom(v: Int, i: Int) = vertices + v <= maxVertices && used + i <= maxIndices

    private fun vertex(x: Float, y: Float, z: Float, nx: Float, ny: Float, nz: Float, color: Int) {
        val p = vertices * 3
        positions[p] = x; positions[p + 1] = y; positions[p + 2] = z
        normals[p] = nx; normals[p + 1] = ny; normals[p + 2] = nz
        uvs[vertices * 2] = ((color and 255) + 0.5f) / Palette.WIDTH
        uvs[vertices * 2 + 1] = ((color shr 8) + 0.5f) / Palette.HEIGHT
        vertices++
    }

    private fun triangle(a: Int, b: Int, c: Int) {
        indices[used++] = a; indices[used++] = b; indices[used++] = c
    }

    fun top(x0: Float, x1: Float, y: Float, z0: Float, z1: Float, rgb: Int, shade: Float) {
        val c = Palette.index(rgb, shade); val v = vertices
        vertex(x0, y, z0, 0f, 1f, 0f, c); vertex(x0, y, z1, 0f, 1f, 0f, c)
        vertex(x1, y, z1, 0f, 1f, 0f, c); vertex(x1, y, z0, 0f, 1f, 0f, c)
        triangle(v, v + 1, v + 2); triangle(v, v + 2, v + 3)
    }

    fun wall(side: Side, x0: Float, x1: Float, y0: Float, y1: Float, z0: Float, z1: Float, rgb: Int, tint: Float = 1f) {
        val c = Palette.index(rgb, side.shade * tint); val v = vertices
        val (ax, az, bx, bz) = when (side) {
            Side.EAST -> Edge(x1, z0, x1, z1)
            Side.WEST -> Edge(x0, z1, x0, z0)
            Side.NORTH -> Edge(x1, z1, x0, z1)
            Side.SOUTH -> Edge(x0, z0, x1, z0)
        }
        val nx = side.dx.toFloat(); val nz = side.dz.toFloat()
        vertex(ax, y0, az, nx, 0f, nz, c); vertex(ax, y1, az, nx, 0f, nz, c)
        vertex(bx, y1, bz, nx, 0f, nz, c); vertex(bx, y0, bz, nx, 0f, nz, c)
        triangle(v, v + 1, v + 2); triangle(v, v + 2, v + 3)
    }

    fun box(x: Float, y: Float, z: Float, half: Float, height: Float, rgb: Int, lid: Boolean = true) {
        for (s in Side.entries) wall(s, x - half, x + half, y, y + height, z - half, z + half, rgb)
        if (lid) top(x - half, x + half, y + height, z - half, z + half, rgb, 1f)
    }

    fun pyramid(x: Float, y: Float, z: Float, half: Float, height: Float, rgb: Int) {
        for (s in Side.entries) {
            val c = Palette.index(rgb, min(1f, s.shade * 1.08f)); val v = vertices
            val (ax, az, bx, bz) = when (s) {
                Side.EAST -> Edge(x + half, z - half, x + half, z + half)
                Side.WEST -> Edge(x - half, z + half, x - half, z - half)
                Side.NORTH -> Edge(x + half, z + half, x - half, z + half)
                Side.SOUTH -> Edge(x - half, z - half, x + half, z - half)
            }
            val nx = s.dx * 0.8f; val nz = s.dz * 0.8f
            vertex(ax, y, az, nx, 0.6f, nz, c); vertex(x, y + height, z, nx, 0.6f, nz, c); vertex(bx, y, bz, nx, 0.6f, nz, c)
            triangle(v, v + 1, v + 2)
        }
    }

    /** A sculpted model standing at (x, y, z), turned so its front (-x) faces along (fx, fz). */
    fun model(m: Sculpture, x: Float, y: Float, z: Float, fx: Float, fz: Float, scale: Float, color: (Int) -> Int) {
        val c = -fx * scale; val s = -fz * scale
        for (f in 0 until m.faces) {
            val n = m.normals[f].toInt()
            var nx = 0f; var ny = 0f; var nz = 0f
            when (n) {
                Sculptor.UP -> ny = 1f
                Sculptor.DOWN -> ny = -1f
                Sculptor.EAST -> { nx = -fx; nz = -fz }
                Sculptor.WEST -> { nx = fx; nz = fz }
                Sculptor.NORTH -> { nx = fz; nz = -fx }
                else -> { nx = -fz; nz = fx }
            }
            // Same light as the terrain: from above, the south and a little from the east.
            val shade = 0.76f + 0.24f * ny.coerceAtLeast(0f) - 0.2f * (-ny).coerceAtLeast(0f) + 0.06f * nx - 0.15f * nz
            val c0 = Palette.index(color(m.colors[f]), shade); val v = vertices
            for (k in 0 until 4) {
                val o = f * 12 + k * 3
                val px = m.corners[o]; val pz = m.corners[o + 2]
                vertex(x + px * c - pz * s, y + m.corners[o + 1] * scale, z + px * s + pz * c, nx, ny, nz, c0)
            }
            triangle(v, v + 1, v + 2); triangle(v, v + 2, v + 3)
        }
    }

    private data class Edge(val ax: Float, val az: Float, val bx: Float, val bz: Float)
}

enum class Side(val dx: Int, val dz: Int, val shade: Float) {
    EAST(1, 0, 0.80f), WEST(-1, 0, 0.68f), NORTH(0, 1, 0.58f), SOUTH(0, -1, 0.88f)
}

/** One terrain sample. Mesh coordinates are tiles, relative to the region's centre, with north away from the player. */
class Terrain(val cells: ByteArray, val x0: Int, val y0: Int, val step: Int, val n: Int) {
    val centerX = x0 + n * step / 2f
    val centerY = y0 + n * step / 2f

    private fun byte(i: Int, j: Int, k: Int) = cells[(j * n + i) * 5 + k].toInt() and 255
    fun exists(i: Int, j: Int) = i in 0 until n && j in 0 until n && byte(i, j, 4) and 2 == 0
    fun rgb(i: Int, j: Int) = byte(i, j, 1) or (byte(i, j, 2) shl 8) or (byte(i, j, 3) shl 16)

    fun height(i: Int, j: Int): Float {
        if (!exists(i, j)) return BASE
        if (byte(i, j, 4) and 1 != 0) return 0f
        return 0.7f + max(0, byte(i, j, 0) - 90) * RELIEF
    }

    fun liquid(i: Int, j: Int) = exists(i, j) && byte(i, j, 4) and 1 != 0
    fun burning(i: Int, j: Int) = exists(i, j) && byte(i, j, 4) and 4 != 0

    /** Ground height under a world position in tiles. */
    fun ground(x: Float, y: Float): Float = height(cell(x, x0), cell(y, y0))
    fun color(x: Float, y: Float): Int? {
        val i = cell(x, x0); val j = cell(y, y0)
        return if (exists(i, j)) rgb(i, j) else null
    }
    private fun cell(v: Float, origin: Int) = Math.floorDiv(kotlin.math.floor(v).toInt() - origin, step)

    companion object {
        const val BASE = -4f
        const val RELIEF = 0.075f
    }
}

object DioramaMesher {
    const val CHUNK = 40
    const val CHUNK_VERTICES = 4 * (CHUNK * CHUNK + 2 * CHUNK * CHUNK + 2 * CHUNK)
    const val CHUNK_INDICES = CHUNK_VERTICES / 4 * 6

    fun terrain(t: Terrain, chunkX: Int, chunkY: Int, out: MeshBuilder) {
        out.clear()
        val half = t.n * t.step / 2f
        for (j in chunkY * CHUNK until min(t.n, (chunkY + 1) * CHUNK)) {
            val end = min(t.n, (chunkX + 1) * CHUNK)
            var covered = -1
            for (i in chunkX * CHUNK until min(t.n, (chunkX + 1) * CHUNK)) {
                if (!t.exists(i, j)) continue
                val y = t.height(i, j); val rgb = t.rgb(i, j)
                val x0 = i * t.step - half; val x1 = x0 + t.step
                val z0 = j * t.step - half; val z1 = z0 + t.step
                if (t.liquid(i, j)) {
                    // Open water is most of a map, so each row of one colour is a single quad.
                    if (i > covered) {
                        covered = i
                        while (covered + 1 < end && t.liquid(covered + 1, j) && t.rgb(covered + 1, j) == rgb) covered++
                        out.top(x0, x0 + (covered - i + 1) * t.step, y, z0, z1, rgb, 0.98f)
                    }
                } else out.top(x0, x1, y, z0, z1, rgb, 0.96f + (noise(i, j) and 3) * 0.0133f)
                for (s in Side.entries) {
                    val below = t.height(i + s.dx, j + s.dz)
                    if (below < y) out.wall(s, x0, x1, below, y, z0, z1, rgb, 0.92f)
                }
            }
        }
    }

    /**
     * Draws [things], each [ITEM] floats as produced by world.js: x, y, lift, model, facing x, facing y, scale, stance,
     * kingdom palette, skin palette, kind. Everything is at the size the game gives it. Detail drops only when a view
     * holds more than the mesh can, starting from [level].
     */
    fun things(t: Terrain, things: FloatArray, models: Models, beat: Int, level: Int, out: MeshBuilder) {
        out.clear()
        val count = things.size / ITEM
        var detail = level
        while (detail < Models.LEVELS - 1) {
            var faces = 0
            for (k in 0 until count) faces += art(things, k, models, beat, detail)?.faces ?: 9
            if (faces * 4 <= out.maxVertices) break
            detail++
        }
        for (k in 0 until count) {
            val o = k * ITEM
            val wx = things[o]; val wy = things[o + 1]
            val ground = t.color(wx, wy) ?: continue
            val x = wx - t.centerX; val z = wy - t.centerY; val y = t.ground(wx, wy) + things[o + 2]
            val m = art(things, k, models, beat, detail)
            if (m != null) {
                if (!out.hasRoom(m.faces * 4, m.faces * 6)) continue
                val kingdom = things[o + 8].toInt(); val skin = things[o + 9].toInt()
                out.model(m, x, y, z, things[o + 4], things[o + 5], things[o + 6]) { models.color(it, kingdom, skin) }
                continue
            }
            if (!out.hasRoom(40, 60)) return
            when (things[o + 10].toInt()) {
                UNIT -> { out.box(x, y, z, 0.25f, 0.6f, FUR); out.box(x, y + 0.6f, z, 0.2f, 0.35f, SKIN) }
                1 -> { out.box(x, y, z, 0.3f, 2f, TRUNK, lid = false); out.pyramid(x, y + 1.4f, z, 1.6f, 3.6f, mix(ground, LEAF)) }
                2, 5, 6 -> out.pyramid(x, y, z, 0.5f, 0.9f, mix(ground, SPROUT))
                11 -> { out.box(x, y, z, 1.6f, 2f, PLASTER, lid = false); out.pyramid(x, y + 2f, z, 2f, 1.8f, THATCH) }
                else -> out.box(x, y, z, 0.6f, 0.7f, STONE)
            }
        }
    }

    private fun art(things: FloatArray, k: Int, models: Models, beat: Int, level: Int): Sculpture? {
        val id = things[k * ITEM + 3].toInt()
        return if (id < 0 || id >= models.size) null else models.sculpture(id, things[k * ITEM + 7].toInt(), beat + k, level)
    }

    /** Fire on burning tiles, then drops, projectiles and blasts. [beat] makes flames flicker. */
    fun effects(t: Terrain, things: FloatArray, beat: Int, out: MeshBuilder) {
        out.clear()
        val half = t.n * t.step / 2f
        for (j in 0 until t.n) for (i in 0 until t.n) {
            if (!t.burning(i, j)) continue
            if (!out.hasRoom(24, 24)) return
            val x = (i + 0.5f) * t.step - half; val z = (j + 0.5f) * t.step - half
            val lick = 0.75f + (noise(i + beat * 7, j - beat * 3) and 7) * 0.08f
            out.pyramid(x, t.height(i, j), z, 0.42f * t.step, 0.9f * lick, FLAME)
            out.pyramid(x, t.height(i, j) + 0.1f, z, 0.22f * t.step, 1.2f * lick, CORE)
        }
        for (k in 0 until things.size / 6) {
            if (!out.hasRoom(40, 60)) return
            val x = things[k * 6] - t.centerX; val z = things[k * 6 + 1] - t.centerY
            val y = max(0f, t.ground(things[k * 6], things[k * 6 + 1])) + things[k * 6 + 2]
            val color = things[k * 6 + 5].toInt()
            when (things[k * 6 + 3].toInt()) {
                201 -> out.box(x, y, z, 0.15f, 0.3f, color)
                202 -> out.box(x, y + 0.4f, z, 0.1f, 0.2f, color)
                203 -> {
                    val s = 0.8f + 1.6f * things[k * 6 + 4]
                    out.box(x, y, z, 0.7f * s, 0.8f * s, color)
                    out.pyramid(x, y, z, s, 1.7f * s, CORE)
                }
            }
        }
    }

    fun cursor(out: MeshBuilder) {
        out.clear()
        for (s in 0 until 4) {
            val dx = if (s < 2) -0.8f else 0.8f; val dz = if (s % 2 == 0) -0.8f else 0.8f
            out.box(dx, 0f, dz, 0.14f, 1.6f, EMBER)
        }
    }

    private fun noise(x: Int, y: Int): Int {
        val h = (x * 374761393 + y * 668265263).let { (it xor (it ushr 13)) * 1274126177 }
        return h xor (h ushr 16)
    }

    private fun mix(a: Int, b: Int): Int {
        fun part(s: Int) = ((a shr s and 255) + 2 * (b shr s and 255)) / 3
        return part(0) or (part(8) shl 8) or (part(16) shl 16)
    }

    const val UNIT = 100
    const val ITEM = 11
    private fun bgr(rgb: Int) = (rgb and 0xFF00) or (rgb shr 16) or ((rgb and 255) shl 16)
    private val TRUNK = bgr(0x6B4A2E)
    private val LEAF = bgr(0x2F6B2C)
    private val SPROUT = bgr(0x8FBF3F)
    private val STONE = bgr(0x8C8A86)
    private val PLASTER = bgr(0xD9C7A0)
    private val THATCH = bgr(0xA8763E)
    private val FUR = bgr(0x9C6B45)
    private val SKIN = bgr(0xE8B98C)
    private val FLAME = bgr(0xF0641E)
    private val CORE = bgr(0xFFD84A)
    private val EMBER = bgr(0xE5813B)
}
