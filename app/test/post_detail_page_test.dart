import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/fullscreen_media_page.dart';
import 'package:neingag/ui/post_detail_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _FakeApi extends Api {
  _FakeApi(super.prefs);

  @override
  Future<CommentPage> comments(Post post, {String? cursor}) async =>
      const CommentPage([], null);
}

class _FakeAppState extends AppState {
  _FakeAppState(this._settings, this._api);

  final SettingsStore _settings;
  final Api _api;

  @override
  SettingsStore get settings => _settings;

  @override
  Api get api => _api;

  @override
  LocalDb get db => FakeLocalDb();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Post photo(String id, {String? title}) => Post.fromJson({
    'id': id,
    'type': 'Photo',
    'title': title ?? 'post $id',
    'images': {
      'image700': {'url': 'https://example.com/$id.jpg'},
    },
  });

  testWidgets('the post viewer swipes through several posts in a row', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'setting_swipe_next_post': true});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final posts = [photo('a'), photo('b'), photo('c'), photo('d')];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(
            post: posts.first,
            siblings: posts,
            initiallyExpanded: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('post a'), findsOneWidget);
    final center = tester.getCenter(find.byType(PostDetailPage));
    for (final next in ['post b', 'post c', 'post d']) {
      await tester.dragFrom(center, const Offset(-140, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(next), findsOneWidget);
    }
  });

  testWidgets('double-tap on fullscreen media opens it zoomed in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final post = photo('a');

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(post: post, initiallyExpanded: true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final center = tester.getCenter(find.byType(PostDetailPage));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(FullscreenMediaPage), findsOneWidget);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(
      controller.value.getMaxScaleOnAxis(),
      closeTo(FullscreenMediaPage.zoomedPhotoScale, 0.01),
    );
  });

  testWidgets('fullscreen media title wraps instead of truncating', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'setting_fullscreen_overlay': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    const title =
        'A very long post title that should wrap across several lines above '
        'the fullscreen media so every word stays readable instead of being '
        'cut off with an ellipsis';
    final post = photo('a', title: title);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(post: post, initiallyExpanded: true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final text = tester.widget<Text>(find.text(title));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.getSize(find.text(title)).height, greaterThan(30));
    expect(tester.takeException(), isNull);
  });
}
