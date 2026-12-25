package __PACKAGE_NAME__

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.SonicAudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.MatrixTransformation
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbFilter
import androidx.media3.effect.SpeedChangeEffect
import androidx.media3.effect.TextureOverlay
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import com.google.common.collect.ImmutableList
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.abs

class MainActivity : FlutterActivity() {
    private val channelName = "com.romanywadie.ahlawy/video_export"
    private var methodChannel: MethodChannel? = null
    private var activeTransformer: Transformer? = null
    private var activeResult: MethodChannel.Result? = null
    private var activeOutputPath: String? = null
    private var activeOverlayBitmap: Bitmap? = null
    private var exportFinished: Boolean = true
    private val mainHandler = Handler(Looper.getMainLooper())
    private var progressRunnable: Runnable? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "exportVideo" -> {
                    val inputPath = call.argument<String>("inputPath") ?: ""
                    val overlayPath = call.argument<String>("overlayPath") ?: ""
                    val outputPath = call.argument<String>("outputPath") ?: ""
                    val speed = (call.argument<Double>("speed") ?: 1.0).toFloat().coerceIn(0.5f, 2.0f)
                    val blackAndWhite = call.argument<Boolean>("blackAndWhite") ?: false
                    val muteAudio = call.argument<Boolean>("muteAudio") ?: false
                    startVideoExport(inputPath, overlayPath, outputPath, speed, blackAndWhite, muteAudio, result)
                }
                "cancelExport" -> {
                    cancelActiveExport()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    @OptIn(UnstableApi::class)
    private fun startVideoExport(
        inputPath: String,
        overlayPath: String,
        outputPath: String,
        speed: Float,
        blackAndWhite: Boolean,
        muteAudio: Boolean,
        result: MethodChannel.Result
    ) {
        val inFile = File(inputPath)
        val ovFile = File(overlayPath)
        if (!inFile.exists()) {
            result.error("NO_VIDEO", "ملف الفيديو غير موجود.", null)
            return
        }
        if (!ovFile.exists()) {
            result.error("NO_OVERLAY", "تعذر تحميل إطار التصميم.", null)
            return
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inScaled = false
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val overlayBmp = BitmapFactory.decodeFile(overlayPath, decodeOpts)
        if (overlayBmp == null) {
            result.error("BAD_OVERLAY", "تعذر قراءة صورة الإطار.", null)
            return
        }

        // Detect effective video aspect ratio (accounting for phone rotation metadata)
        var isPortraitVideo = false
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(inputPath)
            val rawW = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 1280
            val rawH = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 720
            val rot = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            val effW = if (rot == 90 || rot == 270) rawH else rawW
            val effH = if (rot == 90 || rot == 270) rawW else rawH
            isPortraitVideo = effH > effW * 1.25f
        } catch (_: Exception) {
            isPortraitVideo = false
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {}
        }

        val outFile = File(outputPath)
        if (outFile.exists()) {
            outFile.delete()
        }

        // Build hardware-accelerated Media3 video & audio effects chain
        val videoEffects = mutableListOf<Effect>()
        val audioProcessors = mutableListOf<AudioProcessor>()

        if (abs(speed - 1.0f) > 0.01f) {
            videoEffects.add(SpeedChangeEffect(speed))
            if (!muteAudio) {
                val sonic = SonicAudioProcessor()
                sonic.setSpeed(speed)
                audioProcessors.add(sonic)
            }
        }

        // Place video inside 1080x1350 Facebook 4:5 frame and shift UP into y=152..760 window
        // (Center moves from y=675px up to y=456px => +219px => +0.3244 in OpenGL NDC)
        videoEffects.add(
            Presentation.createForWidthAndHeight(
                1080,
                1350,
                if (isPortraitVideo) {
                    Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
                } else {
                    Presentation.LAYOUT_SCALE_TO_FIT
                }
            )
        )
        videoEffects.add(
            MatrixTransformation { _ ->
                Matrix().apply {
                    postTranslate(0f, 0.3244f)
                }
            }
        )

        if (blackAndWhite) {
            videoEffects.add(RgbFilter.createGrayscaleFilter())
        }

        val bitmapOverlay: TextureOverlay = BitmapOverlay.createStaticBitmapOverlay(overlayBmp)
        videoEffects.add(OverlayEffect(ImmutableList.of(bitmapOverlay)))

        val mediaItem = MediaItem.fromUri(Uri.fromFile(inFile))
        val editedMediaItem = EditedMediaItem.Builder(mediaItem)
            .setRemoveAudio(muteAudio)
            .setEffects(Effects(audioProcessors, videoEffects))
            .build()

        exportFinished = false
        activeResult = result
        activeOutputPath = outputPath
        activeOverlayBitmap = overlayBmp

        val transformer = Transformer.Builder(this)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    stopProgressPolling()
                    if (!exportFinished) {
                        exportFinished = true
                        val cb = activeResult
                        cleanupActiveResources(deleteOutput = false)
                        cb?.success(outputPath)
                    }
                }

                override fun onError(
                    composition: Composition,
                    exportResult: ExportResult,
                    exportException: ExportException
                ) {
                    stopProgressPolling()
                    if (!exportFinished) {
                        exportFinished = true
                        val cb = activeResult
                        cleanupActiveResources(deleteOutput = true)
                        cb?.error(
                            "EXPORT_FAILED",
                            exportException.localizedMessage ?: "فشل تصدير الفيديو.",
                            null
                        )
                    }
                }
            })
            .build()

        activeTransformer = transformer

        try {
            transformer.start(editedMediaItem, outputPath)
            startProgressPolling(transformer)
        } catch (e: Exception) {
            if (!exportFinished) {
                exportFinished = true
                val cb = activeResult
                cleanupActiveResources(deleteOutput = true)
                cb?.error("START_FAILED", e.localizedMessage ?: "تعذر بدء تصدير الفيديو.", null)
            }
        }
    }

    @OptIn(UnstableApi::class)
    private fun startProgressPolling(transformer: Transformer) {
        stopProgressPolling()
        val holder = ProgressHolder()
        val runnable = object : Runnable {
            override fun run() {
                if (exportFinished || activeTransformer != transformer) return
                val state = transformer.getProgress(holder)
                if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                    val pct = holder.progress.coerceIn(0, 100) / 100.0
                    methodChannel?.invokeMethod("onExportProgress", pct)
                }
                mainHandler.postDelayed(this, 250L)
            }
        }
        progressRunnable = runnable
        mainHandler.postDelayed(runnable, 250L)
    }

    private fun stopProgressPolling() {
        progressRunnable?.let { mainHandler.removeCallbacks(it) }
        progressRunnable = null
    }

    @OptIn(UnstableApi::class)
    private fun cancelActiveExport() {
        stopProgressPolling()
        try {
            activeTransformer?.cancel()
        } catch (_: Exception) {}
        if (!exportFinished) {
            exportFinished = true
            val cb = activeResult
            cleanupActiveResources(deleteOutput = true)
            cb?.error("CANCELLED", "تم إلغاء تصدير الفيديو.", null)
        }
    }

    private fun cleanupActiveResources(deleteOutput: Boolean) {
        activeTransformer = null
        activeResult = null
        if (deleteOutput) {
            activeOutputPath?.let { path ->
                try {
                    val f = File(path)
                    if (f.exists()) f.delete()
                } catch (_: Exception) {}
            }
        }
        activeOutputPath = null
        try {
            activeOverlayBitmap?.recycle()
        } catch (_: Exception) {}
        activeOverlayBitmap = null
    }

    override fun onDestroy() {
        cancelActiveExport()
        super.onDestroy()
    }
}
