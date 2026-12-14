import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';

void main() {
  test('parses a grouped comment upvote notification', () {
    final item = NotificationItem.fromJson({
      'id': 'ni_1',
      'type': 'COMMENT_UPVOTE',
      'timestamp': '1797105356',
      'isRead': false,
      'message': 'it_always_was and oxy_toxy upvoted your comment.',
      'wrap_message': '[it_always_was] and [oxy_toxy] upvoted your comment.',
      'users': [
        {'accountId': '33892779', 'loginName': 'it_always_was'},
        {'accountId': '1821793', 'loginName': 'oxy_toxy'},
      ],
      'suppData': {
        'commentId': 'c_179710467185392924',
        'commentMessage': 'Nice one',
        'totalCount': 2,
      },
      'post': {
        'id': 'ap1qpBn',
        'url': 'http://9gag.com/gag/ap1qpBn',
        'title': 'Hauntingly beautiful merman.',
        'type': 'Animated',
        'images': {
          'image700': {'url': 'https://example.com/a.jpg'},
        },
      },
    });

    expect(item.id, 'ni_1');
    expect(item.type, 'COMMENT_UPVOTE');
    expect(item.timestamp, 1797105356);
    expect(item.isRead, isFalse);
    expect(item.wrapMessage, contains('[it_always_was]'));
    expect(item.users.map((user) => user.loginName), [
      'it_always_was',
      'oxy_toxy',
    ]);
    expect(item.commentId, 'c_179710467185392924');
    expect(item.commentMessage, 'Nice one');
    expect(item.totalCount, 2);
    expect(item.opensComment, isTrue);
    expect(item.post?.id, 'ap1qpBn');
    expect(item.post?.imageUrl, 'https://example.com/a.jpg');
    expect(item.avatarUrl, '');
    expect(item.isMention, isFalse);
  });

  test('detects mention notifications and falls back to the plain message', () {
    final item = NotificationItem.fromJson({
      'id': 'ni_2',
      'type': 'COMMENT_MENTION',
      'timestamp': 1797105356,
      'isRead': true,
      'message': 'someone mentioned you',
      'suppData': {},
      'users': <Map<String, dynamic>>[],
    });

    expect(item.isMention, isTrue);
    expect(item.wrapMessage, 'someone mentioned you');
    expect(item.isRead, isTrue);
    expect(item.opensComment, isFalse);
    expect(item.avatarUrl, '');
  });

  test('parses notification pagination', () {
    final page = NotificationsPageData.fromData({
      'items': [
        {'id': 'ni_1', 'type': 'UPVOTE', 'timestamp': 1},
        {'id': 'ni_2', 'type': 'COMMENT', 'timestamp': 2},
      ],
      'nextKey': 'next_key',
      'didEndOfList': 0,
    });

    expect(page.items.length, 2);
    expect(page.items.first.type, 'UPVOTE');
    expect(page.nextKey, 'next_key');
    expect(page.didEndOfList, isFalse);
    expect(page.hasMore, isTrue);
    expect(page.hasUnread, isTrue);
  });

  test('reports no unread notifications when the page is empty or read', () {
    expect(const NotificationsPageData(items: []).hasUnread, isFalse);
    final read = NotificationsPageData.fromData({
      'items': [
        {'id': 'ni_1', 'type': 'UPVOTE', 'timestamp': 1, 'isRead': true},
      ],
      'didEndOfList': 1,
    });
    expect(read.hasUnread, isFalse);
  });
}
