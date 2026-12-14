import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fido/widgets/reading_anchor.dart';

void main() {
  testWidgets('source position survives narrower lines without changing text', (
    t,
  ) async {
    final viewport = GlobalKey();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var width = 400.0;
    late StateSetter resize;
    final text = List.generate(
      200,
      (i) => 'Строка $i: длинная цитата автора с отступом и > маркером.',
    ).join('\n');
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, update) {
            resize = update;
            return Center(
              child: SizedBox(
                width: width,
                height: 240,
                child: SingleChildScrollView(
                  key: viewport,
                  controller: controller,
                  child: RichText(
                    text: TextSpan(
                      text: text,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    controller.jumpTo(500);
    await t.pumpAndSettle();
    final anchor = ReadingAnchor.capture(viewport)!;
    resize(() => width = 220);
    await t.pumpAndSettle();
    anchor.restore(viewport, controller);
    await t.pumpAndSettle();
    final restored = ReadingAnchor.capture(viewport)!;
    expect(restored.text, text);
    expect(restored.character, lessThanOrEqualTo(anchor.character));
    expect(anchor.character - restored.character, lessThan(40));
    expect(controller.offset, greaterThan(500));
    expect(t.takeException(), isNull);
  });
}
