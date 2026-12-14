import 'package:fido/widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('width classes and reader panels use local logical constraints', () {
    expect(LayoutWidth.of(599), LayoutWidth.compact);
    expect(LayoutWidth.of(600), LayoutWidth.medium);
    expect(LayoutWidth.of(1023), LayoutWidth.medium);
    expect(LayoutWidth.of(1024), LayoutWidth.expanded);
    expect(splitReaderFits(599, TextScaler.noScaling), isFalse);
    expect(splitReaderFits(1023, TextScaler.noScaling), isFalse);
    expect(splitReaderFits(1024, TextScaler.noScaling), isTrue);
    expect(splitReaderFits(1440, TextScaler.noScaling), isTrue);
    expect(splitReaderFits(1440, TextScaler.linear(2)), isFalse);
    expect(splitReaderFits(2048, TextScaler.linear(2)), isTrue);
  });
  testWidgets('content fills narrow space and constrains a wide window', (
    t,
  ) async {
    for (final width in [320.0, 599.0, 600.0, 1023.0, 1024.0, 1440.0]) {
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: width,
              child: const AdaptiveContent(
                maxWidth: 400,
                child: Placeholder(key: Key('content')),
              ),
            ),
          ),
        ),
      );
      expect(
        t.getSize(find.byKey(const Key('content'))).width,
        width < 400 ? width : 400,
      );
      expect(t.takeException(), isNull);
    }
  });
}
