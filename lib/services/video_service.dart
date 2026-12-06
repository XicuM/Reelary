import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:path/path.dart' as path;

class VideoService {
  /// Generates a thumbnail from a video file
  Future<String?> generateThumbnail(String videoPath) async {
    final appDir = await getApplicationDocumentsDirectory();
    final thumbnailDir = Directory('${appDir.path}/thumbnails');

    if (!await thumbnailDir.exists()) {
      await thumbnailDir.create(recursive: true);
    }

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
        final thumbnail = await VideoThumbnail.thumbnailFile(
          video: videoPath,
          thumbnailPath: thumbnailPath,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 800,
          quality: 85,
          timeMs: 1000,
        );
        if (thumbnail != null) {
          return thumbnail;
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
