package com.fluentfuture.thejoker

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Lets an admin choose sound files, and copies them to where the app can read them. */
object Sounds {
    private const val REQUEST = 7301
    private var waiting: MethodChannel.Result? = null

    fun pick(activity: Activity, result: MethodChannel.Result) {
        waiting?.success(emptyList<Any>())
        waiting = result
        val ask = Intent(Intent.ACTION_GET_CONTENT).setType("audio/*").addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(ask, REQUEST)
        } catch (e: Exception) {
            waiting = null
            result.error("native", e.message, null)
        }
    }

    /** False if this was the answer to something else. */
    fun picked(activity: Activity, request: Int, data: Intent?): Boolean {
        if (request != REQUEST) return false
        val result = waiting ?: return true
        waiting = null
        val many = data?.clipData
        val all = if (many != null) (0 until many.itemCount).mapNotNull { many.getItemAt(it).uri } else listOfNotNull(data?.data)
        thread {
            try {
                val folder = File(activity.cacheDir, "sounds").apply { mkdirs() }
                val out = all.mapIndexed { i, uri ->
                    val name = nameOf(activity, uri)
                    val file = File(folder, "${System.currentTimeMillis()}_$i")
                    activity.contentResolver.openInputStream(uri)!!.use { from -> file.outputStream().use { from.copyTo(it) } }
                    mapOf("path" to file.path, "name" to name)
                }
                activity.runOnUiThread { result.success(out) }
            } catch (e: Throwable) {
                activity.runOnUiThread { result.error("native", e.message, null) }
            }
        }
        return true
    }

    private fun nameOf(activity: Activity, uri: Uri): String {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0)?.let { name -> return name }
        }
        return uri.lastPathSegment ?: "Sound"
    }
}
