package com.shawnpaul.godhand

import android.graphics.Bitmap
import android.util.Base64
import com.meta.spatial.core.Entity
import com.meta.spatial.core.Pose
import com.meta.spatial.core.Quaternion
import com.meta.spatial.core.Vector2
import com.meta.spatial.core.Vector3
import com.meta.spatial.runtime.AlphaMode
import com.meta.spatial.runtime.HitInfo
import com.meta.spatial.runtime.InputListener
import com.meta.spatial.runtime.MaterialSidedness
import com.meta.spatial.runtime.Scene
import com.meta.spatial.runtime.SceneMaterial
import com.meta.spatial.runtime.SceneMesh
import com.meta.spatial.runtime.SceneObject
import com.meta.spatial.runtime.SceneTexture
import com.meta.spatial.runtime.TriangleMesh
import com.meta.spatial.toolkit.Hittable
import com.meta.spatial.toolkit.MeshCollision
import com.meta.spatial.toolkit.Scale
import com.meta.spatial.toolkit.SceneObjectSystem
import com.meta.spatial.toolkit.Transform
import com.meta.spatial.toolkit.Visible
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.ceil

/** The living 3D world on the table. Mesh building happens on the caller's thread; [tick] uploads on the scene thread. */
class Diorama(
    private val scene: Scene,
    private val objects: SceneObjectSystem,
    private val models: Models,
    private val watch: (x0: Int, y0: Int, step: Int, n: Int) -> Unit,
) {
    private inner class Live(name: String, vertices: Int, indices: Int, material: SceneMaterial) {
        private val capacity = indices
        private val triangles = TriangleMesh(vertices, indices, intArrayOf(0, indices), arrayOf(material))
        val entity: Entity = Entity.create(Transform(), Scale(), Visible(false))
        private val mesh: SceneMesh
        var centerX = 0f
        var centerY = 0f

        init {
            write(Built(FloatArray(9), FloatArray(9), FloatArray(6), IntArray(3), 0f, 0f))
            mesh = SceneMesh.fromTriangleMesh(triangles, false)
            val shown = SceneObject(scene, mesh, name, entity)
            shown.shouldFrustumCull(false)
            objects.addSceneObject(entity, CompletableFuture.completedFuture(shown))
        }

        private fun write(b: Built) {
            triangles.updateGeometry(0, b.positions, b.normals, b.uvs, IntArray(b.positions.size / 3) { -1 })
            triangles.updatePrimitives(0, b.indices.copyOf(capacity))
        }

        fun update(b: Built) {
            write(b)
            mesh.updateWithTriangleMesh(triangles, false)
            centerX = b.centerX
            centerY = b.centerY
        }
    }

    private class Built(
        val positions: FloatArray, val normals: FloatArray, val uvs: FloatArray, val indices: IntArray,
        val centerX: Float, val centerY: Float,
    )

    private val material = SceneMaterial(
        SceneTexture(Bitmap.createBitmap(
            IntArray(Palette.WIDTH * Palette.HEIGHT, Palette::argb), Palette.WIDTH, Palette.HEIGHT, Bitmap.Config.ARGB_8888)),
        AlphaMode.OPAQUE, SceneMaterial.TEXTURED_UNLIT_SHADER,
    ).apply { setUnlit(true); setSidedness(MaterialSidedness.DOUBLE_SIDED) }

    private val chunks = List(CHUNKS * CHUNKS) {
        Live("chunk$it", DioramaMesher.CHUNK_VERTICES, DioramaMesher.CHUNK_INDICES, material)
    }
    // Split into plots so one growing tree doesn't resend a whole forest.
    private val plants = List(PLOTS * PLOTS) { Live("plot$it", PLOT_VERTICES, PLOT_VERTICES * 3 / 2, material) }
    private val units = Live("units", UNIT_VERTICES, UNIT_VERTICES * 3 / 2, material)
    private val effects = Live("effects", EFFECT_VERTICES, EFFECT_VERTICES * 3 / 2, material)
    private val cursor = Live("cursor", 128, 192, material)
    private val all = chunks + plants + units + effects
    private val catcher: Entity = Entity.create(
        Transform(), Scale(), Visible(false), Hittable(MeshCollision.LineTest_IgnoreVisible))

    private val chunkBuilder = MeshBuilder(DioramaMesher.CHUNK_VERTICES, DioramaMesher.CHUNK_INDICES)
    private val thingBuilder = MeshBuilder(PLOT_VERTICES, PLOT_VERTICES * 3 / 2)
    private val plotHashes = IntArray(PLOTS * PLOTS)
    // Each builder matches its mesh: a bigger one could overrun the mesh it feeds.
    private val unitBuilder = MeshBuilder(UNIT_VERTICES, UNIT_VERTICES * 3 / 2)
    private val effectBuilder = MeshBuilder(EFFECT_VERTICES, EFFECT_VERTICES * 3 / 2)
    private val uploads = ConcurrentLinkedQueue<Pair<Live, Built>>()
    private val chunkHashes = IntArray(CHUNKS * CHUNKS)
    @Volatile private var terrain: Terrain? = null
    @Volatile private var rebuild = true

    private var pose = Pose()
    private var yaw = 0f
    private var shown = false
    private var worldW = 0
    private var worldH = 0
    private var centerX = 0f
    private var centerY = 0f
    private var extent = 0f
    private var asked = Triple(-1, -1, -1)
    @Volatile private var tick = 0
    private var askedAt = 0
    private var hit: Vector3? = null
    private var hitAt = -100
    var ignoredHand: Entity? = null

    init {
        cursor.update(DioramaMesher.cursor(chunkBuilder).let { chunkBuilder.built(0f, 0f) })
        val box = SceneMesh.box(Vector3(-SIZE / 2, -0.01f, -SIZE / 2), Vector3(SIZE / 2, CEILING, SIZE / 2), material)
        val body = SceneObject(scene, box, "catcher", catcher)
        body.addInputListener(object : InputListener {
            override fun onInput(receiver: SceneObject, hitInfo: HitInfo, sourceOfInput: Entity,
                                 changed: Int, clicked: Int, downTime: Long): Boolean {
                record(hitInfo, sourceOfInput)
                return false
            }
            override fun onPointerEvent(receiver: SceneObject, hitInfo: HitInfo, type: Int, sourceOfInput: Entity,
                                        scrollInfo: Vector2, semanticType: Int) = record(hitInfo, sourceOfInput)
        })
        objects.addSceneObject(catcher, CompletableFuture.completedFuture(body))
    }

    private fun record(info: HitInfo, source: Entity) {
        if (source == ignoredHand) return
        hit = info.point
        hitAt = tick
    }

    private fun MeshBuilder.built(cx: Float, cy: Float) = Built(
        positions.copyOf(maxOf(3, vertices) * 3), normals.copyOf(maxOf(3, vertices) * 3),
        uvs.copyOf(maxOf(3, vertices) * 2), indices.copyOf(used), cx, cy)

    @Synchronized fun onTerrain(data: String, x0: Int, y0: Int, step: Int, n: Int) {
        val t = Terrain(Base64.decode(data, Base64.DEFAULT), x0, y0, step, n)
        val old = terrain
        val moved = rebuild || old == null || old.x0 != x0 || old.y0 != y0 || old.step != step || old.n != n
        for (cy in 0 until CHUNKS) for (cx in 0 until CHUNKS) {
            val k = cy * CHUNKS + cx
            DioramaMesher.terrain(t, cx, cy, chunkBuilder)
            val b = chunkBuilder.built(t.centerX, t.centerY)
            val h = b.positions.contentHashCode() * 31 + b.uvs.contentHashCode()
            if (!moved && h == chunkHashes[k]) continue
            chunkHashes[k] = h
            uploads.add(chunks[k] to b)
        }
        rebuild = false
        terrain = t
    }

    private fun floats(data: String) =
        ByteBuffer.wrap(Base64.decode(data, Base64.DEFAULT)).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
            .let { raw -> FloatArray(raw.remaining()).also(raw::get) }

    private fun current(x0: Int, y0: Int, step: Int, n: Int) =
        terrain?.takeIf { it.x0 == x0 && it.y0 == y0 && it.step == step && it.n == n }

    // At whole-map zoom a pixel is a fraction of a millimetre, so half detail looks the same.
    private fun detail(t: Terrain) = if (t.step > 1) 1 else 0

    @Synchronized fun onBuildings(data: String, x0: Int, y0: Int, step: Int, n: Int) {
        val t = current(x0, y0, step, n) ?: return
        val items = floats(data)
        val size = DioramaMesher.ITEM
        val plot = n * step / PLOTS.toFloat()
        val groups = (0 until items.size / size).groupBy { k ->
            val px = ((items[k * size] - x0) / plot).toInt().coerceIn(0, PLOTS - 1)
            val py = ((items[k * size + 1] - y0) / plot).toInt().coerceIn(0, PLOTS - 1)
            py * PLOTS + px
        }
        val region = (x0 * 31 + y0) * 31 + step * 1000 + n
        for (p in plants.indices) {
            val members = groups[p].orEmpty()
            val part = FloatArray(members.size * size) { items[members[it / size] * size + it % size] }
            val h = part.contentHashCode() * 31 + region
            if (h == plotHashes[p]) continue
            plotHashes[p] = h
            DioramaMesher.things(t, part, models, 0, detail(t), thingBuilder)
            uploads.removeIf { it.first === plants[p] }
            uploads.add(plants[p] to thingBuilder.built(t.centerX, t.centerY))
        }
    }

    fun onUnits(data: String, x0: Int, y0: Int, step: Int, n: Int) = things(units, data, x0, y0, step, n)
    fun onEffects(data: String, x0: Int, y0: Int, step: Int, n: Int) = things(effects, data, x0, y0, step, n)

    @Synchronized private fun things(into: Live, data: String, x0: Int, y0: Int, step: Int, n: Int) {
        val t = current(x0, y0, step, n) ?: return
        val items = floats(data)
        if (into === effects) DioramaMesher.effects(t, items, tick / 6, effectBuilder)
        else DioramaMesher.things(t, items, models, tick / STRIDE, detail(t), unitBuilder)
        val from = if (into === effects) effectBuilder else unitBuilder
        uploads.removeIf { it.first === into }
        uploads.add(into to from.built(t.centerX, t.centerY))
    }

    fun worldSize(w: Int, h: Int) {
        if (w == worldW && h == worldH) return
        worldW = w; worldH = h
        centerX = w / 2f; centerY = h / 2f
        extent = maxOf(w, h).toFloat()
        asked = Triple(-1, -1, -1)
    }

    fun place(at: Pose) { pose = at; yaw = 0f }

    fun show(on: Boolean) {
        shown = on
        asked = Triple(-1, -1, -1)
        if (!on) watch(0, 0, 1, 0)
        all.forEach { it.entity.setComponent(Visible(on)) }
        cursor.entity.setComponent(Visible(false))
        catcher.setComponent(Hittable(if (on) MeshCollision.LineTest_IgnoreVisible else MeshCollision.NoCollision))
    }

    private fun frame() = Pose(pose.t, pose.q * Quaternion(0f, yaw, 0f))
    private val scale get() = SIZE / extent

    fun grab(moved: Vector3) {
        if (extent == 0f) return
        val f = frame()
        centerX = (centerX - moved.dot(f.right()) / scale).coerceIn(0f, worldW.toFloat())
        centerY = (centerY - moved.dot(f.forward()) / scale).coerceIn(0f, worldH.toFloat())
    }

    fun zoom(ratio: Float) {
        if (extent > 0f) extent = (extent / ratio).coerceIn(16f, maxOf(worldW, worldH).toFloat())
    }

    fun turn(degrees: Float) { yaw += degrees }

    private fun toTiles(p: Vector3): Vector3 {
        val l = frame().inverse() * p
        return Vector3(l.x / scale + centerX, l.y / scale, l.z / scale + centerY)
    }

    /** Tile being pointed at: straight down when the hand is over the world, otherwise where its ray lands. */
    fun target(hand: Vector3?, allowReach: Boolean): Pair<Int, Int>? {
        val t = terrain ?: return null
        if (!shown || extent == 0f || hand == null) return null
        val from = toTiles(hand)
        val half = extent / 2
        fun inside(x: Float, y: Float) =
            x > centerX - half && x < centerX + half && y > centerY - half && y < centerY + half &&
                x >= 0 && y >= 0 && x < worldW && y < worldH
        if (allowReach && inside(from.x, from.z) && from.y > 0 && from.y * scale < REACH) return from.x.toInt() to from.z.toInt()
        val point = hit?.takeIf { tick - hitAt <= 3 } ?: return null
        var p = toTiles(point)
        val step = (p - from).normalize() * 0.5f
        repeat(MARCH) {
            if (p.y <= t.ground(p.x, p.z)) return if (inside(p.x, p.z)) p.x.toInt() to p.z.toInt() else null
            p += step
        }
        return null
    }

    fun mark(tile: Pair<Int, Int>?) {
        cursor.entity.setComponent(Visible(shown && tile != null))
        val t = terrain ?: return
        if (tile == null) return
        val (x, y) = tile
        val grow = t.step.toFloat()
        val f = frame()
        val local = Vector3(x + 0.5f - centerX, t.ground(x.toFloat(), y.toFloat()), y + 0.5f - centerY) * scale
        cursor.entity.setComponents(Transform(f * Pose(local, Quaternion())), Scale(Vector3(scale * grow)))
    }

    fun tick() {
        tick++
        if (!shown || extent == 0f) return
        // A few uploads per frame keeps a full-region rebuild from dropping frames.
        repeat(UPLOADS_PER_FRAME) { uploads.poll()?.let { (live, built) -> live.update(built) } }
        val f = frame()
        catcher.setComponent(Transform(f))
        all.forEach {
            val offset = Vector3(it.centerX - centerX, 0f, it.centerY - centerY) * scale
            it.entity.setComponents(Transform(f * Pose(offset, Quaternion())), Scale(Vector3(scale)))
        }
        val step = ceil(extent / (CHUNKS * DioramaMesher.CHUNK)).toInt().coerceAtLeast(1)
        val n = (extent / step).toInt().coerceAtMost(CHUNKS * DioramaMesher.CHUNK)
        // Snapped to whole steps so distant terrain doesn't shimmer while panning.
        val x0 = Math.floorDiv((centerX - extent / 2).toInt(), step) * step
        val y0 = Math.floorDiv((centerY - extent / 2).toInt(), step) * step
        val want = Triple(x0, y0, step * 1000 + n)
        if (want != asked && tick - askedAt >= 8) {
            asked = want
            askedAt = tick
            // Dropped uploads were already hashed as sent, so the next terrain must resend every chunk.
            rebuild = true
            uploads.clear()
            plotHashes.fill(0)
            watch(x0, y0, step, n)
        }
    }

    companion object {
        const val SIZE = 1f
        private const val CHUNKS = 6
        private const val PLOTS = 4
        private const val STRIDE = 12
        private const val CEILING = 0.12f
        private const val REACH = 0.25f
        private const val MARCH = 1200
        private const val UPLOADS_PER_FRAME = 4
        private const val PLOT_VERTICES = 60_000
        private const val EFFECT_VERTICES = 40_000
        private const val UNIT_VERTICES = 120_000
    }
}
