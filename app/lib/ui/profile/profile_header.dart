import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../widgets.dart';

/// Header block at the top of a profile: avatar, display name, verified and
/// pro badges, handle, account age and about text.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = user.accountAgeDays;
    final age = _formatDays(days);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(user: user, radius: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (user.isVerified)
                      Padding(
                        padding: const EdgeInsets.only(left: 5),
                        child: Icon(
                          Icons.verified,
                          size: 17,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    if (user.isPro || user.isProPlus)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _proBadge(theme, user.isProPlus),
                      ),
                  ],
                ),
                if (user.emojiStatus.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      user.emojiStatus,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    age.isEmpty ? '@${user.handle}' : '@${user.handle}  $age',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
                if (user.about.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      user.about,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.3),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _proBadge(ThemeData theme, bool proPlus) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        proPlus ? 'PRO+' : 'PRO',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: theme.colorScheme.onPrimary,
        ),
      ),
    );
  }

  static String _formatDays(int days) {
    if (days <= 0) return '';
    final digits = '$days';
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return '$out days';
  }
}
