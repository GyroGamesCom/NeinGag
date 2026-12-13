import 'package:flutter/material.dart';

/// Shows the editor used to replace a comment or reply.
///
/// 9GAG has no edit endpoint, so the copy explains that saving deletes the old
/// comment and posts the new text as a separate comment. Returns the trimmed
/// new text, or `null` when the dialog is dismissed.
Future<String?> showEditCommentDialog(
  BuildContext context, {
  required String initialText,
  required bool hasReplies,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) =>
        _EditCommentDialog(initialText: initialText, hasReplies: hasReplies),
  );
}

class _EditCommentDialog extends StatefulWidget {
  const _EditCommentDialog({
    required this.initialText,
    required this.hasReplies,
  });

  final String initialText;
  final bool hasReplies;

  @override
  State<_EditCommentDialog> createState() => _EditCommentDialogState();
}

class _EditCommentDialogState extends State<_EditCommentDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  )..selection = TextSelection.collapsed(offset: widget.initialText.length);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canSave => _controller.text.trim().isNotEmpty;

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Edit comment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Write your comment…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.hasReplies
                  ? '9GAG cannot edit comments in place. Saving will delete '
                        'this text, keep the thread with its replies as '
                        '[deleted], and post your new text as a new comment. '
                        'Votes and replies stay with the old comment.'
                  : '9GAG cannot edit comments in place. Saving will delete '
                        'this comment and post your new text as a new comment. '
                        'Its votes will not carry over.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: _canSave ? _submit : null,
          child: const Text('Delete & repost'),
        ),
      ],
    );
  }
}
