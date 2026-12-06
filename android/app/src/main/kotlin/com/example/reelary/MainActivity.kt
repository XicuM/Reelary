package com.example.reelary

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    @OptIn(UnstableApi::class)
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Writes a 720p copy of a video at 1 frame a second for Gemini (see VideoService.shrinkForReading).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reelary/video").setMethodCallHandler { call, result ->
            val video = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(File(call.argument<String>("src")!!))))
                .setEffects(Effects(listOf(), listOf(Presentation.createForShortSide(720), FrameDropEffect.createDefaultFrameDropEffect(1f))))
                .build()
            Transformer.Builder(this)
                .addListener(object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) = result.success(null)
                    override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) =
                        result.error("shrink", exportException.message, null)
                })
                .build()
                .start(video, call.argument<String>("dst")!!)
        }
    }
}
