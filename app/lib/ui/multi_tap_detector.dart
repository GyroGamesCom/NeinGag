import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Groups rapid taps into single, double and triple taps.
///
/// [GestureDetector] dispatches a double tap as soon as the second tap ends,
/// so three quick taps would arrive as "double tap, then single tap". This
/// detector waits briefly after the last tap and dispatches the longest
/// sequence the user completed instead.
class MultiTapDetector extends StatefulWidget {
  const MultiTapDetector({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onTripleTap,
    this.timeout = kDoubleTapTimeout,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onTripleTap;

  /// Longest pause between two taps that still counts as one gesture.
  final Duration timeout;
  final HitTestBehavior behavior;

  @override
  State<MultiTapDetector> createState() => _MultiTapDetectorState();
}

class _MultiTapDetectorState extends State<MultiTapDetector> {
  Timer? _timer;
  int _taps = 0;

  /// Only wait for as many taps as there are handlers. Without a triple-tap
  /// handler a double tap fires immediately instead of waiting to see if a
  /// third tap follows.
  int get _maxTaps {
    if (widget.onTripleTap != null) return 3;
    if (widget.onDoubleTap != null) return 2;
    return 1;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _handleTapUp(TapUpDetails details) {
    _taps++;
    _timer?.cancel();
    if (_taps >= _maxTaps) {
      _dispatch();
    } else {
      _timer = Timer(widget.timeout, _dispatch);
    }
  }

  void _dispatch() {
    _timer?.cancel();
    _timer = null;
    final taps = _taps;
    _taps = 0;
    if (taps >= 3) {
      widget.onTripleTap?.call();
    } else if (taps == 2) {
      widget.onDoubleTap?.call();
    } else if (taps == 1) {
      widget.onTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapUp: _handleTapUp,
      child: widget.child,
    );
  }
}
