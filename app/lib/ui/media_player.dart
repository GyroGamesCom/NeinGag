import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/image_cache.dart';
import '../core/log.dart';

/// The live player behind one video URL, shared by every surface that shows it.
///
/// A feed card and the fullscreen viewer attach to the same controller, so
/// opening the viewer is a pure hand-off: the stream keeps its position and
/// playback state and never has to load again.
class SharedVideoController {
  SharedVideoController._(this.url)
    : controller = VideoPlayerController.networkUrl(Uri.parse(url));

  final String url;
  final VideoPlayerController controller;

  Future<void>? _initializing;
  bool _configured = false;
  int _surfaces = 0;
  bool _disposed = false;

  /// Loads the stream if this is the first surface to attach.
  Future<void> initialize() {
    if (controller.value.isInitialized) return Future<void>.value();
    return _initializing ??= controller.initialize();
  }

  /// Returns true exactly once, right after the stream became ready, so the
  /// loop mode and start position are applied a single time.
  bool claimInitialConfiguration() {
    if (_configured) return false;
    _configured = true;
    return true;
  }
}

/// Keeps one live [SharedVideoController] per video URL and disposes it when
/// the last surface lets go. Because the fullscreen viewer attaches to the
/// feed card's controller, handing a playing video over to it never pauses,
/// seeks or re-buffers the stream.
class VideoPlayback {
  VideoPlayback._();

  static final Map<String, SharedVideoController> _controllers = {};
  static final Set<GagVideoPlayerState> _mounted = {};

  static void register(GagVideoPlayerState player) => _mounted.add(player);

  static void unregister(GagVideoPlayerState player) => _mounted.remove(player);

  static SharedVideoController attach(String url) {
    final existing = _controllers[url];
    if (existing != null) {
      existing._surfaces++;
      return existing;
    }
    final created = SharedVideoController._(url);
    created._surfaces = 1;
    _controllers[url] = created;
    return created;
  }

  static void detach(SharedVideoController shared) {
    if (shared._disposed) return;
    shared._surfaces--;
    if (shared._surfaces > 0) return;
    shared._disposed = true;
    if (identical(_controllers[shared.url], shared)) {
      _controllers.remove(shared.url);
    }
    shared.controller.dispose();
  }

  /// Stops [controller] when the surface that just closed was the only one
  /// still asking for playback. A feed card that handed its playing video to
  /// the viewer keeps it running; a card that was already paused (for example
  /// behind a profile page) lets the audio stop with the viewer.
  static void pauseIfUnwanted(VideoPlayerController? controller) {
    if (controller == null) return;
    for (final player in _mounted) {
      if (identical(player._controller, controller) && player._wantsPlay) {
        return;
      }
    }
    controller.pause();
  }
}

/// A self-contained video/GIF surface with play/pause, elapsed time and a
/// draggable seek bar. Parent rebuilds (for example when comment scroll state
/// changes) never restart it, and every surface showing the same URL shares
/// one live controller, so handing the video to the fullscreen viewer is
/// seamless.
class GagVideoPlayer extends StatefulWidget {
  const GagVideoPlayer({
    super.key,
    required this.url,
    this.autoPlay = true,
    this.soundEnabled = false,
    this.loop = false,
    this.showControls = true,
    this.fallbackImageUrl,
    this.initialPosition,
    this.onDoubleTap,
    this.onTap,
    this.onToggleSound,
    this.onFullscreen,
    this.onPositionChanged,
    this.feedMode = false,
    this.safeBottom = false,
    this.interceptTaps = true,
  });

  final String url;
  final bool autoPlay;

  /// Whether audio should be audible. Shared controllers keep this in sync
  /// across every surface showing the same video.
  final bool soundEnabled;
  final bool loop;
  final bool showControls;
  final String? fallbackImageUrl;
  final Duration? initialPosition;
  final VoidCallback? onDoubleTap;

  /// When set, tapping the video surface calls this instead of toggling
  /// playback. The central play button still toggles playback.
  final VoidCallback? onTap;

  /// Toggles the shared video sound state. When provided, the controls show a
  /// speaker button whose icon reflects [soundEnabled].
  final VoidCallback? onToggleSound;
  final VoidCallback? onFullscreen;
  final ValueChanged<Duration>? onPositionChanged;

  /// Feed players register with [FeedVideoPlayback], which makes sure only one
  /// inline video plays at a time.
  final bool feedMode;

  /// Use the device's bottom safe-area inset below the controls (fullscreen).
  final bool safeBottom;

  /// When false, the parent handles single/double taps on the video surface.
  final bool interceptTaps;

  @override
  State<GagVideoPlayer> createState() => GagVideoPlayerState();
}

class GagVideoPlayerState extends State<GagVideoPlayer> {
  SharedVideoController? _shared;
  VideoPlayerController? _controller;
  bool _listening = false;
  bool _initialized = false;
  bool _failed = false;
  bool _resumeAfterSeek = false;
  bool _wantsPlay = false;
  double? _dragValue;

  VideoPlayerController? get controller => _controller;
  bool get isPlaying => _controller?.value.isPlaying ?? false;
  Duration get position => _controller?.value.position ?? Duration.zero;

  double get _volume => widget.soundEnabled ? 1.0 : 0.0;

  @override
  void initState() {
    super.initState();
    if (widget.feedMode) FeedVideoPlayback.register(this);
    VideoPlayback.register(this);
    _wantsPlay = widget.autoPlay;
    final shared = VideoPlayback.attach(widget.url);
    _shared = shared;
    _controller = shared.controller;
    if (shared.controller.value.isInitialized) {
      // A feed video is being handed over to the fullscreen viewer: keep the
      // exact frame and playback state that is already on screen.
      shared.controller.setVolume(_volume);
      _listen();
      _initialized = true;
      if (_wantsPlay && !shared.controller.value.isPlaying) play();
    } else {
      _open(shared);
    }
  }

  @override
  void didUpdateWidget(covariant GagVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.soundEnabled != widget.soundEnabled) {
      final controller = _controller;
      if (controller != null && controller.value.isInitialized) {
        controller.setVolume(_volume);
      }
    }
  }

  void _listen() {
    if (_listening) return;
    _controller?.addListener(_notifyPosition);
    _listening = true;
  }

  Future<void> _open(SharedVideoController shared) async {
    final controller = shared.controller;
    try {
      await shared.initialize();
      if (!mounted) return;
      if (shared.claimInitialConfiguration()) {
        await controller.setLooping(widget.loop);
        final start = widget.initialPosition;
        if (start != null && start > Duration.zero) {
          await controller.seekTo(start);
        }
      }
      if (!mounted) return;
      await controller.setVolume(_volume);
      if (!mounted) return;
      _listen();
      setState(() => _initialized = true);
      if (_wantsPlay) {
        if (widget.feedMode) FeedVideoPlayback.activate(this);
        await controller.play();
      }
    } catch (e) {
      logError('Failed to play video: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    VideoPlayback.unregister(this);
    if (widget.feedMode) FeedVideoPlayback.unregister(this);
    if (_listening) {
      _controller?.removeListener(_notifyPosition);
      _listening = false;
    }
    final controller = _controller;
    final shared = _shared;
    _shared = null;
    _controller = null;
    if (shared != null) {
      final remaining = shared._surfaces - 1;
      VideoPlayback.detach(shared);
      // With another surface still attached, do not leave audio running after
      // the viewer closes unless that surface asked for playback.
      if (remaining > 0) VideoPlayback.pauseIfUnwanted(controller);
    }
    super.dispose();
  }

  void _notifyPosition() {
    final callback = widget.onPositionChanged;
    final current = _controller?.value.position;
    if (callback != null && current != null) callback(current);
  }

  void pause() {
    _wantsPlay = false;
    _controller?.pause();
  }

  Future<void> play() async {
    _wantsPlay = true;
    if (widget.feedMode) FeedVideoPlayback.activate(this);
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      await controller.play();
    }
  }

  Future<void> seekTo(Duration value) async => _controller?.seekTo(value);

  Future<void> togglePlay() => _togglePlay();

  Future<void> _togglePlay() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final value = controller.value;
    if (value.isPlaying) {
      pause();
    } else {
      if (value.duration > Duration.zero && value.position >= value.duration) {
        await controller.seekTo(Duration.zero);
      }
      await play();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _fallback(context);
    final controller = _controller;
    if (!_initialized || controller == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (widget.fallbackImageUrl != null)
            CachedNetworkImage(
              cacheManager: AppImageCache.manager,
              imageUrl: widget.fallbackImageUrl!,
              fit: BoxFit.contain,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          const Center(child: CircularProgressIndicator()),
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio == 0
                      ? 16 / 9
                      : controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              ),
              if (widget.interceptTaps)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap ?? _togglePlay,
                  onDoubleTap: widget.onDoubleTap,
                  child: const SizedBox.expand(),
                ),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  if (value.isPlaying) return const SizedBox.shrink();
                  return Center(
                    child: IgnorePointer(
                      ignoring: widget.onTap == null,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onTap == null ? null : _togglePlay,
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.black45,
                            shape: BoxShape.circle,
                          ),
                          padding: const EdgeInsets.all(16),
                          child: const Icon(
                            Icons.play_arrow,
                            color: Colors.white,
                            size: 44,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        if (widget.showControls) _controls(controller),
      ],
    );
  }

  Widget _fallback(BuildContext context) {
    if (widget.fallbackImageUrl != null) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: CachedNetworkImage(
            cacheManager: AppImageCache.manager,
            imageUrl: widget.fallbackImageUrl!,
            fit: BoxFit.contain,
            placeholder: (_, __) => const CircularProgressIndicator(),
            errorWidget: (_, __, ___) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white,
              size: 42,
            ),
          ),
        ),
      );
    }
    return const ColoredBox(
      color: Colors.black,
      child: Center(
        child: Icon(Icons.videocam_off_outlined, color: Colors.white, size: 42),
      ),
    );
  }

  Widget _controls(VideoPlayerController controller) {
    final controls = ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final durationMs = value.duration.inMilliseconds.toDouble();
        final max = durationMs <= 0 ? 1.0 : durationMs;
        final current = (_dragValue ?? value.position.inMilliseconds.toDouble())
            .clamp(0.0, max);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 22,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 12,
                  ),
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white38,
                  thumbColor: Colors.white,
                ),
                child: Slider(
                  min: 0,
                  max: max,
                  value: current,
                  onChangeStart: durationMs <= 0
                      ? null
                      : (v) {
                          _resumeAfterSeek = value.isPlaying;
                          controller.pause();
                          setState(() => _dragValue = v);
                        },
                  onChanged: durationMs <= 0
                      ? null
                      : (v) {
                          setState(() => _dragValue = v);
                          controller.seekTo(Duration(milliseconds: v.round()));
                        },
                  onChangeEnd: durationMs <= 0
                      ? null
                      : (v) async {
                          await controller.seekTo(
                            Duration(milliseconds: v.round()),
                          );
                          if (!mounted) return;
                          setState(() => _dragValue = null);
                          if (_resumeAfterSeek) await controller.play();
                        },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
              child: Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _togglePlay,
                    icon: Icon(
                      value.isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  Text(
                    '${formatDuration(value.position)} / ${formatDuration(value.duration)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  if (widget.onToggleSound != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onToggleSound,
                      icon: Icon(
                        widget.soundEnabled
                            ? Icons.volume_up
                            : Icons.volume_off,
                        color: Colors.white,
                        size: 22,
                      ),
                      tooltip: widget.soundEnabled
                          ? 'Mute video sound'
                          : 'Unmute video sound',
                    ),
                  if (widget.onFullscreen != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onFullscreen,
                      icon: const Icon(
                        Icons.fullscreen,
                        color: Colors.white,
                        size: 22,
                      ),
                      tooltip: 'Fullscreen',
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
    return ColoredBox(
      color: Colors.black,
      child: widget.safeBottom
          ? SafeArea(top: false, child: controls)
          : controls,
    );
  }
}

/// Keeps inline feed videos from talking over each other.
class FeedVideoPlayback {
  static final Set<GagVideoPlayerState> _players = {};

  static void register(GagVideoPlayerState player) => _players.add(player);

  static void unregister(GagVideoPlayerState player) => _players.remove(player);

  static void activate(GagVideoPlayerState player) {
    for (final other in _players.toList()) {
      if (other == player) continue;
      // Two surfaces can share one live controller (for example the feed card
      // behind the fullscreen viewer); pausing one would pause the other.
      if (identical(other.controller, player.controller)) continue;
      other.pause();
    }
  }

  static void pauseAll() {
    for (final player in _players.toList()) {
      player.pause();
    }
  }
}

String formatDuration(Duration value) {
  final total = value.inSeconds < 0 ? 0 : value.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final two = seconds.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${minutes.toString().padLeft(2, '0')}:$two';
  return '$minutes:$two';
}
