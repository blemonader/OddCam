package com.oddcam.odd_cam

import android.content.ContentValues
import android.provider.MediaStore
import java.io.File
import android.content.res.Resources
import android.os.Build
import android.view.View
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    // MethodChannel 的通道名，必须与 Flutter 端一致
    private val CHANNEL = "com.oddcam.odd_cam/system_nav"

    private var video: PreviewRecorder? = null

    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= 26) video?.finish()
        super.onDestroy()
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "oddcam/video")
            .setMethodCallHandler { call, result ->
                if (Build.VERSION.SDK_INT >= 26) {
                    val session = video ?: PreviewRecorder(window.decorView).also { video = it }
                    session.handle(call, result)
                } else {
                    result.error("unsupported", "录像需要 Android 8.0 或更高版本", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "oddcam/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method != "publish" || Build.VERSION.SDK_INT < 29) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                val file = File(call.arguments as String)
                Thread {
                    val location = runCatching {
                        val video = file.extension == "mp4"
                        val folder = if (video) "Movies/OddCam" else "Pictures/OddCam"
                        val collection = if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                            else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                        val values = ContentValues().apply {
                            put(MediaStore.MediaColumns.DISPLAY_NAME, file.name)
                            put(MediaStore.MediaColumns.MIME_TYPE, if (video) "video/mp4" else "image/jpeg")
                            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
                            put(MediaStore.MediaColumns.IS_PENDING, 1)
                        }
                        val uri = checkNotNull(contentResolver.insert(collection, values))
                        try {
                            checkNotNull(contentResolver.openOutputStream(uri)).use { out ->
                                file.inputStream().use { it.copyTo(out) }
                            }
                            values.clear()
                            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                            check(contentResolver.update(uri, values, null, null) == 1)
                        } catch (e: Exception) {
                            contentResolver.delete(uri, null, null)
                            throw e
                        }
                        "$folder/${file.name}"
                    }.getOrNull()
                    runOnUiThread { result.success(location) }
                }.start()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 获取系统导航栏高度（像素）
                    "getNavigationBarHeight" -> {
                        val height = getNavigationBarHeight()
                        result.success(height)
                    }
                    // 获取系统状态栏高度（像素）
                    "getStatusBarHeight" -> {
                        val height = getStatusBarHeight()
                        result.success(height)
                    }
                    // 检测设备是否使用手势导航（无三键导航栏）
                    "isGestureNavigation" -> {
                        val isGesture = isGestureNavigationEnabled()
                        result.success(isGesture)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * 获取系统导航栏的真实高度（逻辑像素 dp）。
     * 通过 Android 系统资源 navigation_bar_height 查询物理像素，
     * 再除以 density 转换为 dp（Flutter 使用逻辑像素）。
     */
    private fun getNavigationBarHeight(): Int {
        // 如果当前使用手势导航，导航栏高度通常为 0（只有底部手势条）
        if (isGestureNavigationEnabled()) {
            return 0
        }
        return try {
            val resources: Resources = resources
            val resourceId = resources.getIdentifier(
                "navigation_bar_height", "dimen", "android"
            )
            if (resourceId > 0) {
                val px = resources.getDimensionPixelSize(resourceId)
                val density = resources.displayMetrics.density
                // 物理像素 ÷ density = 逻辑像素 dp
                (px / density).toInt()
            } else {
                0
            }
        } catch (e: Exception) {
            0
        }
    }

    /**
     * 获取系统状态栏高度（像素）。
     */
    private fun getStatusBarHeight(): Int {
        return try {
            val resources: Resources = resources
            val resourceId = resources.getIdentifier(
                "status_bar_height", "dimen", "android"
            )
            if (resourceId > 0) {
                resources.getDimensionPixelSize(resourceId)
            } else {
                0
            }
        } catch (e: Exception) {
            0
        }
    }

    /**
     * 检测设备是否使用手势导航（而非三键导航栏）。
     * Android 10+ 支持手势导航，此时底部只有一个细手势条，不需要让出大块空间。
     */
    private fun isGestureNavigationEnabled(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Android 10+ 通过系统资源判断手势导航模式
            val resourceId = resources.getIdentifier(
                "config_navBarInteractionMode", "integer", "android"
            )
            if (resourceId > 0) {
                // 2 = 手势导航
                resources.getInteger(resourceId) == 2
            } else {
                false
            }
        } else {
            // Android 10 以下不支持手势导航
            false
        }
    }
}
