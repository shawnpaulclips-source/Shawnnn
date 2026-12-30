package com.shawnpaul.godhand

import android.content.Context
import android.webkit.WebResourceResponse
import java.io.File
import java.io.InputStream
import java.util.zip.ZipFile
import org.brotli.dec.BrotliInputStream

/** Serves the game to the WebView from game.zip on the headset, or from files bundled in the APK. */
class GameFiles(private val context: Context) {
    val dropPath = File(context.getExternalFilesDir(null), "game.zip")

    private val modFolder = File(context.getExternalFilesDir(null), "mods").apply { mkdirs() }

    /** Mod zips on the headset as "name#size", so a replaced file counts as new. */
    fun mods(): List<String> = modFolder.listFiles { f -> f.extension.equals("zip", true) }.orEmpty().map { "${it.name}#${it.length()}" }

    /** Models made from the game's art by tools/build_models.py. Without them the world falls back to plain shapes. */
    fun models() = Models(runCatching { open("models.bin") }.getOrNull())

    private val zip = dropPath.takeIf { it.isFile }?.let { runCatching { ZipFile(it) }.getOrNull() }
    private val zipIndex = zip?.entries()?.asSequence()?.filter { !it.isDirectory }
        ?.associateBy { it.name.lowercase() }.orEmpty()

    val available: Boolean get() = open("index.html")?.also { it.close() } != null

    private fun open(path: String): InputStream? =
        zipIndex[path]?.let { zip!!.getInputStream(it) }
            ?: runCatching { context.assets.open("game/$path") }.getOrNull()

    fun respond(host: String?, rawPath: String?): WebResourceResponse {
        val path = rawPath.orEmpty().trimStart('/').lowercase().ifEmpty { "index.html" }
        if (host != HOST) return missing()
        if (path in SCRIPTS) return ok("text/javascript", context.assets.open(path))
        if (path.startsWith("mods/")) {
            val file = modFolder.listFiles().orEmpty().firstOrNull { it.name.equals(path.removePrefix("mods/"), true) }
            return file?.let { ok("application/zip", it.inputStream()) } ?: missing()
        }
        val raw = open(path) ?: return missing()
        if (path == "index.html") return ok("text/html", patchPage(raw).byteInputStream())
        // WebView ignores Content-Encoding on intercepted responses, so Brotli is decoded here.
        val body = if (path.endsWith(".br")) BrotliInputStream(raw, 1 shl 16) else raw
        if (path.contains("framework.js")) {
            // The page expects the game's file system as window.FS, but this build keeps it private,
            // which quietly breaks flushing saves and installing mods.
            val script = body.use { it.readBytes().decodeToString() }.replace(FS_MOUNT, "window.FS=FS;$FS_MOUNT")
            return ok("text/javascript", script.byteInputStream())
        }
        return ok(mime(path.removeSuffix(".br")), body)
    }

    private fun patchPage(raw: InputStream): String {
        val html = raw.use { it.readBytes().decodeToString() }
            .replace("companyName:", "autoSyncPersistentDataPath: true, companyName:")
            .replace(Regex("<meta[^>]*name=[\"']viewport[\"'][^>]*>"), "")
        val head = "<head><meta name=\"viewport\" content=\"width=$PAGE_WIDTH\">" +
            SCRIPTS.joinToString("") { "<script src=\"/$it\"></script>" }
        return html.replaceFirst("<head>", head)
    }

    private fun ok(type: String, body: InputStream) = WebResourceResponse(
        type, if (type.startsWith("text/")) "utf-8" else null, 200, "OK",
        mapOf("Cache-Control" to "no-store"), body)

    private fun missing() =
        WebResourceResponse("text/plain", "utf-8", 404, "Not Found", emptyMap(), "".byteInputStream())

    private fun mime(path: String) = when (path.substringAfterLast('.', "")) {
        "html" -> "text/html"
        "js" -> "text/javascript"
        "css" -> "text/css"
        "json" -> "application/json"
        "wasm" -> "application/wasm"
        "png" -> "image/png"
        else -> "application/octet-stream"
    }

    companion object {
        const val HOST = "game.localhost"
        const val PAGE_WIDTH = 1280
        private const val FS_MOUNT = "Module.__unityIdbfsMount=FS.mount("
        private val SCRIPTS = listOf("bridge.js", "world.js")
    }
}
