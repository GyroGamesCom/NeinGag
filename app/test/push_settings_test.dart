import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/api_models.dart';

void main() {
  test('parses push categories and normalises numeric states', () {
    final data = UserPushSettings.fromData({
      'types': {
        'COMMENT': 'Comments',
        'UPVOTE': 'Upvotes',
        'INVALID': 4,
        'BLANK': '   ',
      },
      'settings': {
        'COMMENT': 1,
        'UPVOTE': '0',
        'MENTION': true,
        'OTHER': 'something else',
      },
    });

    expect(data.types, {'COMMENT': 'Comments', 'UPVOTE': 'Upvotes'});
    expect(data.settings, {
      'COMMENT': 1,
      'UPVOTE': 0,
      'MENTION': 1,
      'OTHER': 0,
    });
  });

  test('handles a response without types or settings', () {
    final data = UserPushSettings.fromData({});

    expect(data.types, isEmpty);
    expect(data.settings, isEmpty);
  });
}
