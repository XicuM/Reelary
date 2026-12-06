import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';
import 'package:path/path.dart' as path;

class VideoService {
  /// A copy of [videoPath] with a 720 px short side at 1 frame a second,
  /// which is all Gemini reads, so it uploads and processes in a third of
  /// the time. Null when it cannot be made here; read the original then.
  Future<String?> shrinkForReading(String videoPath) async {
    String? out;
    try {
      out = path.join((await getTemporaryDirectory()).path, 'reading_${path.basenameWithoutExtension(videoPath)}.mp4');
      if (Platform.isAndroid) {
        await const MethodChannel('reelary/video').invokeMethod('shrink', {'src': videoPath, 'dst': out});
      } else if (Platform.isLinux || Platform.isWindows) {
        final result = await Process.run('ffmpeg', [
          '-y', '-i', videoPath,
          '-vf', 'scale=720:720:force_original_aspect_ratio=increase:force_divisible_by=2,fps=1',
          '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '28',
          '-c:a', 'copy',
          out,
        ]);
        if (result.exitCode != 0) throw Exception(result.stderr);
      } else {
        return null;
      }
      return out;
    } catch (e) {
      debugPrint('Could not shrink $videoPath for reading: $e');
      if (out != null && await File(out).exists()) await File(out).delete();
      return null;
    }
  }

  /// Generates a thumbnail from a video file
  Future<String?> generateThumbnail(String videoPath) async {
    final thumbnailDir =
        await Directory('${(await getApplicationSupportDirectory()).path}/thumbnails').create(recursive: true);

    final videoFileName = path.basenameWithoutExtension(videoPath);
    final thumbnailPath = '${thumbnailDir.path}/$videoFileName.jpg';

    // If the videoPath is already an image, just copy it or return it
    final ext = path.extension(videoPath).toLowerCase();
    if (['.jpg', '.jpeg', '.png', '.webp', '.heic'].contains(ext)) {
      try {
        final file = File(videoPath);
        await file.copy(thumbnailPath);
        return thumbnailPath;
      } catch (e) {
        debugPrint('Failed to copy image as thumbnail: $e');
        return videoPath; // Return original path as fallback
      }
    }

    // Prefer native plugin (mobile), fallback to ffmpeg for desktop/web
    try {
      if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
        final made = await FcNativeVideoThumbnail().saveThumbnailToFile(
          srcFile: videoPath,
          destFile: thumbnailPath,
          width: 800,
          height: 800,
          quality: 85,
          at: FcVideoThumbnailTime(1000, FcVideoThumbnailTimeUnit.milliseconds),
        );
        if (made) {
          return thumbnailPath;
        }
      } else if (Platform.isWindows || Platform.isLinux) {
        try {
          // Use system ffmpeg on Windows/Linux
          final result = await Process.run('ffmpeg', [
            '-y',
            '-ss', '1',
            '-i', videoPath,
            '-frames:v', '1',
            '-q:v', '2',
            thumbnailPath,
          ]);

          if (result.exitCode == 0) {
            final file = File(thumbnailPath);
            if (await file.exists()) {
              return thumbnailPath;
            }
          } else {
            debugPrint('FFmpeg process failed: ${result.stderr}');
          }
        } catch (e) {
          debugPrint('System FFmpeg failed: $e');
        }
      }
    } catch (e) {
      // Ignore and fallback
      debugPrint('Primary thumbnail generation failed, falling back to ffmpeg: $e');
    }

    return null;
  }
}
