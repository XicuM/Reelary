import 'dart:io';
import 'package:flutter/material.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

class VideoPlayerScreen extends StatefulWidget {
  final String videoPath;
  final String title;

  const VideoPlayerScreen({
    super.key,
    required this.videoPath,
    required this.title,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _videoPlayerController;
  ChewieController? _chewieController;
  bool _isInitialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      _openInDefaultApp();
    } else {
      _initializePlayer();
    }
  }

  Future<void> _openInDefaultApp() async {
    try {
      final file = File(widget.videoPath);
      if (!await file.exists()) {
        if (mounted) setState(() => _error = 'Video file not found');
        return;
      }

      final uri = Uri.file(widget.videoPath);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        // Close the screen after opening the video
        if (mounted) {
          Navigator.of(context).pop();
        }
      } else {
        if (mounted) setState(() => _error = 'Cannot open video in default app');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Error opening video: $e');
    }
  }

  Future<void> _initializePlayer() async {
    try {
      final file = File(widget.videoPath);
      if (!await file.exists()) {
        if (mounted) setState(() => _error = 'Video file not found');
        return;
      }

      final controller = VideoPlayerController.file(file);
      _videoPlayerController = controller;
      await controller.initialize();
      // Left before it loaded: dispose already released the controller.
      if (!mounted) return;

      _chewieController = ChewieController(
        videoPlayerController: controller,
        aspectRatio: controller.value.aspectRatio,
        autoPlay: true,
        looping: true,
        errorBuilder: (context, errorMessage) {
          return Center(
            child: Text(
              errorMessage,
              style: const TextStyle(color: Colors.white),
            ),
          );
        },
      );

      if (mounted) setState(() => _isInitialized = true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Error loading video: $e');
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoPlayerController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      backgroundColor: Colors.black,
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.red,
                      size: 64,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            : !_isInitialized
                ? const CircularProgressIndicator()
                : _chewieController != null
                    ? Chewie(controller: _chewieController!)
                    : const CircularProgressIndicator(),
      ),
    );
  }
}
