package com.makemybrand.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickMultipleVisualMedia
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.core.content.FileProvider
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Own FileProvider class, so it never clashes with a plugin's provider. */
class MmbFileProvider : FileProvider()

class NativeImagePicker(private val activity: Activity, messenger: BinaryMessenger) {
    private val contract = PickVisualMedia()
    private var multiContract: PickMultipleVisualMedia? = null
    private var pending: MethodChannel.Result? = null
    private var cameraFile: File? = null
    private var quality = 100

    init {
        MethodChannel(messenger, "mmb_app/image_picker")
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "pickImage" &&
            call.method != "pickVideo" &&
            call.method != "pickMultiImage"
        ) {
            result.notImplemented()
            return
        }
        if (pending != null) {
            result.error("already_active", "Picker is already open", null)
            return
        }
        pending = result
        quality = (call.argument<Int>("quality") ?: 100).coerceIn(1, 100)
        cameraFile = null
        multiContract = null

        launch(call)
    }

    private fun isCamera(call: MethodCall) =
        call.method == "pickImage" && call.argument<String>("source") == "camera"

    private fun launch(call: MethodCall) {
        try {
            when {
                call.method == "pickMultiImage" -> {
                    // PickMultipleVisualMedia requires maxItems >= 2
                    val limit = (call.argument<Int>("limit") ?: 10).coerceIn(2, 100)
                    val c = PickMultipleVisualMedia(limit)
                    multiContract = c
                    val intent = c.createIntent(
                        activity, PickVisualMediaRequest(PickVisualMedia.ImageOnly)
                    )
                    activity.startActivityForResult(intent, MULTI)
                }
                isCamera(call) -> openCamera()
                else -> {
                    val type = if (call.method == "pickVideo") {
                        PickVisualMedia.VideoOnly
                    } else {
                        PickVisualMedia.ImageOnly
                    }
                    val intent = contract.createIntent(activity, PickVisualMediaRequest(type))
                    activity.startActivityForResult(intent, GALLERY)
                }
            }
        } catch (e: ActivityNotFoundException) {
            fail("unavailable", "No app found to pick the file")
        } catch (e: SecurityException) {
            fail("camera_denied", "Camera permission denied")
        }
    }

    private fun openCamera() {
        val file = newFile("jpg")
        cameraFile = file
        val uri = FileProvider.getUriForFile(
            activity, "${activity.packageName}.mmbpicker", file
        )
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            .putExtra(MediaStore.EXTRA_OUTPUT, uri)
            .addFlags(
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        activity.startActivityForResult(intent, CAMERA)
    }

    /** Returns true if the result belonged to this picker. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != GALLERY && requestCode != CAMERA && requestCode != MULTI) {
            return false
        }

        when (requestCode) {
            MULTI -> {
                val uris = multiContract?.parseResult(resultCode, data) ?: emptyList()
                multiContract = null
                if (uris.isEmpty()) succeedMulti(emptyList()) else processMulti(uris)
            }
            GALLERY -> {
                val uri = contract.parseResult(resultCode, data)
                if (uri == null) succeed(null) else process { copy(uri) }
            }
            else -> {
                val file = cameraFile
                if (resultCode != Activity.RESULT_OK || file == null) {
                    succeed(null)
                } else {
                    process { file }
                }
            }
        }
        return true
    }

    private fun process(source: () -> File) {
        val q = quality
        thread {
            try {
                val path = compress(source(), q).absolutePath
                activity.runOnUiThread { succeed(path) }
            } catch (e: Throwable) {
                activity.runOnUiThread { fail("read_failed", e.message ?: "Unable to read file") }
            }
        }
    }

    private fun processMulti(uris: List<Uri>) {
        val q = quality
        thread {
            val paths = ArrayList<String>()
            for (uri in uris) {
                try {
                    paths.add(compress(copy(uri), q).absolutePath)
                } catch (e: Throwable) {
                    // Skip an unreadable file, keep the rest.
                }
            }
            activity.runOnUiThread {
                if (paths.isEmpty()) {
                    fail("read_failed", "Unable to read selected files")
                } else {
                    succeedMulti(paths)
                }
            }
        }
    }

    private fun newFile(ext: String): File {
        val dir = File(activity.cacheDir, "mmb_picker").apply { mkdirs() }
        return File(dir, "pick_${System.nanoTime()}.$ext")
    }

    private fun copy(uri: Uri): File {
        val mime = activity.contentResolver.getType(uri)
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime) ?: "jpg"
        val file = newFile(ext)
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Unable to open file")
        input.use { source -> file.outputStream().use { source.copyTo(it) } }
        return file
    }

    /** JPEG / HEIC -> upright JPEG. PNG, WebP, GIF and video stay unchanged. */
    private fun compress(file: File, quality: Int): File {
        val ext = file.extension.lowercase()
        val isHeic = ext == "heic" || ext == "heif"
        val isJpeg = ext == "jpg" || ext == "jpeg"
        if (!isHeic && !(isJpeg && quality < 100)) return file

        val bitmap = BitmapFactory.decodeFile(file.path) ?: return file
        val degrees = ExifInterface(file.path).rotationDegrees
        val upright = if (degrees == 0) bitmap else Bitmap.createBitmap(
            bitmap, 0, 0, bitmap.width, bitmap.height,
            Matrix().apply { postRotate(degrees.toFloat()) }, true
        )
        val output = newFile("jpg")
        output.outputStream().use { upright.compress(Bitmap.CompressFormat.JPEG, quality, it) }
        file.delete()
        return output
    }

    private fun succeed(path: String?) {
        pending?.success(path)
        pending = null
    }

    private fun succeedMulti(paths: List<String>) {
        pending?.success(paths)
        pending = null
    }

    private fun fail(code: String, message: String) {
        pending?.error(code, message, null)
        pending = null
        multiContract = null
    }

    private companion object {
        const val GALLERY = 7301
        const val CAMERA = 7302
        const val MULTI = 7303
    }
}