@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/widgets/choice_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, List<Widget> items) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChoiceSheet(title: 'Pick one', items: items)),
      ),
    );
  }

  testWidgets('shows the title and every item label', (tester) async {
    await pump(tester, [
      ChoiceSheetItem(icon: const Text('A'), label: 'First', onTap: () {}),
      ChoiceSheetItem(icon: const Text('B'), label: 'Second', onTap: () {}),
    ]);

    expect(find.text('Pick one'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('tapping an item runs its callback once', (tester) async {
    var taps = 0;
    await pump(tester, [
      ChoiceSheetItem(
          icon: const Text('A'), label: 'First', onTap: () => taps++),
    ]);

    await tester.tap(find.text('First'));
    await tester.pump();

    expect(taps, 1);
  });

  testWidgets('item exposes a single semantics label', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, [
      ChoiceSheetItem(icon: const Text('A'), label: 'First', onTap: () {}),
    ]);

    expect(find.bySemanticsLabel('First'), findsOneWidget);
    handle.dispose();
  });
}
