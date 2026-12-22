package com.oddcam.odd_cam

import android.graphics.Bitmap
import android.graphics.Rect
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.Surface
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Copy only the Flutter surface's viewfinder rectangle, after GPU effects.
@RequiresApi(Build.VERSION_CODES.O)
class PreviewRecorder(private val root: View) {
    private val handler = Handler(Looper.getMainLooper())
    private var recorder: MediaRecorder? = null
    private var target: Surface? = null
    private var file: File? = null
    private var frames = 0
    private var failure: String? = null

    private fun findSurface(view: View): SurfaceView? {
        if (view is SurfaceView) return view
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                findSurface(view.getChildAt(i))?.let { return it }
            }
        }
        return null
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "start" -> {
                    check(recorder == null)
                    val source = findSurface(root) ?: error("没有可用的渲染表面")
                    val rect = Rect(
                        call.argument<Int>("left")!!, call.argument<Int>("top")!!,
                        call.argument<Int>("right")!!, call.argument<Int>("bottom")!!
                    )
                    check(Rect(0, 0, source.width, source.height).contains(rect))
                    val directory = root.context.getExternalFilesDir("Movies") ?: root.context.filesDir
                    file = File(directory, "OddCam_${System.currentTimeMillis()}.mp4")
                    start(source, rect)
                    result.success(null)
                }
                "stop" -> {
                    val path = file?.absolutePath
                    val ok = finish()
                    check(ok) { failure ?: "录像太短或编码失败" }
                    result.success(path)
                }
                "status" -> result.success(failure)
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            finish()
            result.error("video", e.message ?: e.toString(), null)
        }
    }

    @Suppress("DEPRECATION")
    private fun start(source: SurfaceView, rect: Rect) {
        failure = null
        frames = 0
        val scale = minOf(1.0, 960.0 / maxOf(rect.width(), rect.height()))
        val w = (rect.width() * scale / 16).toInt() * 16
        val h = (rect.height() * scale / 16).toInt() * 16
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val encoder = MediaRecorder()
        recorder = encoder
        encoder.apply {
            setVideoSource(MediaRecorder.VideoSource.SURFACE)
            setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            setVideoEncoder(MediaRecorder.VideoEncoder.H264)
            setVideoSize(w, h)
            setVideoFrameRate(24)
            setVideoEncodingBitRate(4_000_000)
            setOutputFile(file!!.absolutePath)
            prepare()
            target = surface
            start()
        }
        val width = source.width
        val height = source.height
        // One outstanding copy at a time. Never reuse a buffer after stop.
        fun capture() {
            if (recorder !== encoder || failure != null) return
            try {
                check(source.width == width && source.height == height) { "窗口尺寸发生变化" }
                PixelCopy.request(source, Rect(rect), bitmap, { status ->
                    if (recorder === encoder) {
                        try {
                            check(status == PixelCopy.SUCCESS) { "读取画面失败 ($status)" }
                            val output = target!!
                            val canvas = output.lockHardwareCanvas()
                            try {
                                canvas.drawBitmap(bitmap, null, Rect(0, 0, w, h), null)
                            } finally {
                                output.unlockCanvasAndPost(canvas)
                            }
                            frames++
                            handler.postDelayed({ capture() }, 32)
                        } catch (e: Exception) {
                            failure = e.toString()
                        }
                    }
                }, handler)
            } catch (e: Exception) {
                failure = e.toString()
            }
        }
        capture()
    }

    fun finish(): Boolean {
        val encoder = recorder
        recorder = null
        handler.removeCallbacksAndMessages(null)
        val ok = runCatching {
            encoder?.stop()
            encoder != null && frames >= 2 && failure == null
        }.getOrDefault(false)
        target?.release()
        target = null
        encoder?.release()
        if (!ok) file?.delete()
        file = null
        return ok
    }
}
