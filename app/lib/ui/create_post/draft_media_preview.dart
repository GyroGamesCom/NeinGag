import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../core/log.dart';

/// Image/video preview with a replace button. Videos are shown paused on the
/// first frame and can be played inline.
class DraftMediaPreview extends StatefulWidget {
  const DraftMediaPreview({
    super.key,
    required this.file,
    required this.isVideo,
    required this.onChange,
    this.onDuration,
  });

  final XFile file;
  final bool isVideo;
  final VoidCallback onChange;
  final ValueChanged<Duration>? onDuration;

  @override
  State<DraftMediaPreview> createState() => _DraftMediaPreviewState();
}

class _DraftMediaPreviewState extends State<DraftMediaPreview> {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    if (widget.isVideo) _initVideo();
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.file(File(widget.file.path));
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _ready = true);
      widget.onDuration?.call(controller.value.duration);
      controller.addListener(_onVideoState);
    } catch (e) {
      // The upload can still proceed even if the local preview cannot decode
      // the file.
      logError('Failed to initialize draft video: $e');
    }
  }

  void _onVideoState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      controller.removeListener(_onVideoState);
      controller.dispose();
    }
    super.dispose();
  }

  void _toggle() {
    final controller = _controller;
    if (controller == null || !_ready) return;
    setState(() {
      if (controller.value.isPlaying) {
        controller.pause();
      } else {
        controller.play();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          if (widget.isVideo)
            _buildVideo(context)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: Image.file(
                File(widget.file.path),
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  height: 220,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: Icon(Icons.broken_image, size: 48),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Replace media',
                onPressed: widget.onChange,
                icon: const Icon(Icons.swap_horiz, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideo(BuildContext context) {
    final controller = _controller;
    if (controller == null || !_ready) {
      return Container(
        height: 220,
        color: Colors.black,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final duration = controller.value.duration;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio > 0
            ? controller.value.aspectRatio
            : 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: Center(child: VideoPlayer(controller)),
            ),
            GestureDetector(
              onTap: _toggle,
              behavior: HitTestBehavior.opaque,
              child: AnimatedOpacity(
                opacity: controller.value.isPlaying ? 0 : 1,
                duration: const Duration(milliseconds: 150),
                child: const Center(
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.black54,
                    child: Icon(
                      Icons.play_arrow,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _formatDuration(duration),
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
