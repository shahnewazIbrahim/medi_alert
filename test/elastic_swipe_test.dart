import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_alert/widgets/elastic.dart';

void main() {
  testWidgets('armed swipe asks for confirmation', (tester) async {
    var confirmCalls = 0;
    var deleted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ElasticSwipeToDelete(
            confirm: () async {
              confirmCalls++;
              return true;
            },
            onDeleted: () => deleted = true,
            child: const ColoredBox(color: Colors.grey, child: SizedBox(height: 80, width: double.infinity, child: Text('card'))),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(const Offset(300, 40));
    for (var i = 0; i < 16; i++) {
      await gesture.moveBy(const Offset(-12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(confirmCalls, 1);
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
  });

  testWidgets('short drag springs back without confirmation', (tester) async {
    var confirmCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ElasticSwipeToDelete(
            confirm: () async {
              confirmCalls++;
              return true;
            },
            onDeleted: () {},
            child: const ColoredBox(color: Colors.grey, child: SizedBox(height: 80, width: double.infinity, child: Text('card'))),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(const Offset(300, 40));
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(confirmCalls, 0);
  });
}
