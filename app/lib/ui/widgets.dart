import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/image_cache.dart';
import '../core/links.dart';
import '../core/log.dart';
import '../models/models.dart';

class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.user,
    this.radius = 18,
    this.light = false,
  });

  final AppUser? user;
  final double radius;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final url = user?.avatarUrl ?? '';
    final bg = light
        ? Colors.white24
        : Theme.of(context).colorScheme.surfaceContainerHighest;
    if (url.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bg,
        child: Icon(
          Icons.person,
          size: radius,
          color: light ? Colors.white : null,
        ),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      backgroundImage: CachedNetworkImageProvider(
        url,
        cacheManager: AppImageCache.manager,
      ),
    );
  }
}

/// Text that renders URLs as tappable links.
///
/// Tapping a link opens it in the system browser. Links without a scheme are
/// treated as `https://` links.
class LinkText extends StatefulWidget {
  const LinkText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  final _recognizers = <TapGestureRecognizer>[];
  List<InlineSpan> _spans = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(LinkText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _rebuildSpans();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _rebuildSpans() {
    _disposeRecognizers();

    final baseStyle = widget.style ?? DefaultTextStyle.of(context).style;
    final accent = Theme.of(context).colorScheme.primary;
    final linkStyle = baseStyle.copyWith(
      color: accent,
      decoration: TextDecoration.underline,
      decorationColor: accent,
    );

    _spans = [
      for (final segment in splitTextLinks(widget.text))
        if (segment.url == null)
          TextSpan(text: segment.text)
        else
          _linkSpan(segment.text, segment.url!, linkStyle),
    ];
  }

  TextSpan _linkSpan(String text, String url, TextStyle style) {
    final recognizer = TapGestureRecognizer()..onTap = () => _open(url);
    _recognizers.add(recognizer);
    return TextSpan(text: text, style: style, recognizer: recognizer);
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) _showError(url);
    } catch (e) {
      logError('Failed to open link: $e');
      if (mounted) _showError(url);
    }
  }

  void _showError(String url) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text('Could not open $url')));
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(style: widget.style, children: _spans),
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      overflow: widget.overflow ?? TextOverflow.clip,
    );
  }
}

class CountText extends StatelessWidget {
  const CountText(this.value, {super.key, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(short(value), style: style ?? const TextStyle(fontSize: 13));
  }

  static String short(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}m';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cover shown instead of NSFW media while the account's Safe browsing mode
/// is on. The media is not revealed inline; turning the setting off (here or
/// in Settings) restores the normal NSFW reveal gate.
class SensitivePostCover extends StatelessWidget {
  const SensitivePostCover({super.key, required this.onTurnOff, this.height});

  final Future<void> Function() onTurnOff;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: height,
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shield_outlined,
            size: 36,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 8),
          Text(
            'Sensitive post covered',
            style: theme.textTheme.titleSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Safe browsing mode is on',
            style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => onTurnOff(),
            child: const Text('Turn off safe browsing mode'),
          ),
        ],
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TagWrap extends StatelessWidget {
  const TagWrap({super.key, required this.tags, this.onTap});

  final List<String> tags;
  final void Function(String tag)? onTap;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 5,
        runSpacing: 4,
        children: [
          for (final tag in tags.take(6))
            _TagPill(
              label: tag,
              onTap: onTap == null ? null : () => onTap!(tag),
            ),
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(999);
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              height: 1.15,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// Asks the user to confirm a destructive action before it runs.
///
/// Returns `false` when the dialog is dismissed, so callers can use the result
/// directly as a guard.
Future<bool> confirmDestructiveAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  String cancelLabel = 'Cancel',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return confirmed == true && context.mounted;
}

/// Waits for a just-closed bottom sheet to finish sliding away.
///
/// The future returned by `showModalBottomSheet` completes as soon as the pop
/// starts, not when the route is gone, so the caller resumes while the sheet is
/// still animating out. Presenting a platform screen in that window is racy:
/// on iOS the out-of-process photo picker (`PHPickerViewController`) can appear
/// on top of the still-dismissing sheet and then swallow every touch, leaving
/// it stuck. Media pickers therefore wait a beat before asking for one.
Future<void> waitForModalSheetDismissal() =>
    Future<void>.delayed(const Duration(milliseconds: 250));
