import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/cat_logo.dart';
import 'package:neingag/ui/shell/drawer_widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets('the cat logo opens the drawer instead of a hamburger', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            leading: const CatMenuButton(),
            title: const Text('Interests'),
          ),
          drawer: const Drawer(child: Text('menu')),
          body: const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.byType(CatLogo), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byTooltip('Menu'), findsOneWidget);

    await tester.tap(find.byType(CatLogo));
    await tester.pumpAndSettle();
    expect(find.text('menu'), findsOneWidget);
  });

  testWidgets('the drawer shows the app version', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'NeinGag',
      packageName: 'com.gyrogames.neingag',
      version: '1.1.0',
      buildNumber: '2',
      buildSignature: '',
    );

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DrawerVersionLabel())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Version 1.1.0 (2)'), findsOneWidget);
  });
}
