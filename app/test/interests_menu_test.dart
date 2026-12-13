import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/interests_page.dart';
import 'package:neingag/ui/theme/app_theme.dart';

void main() {
  testWidgets('interests panel follows the side-menu design', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          drawer: Drawer(
            child: InterestsMenu(
              selected: 'gaming',
              pinned: {'gaming'},
              custom: ['GTA6'],
              onHome: () {},
              onSelect: (_) {},
              onPin: (_) {},
              onAdd: () {},
              onRemove: (_) {},
            ),
          ),
        ),
      ),
    );

    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('Interests'), findsOneWidget);
    expect(find.text('PINNED'), findsOneWidget);
    expect(find.text('ALL INTERESTS'), findsOneWidget);
    expect(find.text('gaming'), findsOneWidget);
    expect(find.text('Add interest'), findsOneWidget);
    expect(find.byTooltip('Unpin'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('GTA6'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('GTA6'), findsOneWidget);
    expect(find.byTooltip('Remove interest'), findsOneWidget);
  });
}
