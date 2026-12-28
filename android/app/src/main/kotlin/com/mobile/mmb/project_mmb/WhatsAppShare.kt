package com.makemybrand.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MmbShareProvider : FileProvider()

object WhatsAppShare {
    fun register(activity: Activity, engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "mmb/whatsapp_share")
            .setMethodCallHandler { call, result ->
                if (call.method != "share") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val source = File(call.argument<String>("path")!!)
                    val folder = File(activity.cacheDir, "wa_share").apply { mkdirs() }
                    val copy = source.copyTo(File(folder, source.name), overwrite = true)
                    val uri = FileProvider.getUriForFile(
                        activity, "${activity.packageName}.mmbshare", copy
                    )
                    val video = copy.extension.lowercase() == "mp4"

                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = if (video) "video/mp4" else "image/*"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                        clipData = ClipData.newRawUri("", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }

                    // Click panna app mattum open aagum
                    val packages = when (call.argument<String>("app")) {
                        "instagram" -> listOf("com.instagram.android")
                        "facebook" -> listOf("com.facebook.katana", "com.facebook.lite")
                        else -> listOf("com.whatsapp", "com.whatsapp.w4b")
                    }
                    // App kulla irukka share screen ah nera open pannum,
                    // so "Just once / Always" ketkadhu
                    val opened = packages.any { app ->
                        intent.setPackage(app)
                        val screens = activity.packageManager
                            .queryIntentActivities(intent, 0)
                        // Instagram / Facebook: Feed irundha adhu dhaan
                        val screen = screens.firstOrNull {
                            it.loadLabel(activity.packageManager).toString()
                                .contains("feed", ignoreCase = true)
                        } ?: screens.firstOrNull()

                        if (screen == null) {
                            false
                        } else {
                            try {
                                intent.setClassName(app, screen.activityInfo.name)
                                activity.startActivity(intent)
                                true
                            } catch (e: ActivityNotFoundException) {
                                false
                            } finally {
                                intent.component = null
                            }
                        }
                    }
                    result.success(opened)
                } catch (e: Exception) {
                    result.error("SHARE_FAILED", e.message, null)
                }
            }
    }
}