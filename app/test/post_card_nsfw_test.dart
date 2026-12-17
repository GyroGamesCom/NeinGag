import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/post_card.dart';
import 'package:neingag/ui/post_media_hero.dart';
import 'package:neingag/ui/widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _FakeApp extends AppState {
  _FakeApp(this._settings);

  final SettingsStore _settings;

  @override
  LocalDb get db => FakeLocalDb();

  @override
  Api get api => throw UnimplementedError();

  @override
  bool get isLoggedIn => false;

  @override
  SettingsStore get settings => _settings;
}

Post _nsfwPost() => Post.fromJson({
  'id': 'nsfw1',
  'type': 'Photo',
  'title': 'Sensitive post',
  'nsfw': 1,
  'images': {
    'image700': {'url': 'https://example.com/nsfw.jpg'},
  },
});

Future<void> _pumpCard(
  WidgetTester tester, {
  required bool safeBrowsing,
}) async {
  SharedPreferences.setMockInitialValues({
    'setting_safe_browsing': safeBrowsing,
  });
  final settings = SettingsStore();
  await settings.load();
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _FakeApp(settings),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PostCard(post: _nsfwPost(), trackSeen: false),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('NSFW posts render directly when safe browsing is off', (
    tester,
  ) async {
    await _pumpCard(tester, safeBrowsing: false);

    expect(find.text('NSFW — tap to reveal'), findsNothing);
    expect(find.byType(SensitivePostCover), findsNothing);
    expect(find.byType(PostMediaHero), findsOneWidget);
  });

  testWidgets('safe browsing covers NSFW posts', (tester) async {
    await _pumpCard(tester, safeBrowsing: true);

    expect(find.byType(SensitivePostCover), findsOneWidget);
    expect(find.byType(PostMediaHero), findsNothing);
  });
}
