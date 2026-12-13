import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/cat_logo.dart';
import 'package:neingag/ui/shell/drawer_widgets.dart';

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
}
