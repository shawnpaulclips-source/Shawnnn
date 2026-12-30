package com.shawnpaul.godhand

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DioramaMesherTest {
    private fun terrain(n: Int, cell: (Int, Int) -> IntArray) =
        Terrain(ByteArray(n * n * 5) { k -> cell(k / 5 % n, k / 5 / n)[k % 5].toByte() }, 0, 0, 1, n)

    @Test fun worstCaseChunkFitsItsBuffer() {
        val n = DioramaMesher.CHUNK
        val spikes = terrain(n) { i, j -> intArrayOf(if ((i + j) % 2 == 0) 255 else 90, 9, 9, 9, 0) }
        val out = MeshBuilder(DioramaMesher.CHUNK_VERTICES, DioramaMesher.CHUNK_INDICES)
        DioramaMesher.terrain(spikes, 0, 0, out)
        assertTrue(out.vertices in 1..out.maxVertices)
        assertTrue((0 until out.used).all { out.indices[it] < out.vertices })
    }

    @Test fun flatLandIsOnlyTopsAndRim() {
        val out = MeshBuilder(DioramaMesher.CHUNK_VERTICES, DioramaMesher.CHUNK_INDICES)
        DioramaMesher.terrain(terrain(8) { _, _ -> intArrayOf(100, 1, 2, 3, 0) }, 0, 0, out)
        assertEquals((64 + 32) * 4, out.vertices)
    }

    @Test fun groundLookupMatchesTiles() {
        val t = terrain(4) { i, j -> intArrayOf(if (i == 2 && j == 1) 190 else 90, 0, 0, 0, if (i == 0) 1 else 0) }
        assertEquals(0.7f + 100 * Terrain.RELIEF, t.ground(2.9f, 1.1f), 1e-4f)
        assertEquals(0f, t.ground(0.5f, 3f), 1e-4f)
        assertEquals(Terrain.BASE, t.ground(-0.1f, 0f), 1e-4f)
    }

    @Test fun thingsStopAtCapacity() {
        val t = terrain(8) { _, _ -> intArrayOf(100, 1, 2, 3, 0) }
        val out = MeshBuilder(100, 150)
        val tree = floatArrayOf(4f, 4f, 0f, -1f, -1f, 0f, 0.25f, 0f, -1f, -1f, 1f)
        DioramaMesher.things(t, FloatArray(DioramaMesher.ITEM * 50) { tree[it % DioramaMesher.ITEM] }, Models(null), 0, 0, out)
        assertTrue(out.vertices in 1..100)
    }

    private fun sprite(w: Int, h: Int, fill: (Int, Int) -> Int) =
        Sprite(w, h, w / 2f, 0f, ShortArray(w * h) { fill(it % w, it / w).toShort() })

    @Test fun singlePixelBecomesOneCube() {
        val cube = Sculptor.sculpt(sprite(1, 1) { _, _ -> 0x8001 }, Shape.CREATURE)
        assertEquals(6, cube.faces)
        assertEquals(1f, cube.corners.filterIndexed { i, _ -> i % 3 == 1 }.max(), 1e-4f)
    }

    /** Every edge of a closed solid is matched by faces whose signed areas cancel out in all three axes. */
    @Test fun sculpturesAreClosed() {
        for (shape in Shape.entries) {
            val m = Sculptor.sculpt(sprite(9, 7) { x, y -> if ((x * 7 + y * 5) % 6 == 0) 0 else 0x8000 + (x + y) % 3 }, shape)
            val area = FloatArray(6)
            for (f in 0 until m.faces) {
                fun c(k: Int, a: Int) = m.corners[f * 12 + k * 3 + a]
                val u = FloatArray(3) { c(1, it) - c(0, it) }; val v = FloatArray(3) { c(3, it) - c(0, it) }
                area[m.normals[f].toInt()] += kotlin.math.abs(u[1] * v[2] - u[2] * v[1]) +
                    kotlin.math.abs(u[2] * v[0] - u[0] * v[2]) + kotlin.math.abs(u[0] * v[1] - u[1] * v[0])
            }
            for (pair in 0..2) assertEquals("$shape", area[pair * 2], area[pair * 2 + 1], 1e-2f)
        }
    }

    @Test fun modelsKeepTheirSizeAtEveryDetailAndFaceForward() {
        val fox = sprite(12, 8) { x, _ -> if (x < 4) 0x8001 else 0x8002 }
        for (s in listOf(fox, fox.half(), fox.half().half())) {
            val out = MeshBuilder(4000, 6000)
            out.model(Sculptor.sculpt(s, Shape.CREATURE), 0f, 0f, 0f, 0f, 1f, 0.1f) { it }
            val ys = (0 until out.vertices).map { out.positions[it * 3 + 1] }; val zs = (0 until out.vertices).map { out.positions[it * 3 + 2] }
            assertEquals(0.8f, ys.max() - ys.min(), 0.01f)
            assertEquals(1.2f, zs.max() - zs.min(), 0.01f)
        }
    }

    @Test fun onlyBurningTilesGetFlames() {
        val t = terrain(8) { i, j -> intArrayOf(100, 1, 2, 3, if (i == 3 && j == 4) 4 else 0) }
        val out = MeshBuilder(400, 600)
        DioramaMesher.effects(t, floatArrayOf(), 0, out)
        assertEquals(24, out.vertices)
        assertEquals(-0.5f, out.positions[3], 1e-4f)
        assertEquals(0.5f, out.positions[5], 1e-4f)
    }

    @Test fun fullyBurningRegionStopsAtCapacity() {
        val out = MeshBuilder(1000, 1500)
        DioramaMesher.effects(terrain(40) { _, _ -> intArrayOf(100, 1, 2, 3, 4) }, floatArrayOf(), 3, out)
        assertTrue(out.vertices in 1..1000)
    }

    /** Writes real meshes for viewing when GODHAND_PREVIEW names a folder of captured world data. */
    @Test fun preview() {
        val dir = System.getenv("GODHAND_PREVIEW")?.let(::File) ?: return
        val models = Models(File("src/main/assets/game/models.bin").inputStream())
        File(dir, "palettes").readLines().filter { it.isNotBlank() }
            .forEach { l -> models.palette(l.split(',').map { it.toInt() }.toIntArray()) }
        for (name in listOf("full", "near")) {
            val (x, y, step, n) = File(dir, "$name.meta").readText().trim().split(" ").map { it.toInt() }
            val t = Terrain(File(dir, "$name.terrain").readBytes(), x, y, step, n)
            val out = java.io.DataOutputStream(File(dir, "$name.mesh").outputStream().buffered())
            fun add(label: String, m: MeshBuilder) {
                for (k in 0 until m.used) {
                    val v = m.indices[k]
                    val px = (m.uvs[v * 2] * Palette.WIDTH).toInt() + (m.uvs[v * 2 + 1] * Palette.HEIGHT).toInt() * Palette.WIDTH
                    val f = floatArrayOf(m.positions[v * 3], m.positions[v * 3 + 1], m.positions[v * 3 + 2], (Palette.argb(px) and 0xFFFFFF).toFloat())
                    f.forEach { out.writeInt(Integer.reverseBytes(it.toRawBits())) }
                }
                if (label.isNotEmpty()) println("$name $label triangles ${m.used / 3} of ${m.maxIndices / 3}")
            }
            val chunk = MeshBuilder(DioramaMesher.CHUNK_VERTICES, DioramaMesher.CHUNK_INDICES)
            var ground = 0
            for (cy in 0..5) for (cx in 0..5) { DioramaMesher.terrain(t, cx, cy, chunk); ground += chunk.used / 3; add("", chunk) }
            println("$name ground triangles $ground")
            for (kind in listOf("b", "u", "e")) {
                val raw = ByteBuffer.wrap(File(dir, "$name.$kind").readBytes()).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
                val items = FloatArray(raw.remaining()).also(raw::get)
                val m = MeshBuilder(960_000, 1_440_000)
                val at = System.nanoTime()
                if (kind == "e") DioramaMesher.effects(t, items, 0, m) else DioramaMesher.things(t, items, models, 0, if (step > 1) 1 else 0, m)
                println("$name $kind ms ${(System.nanoTime() - at) / 1_000_000}")
                add(kind, m)
            }
            out.close()
        }
    }
}
