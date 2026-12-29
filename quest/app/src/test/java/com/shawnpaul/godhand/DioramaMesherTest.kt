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
        DioramaMesher.things(t, FloatArray(6 * 50) { k -> floatArrayOf(4f, 4f, 0f, 1f, 1f, 0f)[k % 6] }, out)
        assertTrue(out.vertices in 1..100)
    }

    /** Writes real meshes for viewing when GODHAND_PREVIEW names a folder of captured world data. */
    @Test fun preview() {
        val dir = System.getenv("GODHAND_PREVIEW")?.let(::File) ?: return
        for (name in listOf("far", "near")) {
            val (x, y, step, n) = File(dir, "$name.meta").readText().trim().split(" ").map { it.toInt() }
            val t = Terrain(File(dir, "$name.terrain").readBytes(), x, y, step, n)
            val all = ArrayList<Float>()
            fun add(m: MeshBuilder) {
                for (k in 0 until m.used) {
                    val v = m.indices[k]
                    for (c in 0..2) all.add(m.positions[v * 3 + c])
                    val px = (m.uvs[v * 2] * Palette.WIDTH).toInt() + (m.uvs[v * 2 + 1] * Palette.HEIGHT).toInt() * Palette.WIDTH
                    all.add((Palette.argb(px) and 0xFFFFFF).toFloat())
                }
            }
            val chunk = MeshBuilder(DioramaMesher.CHUNK_VERTICES, DioramaMesher.CHUNK_INDICES)
            for (cy in 0..3) for (cx in 0..3) { DioramaMesher.terrain(t, cx, cy, chunk); add(chunk) }
            for (kind in listOf("b", "u")) {
                val raw = ByteBuffer.wrap(File(dir, "$name.$kind").readBytes()).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
                val m = MeshBuilder(170_000, 255_000)
                DioramaMesher.things(t, FloatArray(raw.remaining()).also(raw::get), m); add(m)
            }
            val buf = ByteBuffer.allocate(all.size * 4).order(ByteOrder.LITTLE_ENDIAN)
            all.forEach(buf::putFloat)
            File(dir, "$name.mesh").writeBytes(buf.array())
            println("$name triangles ${all.size / 12}")
        }
    }
}
