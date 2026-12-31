package com.fluentfuture.thejoker

import android.annotation.SuppressLint
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.ContextCompat
import android.content.ClipData
import android.content.ContentValues
import android.provider.MediaStore
import java.io.IOException
import androidx.core.content.FileProvider
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Blocks screenshots, screen recording and the recent-apps preview.
        // Lifted only after the server says this account is an admin or is allowed them.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
        keepCrashes()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "joker/device")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "device" -> result.success(device())
                        "apkInfo" -> result.success(apkInfo(call.arguments as String))
                        "screenshots" -> {
                            val secure = WindowManager.LayoutParams.FLAG_SECURE
                            if (call.arguments as Boolean) window.clearFlags(secure) else window.addFlags(secure)
                            result.success(null)
                        }
                        "pickGoogleAccount" -> pickGoogleAccount(result)
                        "install" -> result.success(install(call.arguments as String))
                        "awake" -> {
                            val on = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                            if (call.arguments as Boolean) window.addFlags(on) else window.clearFlags(on)
                            result.success(null)
                        }
                        "say" -> Voice.say(this, call.arguments as String, result)
                        "play" -> {
                            Voice.play(this, call.arguments as String)
                            result.success(null)
                        }
                        "sounds" -> {
                            (call.arguments as Boolean?)?.let { Voice.turn(this, it) }
                            result.success(Voice.on(this))
                        }
                        "certificate" -> result.success(certificate(call.argument("png")!!, call.argument("name")!!, call.argument("send")!!))
                        "shrinkVideo" -> Videos.shrink(this, call.argument("from")!!, call.argument("to")!!, result)
                        "readSound" -> Videos.readSound(this, call.argument("from")!!, call.argument("to")!!, result)
                        "lastCrash" -> result.success(lastCrash())
                        "writeSound" -> Videos.writeSound(this, call.argument("from")!!, call.argument("rate")!!, call.argument("to")!!, result)
                        "pickSounds" -> Sounds.pick(this, result)
                        "poster" -> Videos.poster(this, call.arguments as String, result)
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("native", e.message, null)
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!Sounds.picked(this, requestCode, data)) super.onActivityResult(requestCode, resultCode, data)
    }

    /**
     * The short Google sign-in: a list of the accounts already on this phone, one tap and done.
     * Gives the ID token, "" if the person closed the list, or null if there is no list to show.
     * google_sign_in only offers the longer flow, or a list without accounts new to this app.
     */
    private fun pickGoogleAccount(result: MethodChannel.Result) {
        val option = GetGoogleIdOption.Builder()
            .setFilterByAuthorizedAccounts(false)
            .setAutoSelectEnabled(false)
            .setServerClientId(getString(R.string.default_web_client_id))
            .build()
        CredentialManager.create(this).getCredentialAsync(
            this, GetCredentialRequest.Builder().addCredentialOption(option).build(), null,
            ContextCompat.getMainExecutor(this),
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) = result.success(
                    try {
                        GoogleIdTokenCredential.createFrom(response.credential.data).idToken
                    } catch (e: Exception) {
                        null
                    },
                )

                override fun onError(e: GetCredentialException) {
                    // Google reports its own refusals (cooldown, stale account) as cancelled too.
                    val refused = Regex("block|reauth", RegexOption.IGNORE_CASE).containsMatchIn("${e.message}")
                    result.success(if (e is GetCredentialCancellationException && !refused) "" else null)
                }
            },
        )
    }

    private fun crashFile() = File(cacheDir, "crash.txt")

    /** Writes down what closes the app, for [lastCrash]. */
    private fun keepCrashes() {
        if (watching) return
        watching = true
        val before = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, e ->
            try {
                val causes = generateSequence(e) { it.cause }.take(3).joinToString(" < ") { "${it.javaClass.name}: ${it.message}" }
                crashFile().writeText(causes.take(400))
            } catch (_: Throwable) {
            }
            before?.uncaughtException(thread, e)
        }
    }

    /** Why the app closed the last time it closed by itself, or null. Forgets it. */
    private fun lastCrash(): String? {
        val kept = crashFile().takeIf { it.exists() }?.run { readText().also { delete() } }
        if (kept != null) return kept
        if (Build.VERSION.SDK_INT < 30) return null
        val last = getSystemService(ActivityManager::class.java).getHistoricalProcessExitReasons(null, 0, 1).firstOrNull() ?: return null
        val why = when (last.reason) {
            ApplicationExitInfo.REASON_LOW_MEMORY -> "the phone ran out of memory"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "native crash"
            ApplicationExitInfo.REASON_ANR -> "not responding"
            ApplicationExitInfo.REASON_USER_REQUESTED, ApplicationExitInfo.REASON_USER_STOPPED -> "closed by hand"
            else -> "reason ${last.reason}"
        }
        // The report of a native crash names the libraries it was in.
        val where = if (last.reason != ApplicationExitInfo.REASON_CRASH_NATIVE) "" else try {
            val text = last.traceInputStream?.use { it.readBytes() }?.toString(Charsets.ISO_8859_1) ?: ""
            Regex("lib[\\w.+-]+\\.so").findAll(text).map { it.value }.distinct().take(3).joinToString(" ", " ")
        } catch (_: Exception) {
            ""
        }
        return "$why$where, status ${last.status}, ${last.pss / 1024} MB ${last.description ?: ""}".trim()
    }

    // ANDROID_ID is stable across reinstalls of an app signed with the same key;
    // it changes after a factory reset.
    @SuppressLint("HardwareIds")
    private fun device(): Map<String, Any?> {
        val me = packageManager.getPackageInfo(packageName, 0)
        return mapOf(
            "id" to Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID),
            "name" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "versionCode" to code(me),
            "versionName" to me.versionName,
        )
    }

    private companion object {
        var watching = false
    }

    private fun code(info: PackageInfo): Int =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode.toInt()
        else @Suppress("DEPRECATION") info.versionCode

    /** What an admin is about to publish, and whether phones could really install it. */
    private fun apkInfo(path: String): Map<String, Any?>? {
        val info = packageManager.getPackageArchiveInfo(path, signFlag()) ?: return null
        val mine = signers(packageManager.getPackageInfo(packageName, signFlag()))
        val theirs = signers(info)
        return mapOf(
            "versionCode" to code(info),
            "versionName" to info.versionName,
            "samePackage" to (info.packageName == packageName),
            "sameSigner" to (theirs.isNotEmpty() && theirs == mine),
        )
    }

    @Suppress("DEPRECATION")
    private fun signFlag() =
        if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val all = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return all.orEmpty().map { s ->
            MessageDigest.getInstance("SHA-256").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
        }.toSet()
    }

    /** True when the picture is in the phone's photos, false when the list of apps to send it with opened. */
    private fun certificate(png: ByteArray, name: String, send: Boolean): Boolean {
        if (!send && Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "$name.png")
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/The Joker")
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: throw IOException("no place for the picture")
            contentResolver.openOutputStream(uri)!!.use { it.write(png) }
            return true
        }
        val file = File(File(cacheDir, "certificates").apply { mkdirs() }, "$name.png").apply { writeBytes(png) }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri(null, uri) // lets the list show the picture
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }, null))
        return false
    }

    /** False when the user first has to allow installs from this app (settings page opened). */
    private fun install(path: String): Boolean {
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return false
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(path))
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
        return true
    }
}
