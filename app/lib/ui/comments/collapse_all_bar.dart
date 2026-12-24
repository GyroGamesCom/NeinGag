import 'package:flutter/material.dart';

/// Folds every top-level comment into a single row, or opens them again.
class CollapseAllBar extends StatelessWidget {
  const CollapseAllBar({
    super.key,
    required this.allCollapsed,
    required this.onChanged,
  });

  /// Whether every loaded top-level comment is folded already.
  final bool allCollapsed;

  /// Called with whether the comments should be folded.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(48, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () => onChanged(!allCollapsed),
        icon: Icon(
          allCollapsed ? Icons.unfold_more : Icons.unfold_less,
          size: 18,
        ),
        label: Text(
          allCollapsed ? 'Expand all' : 'Collapse all',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
