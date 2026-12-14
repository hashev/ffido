import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A source-text position survives line reflow without changing FTN content.
class ReadingAnchor {
  final String text;
  final int occurrence, character;
  final double top;
  const ReadingAnchor(this.text, this.occurrence, this.character, this.top);

  static Iterable<RenderBox> _paragraphs(RenderObject root) sync* {
    if (root is RenderParagraph || root is RenderEditable) {
      yield root as RenderBox;
    }
    final children = <RenderObject>[];
    root.visitChildren(children.add);
    for (final child in children) {
      yield* _paragraphs(child);
    }
  }

  static String _text(RenderBox box) => switch (box) {
    RenderParagraph() => box.text.toPlainText(),
    RenderEditable() => box.text?.toPlainText() ?? '',
    _ => '',
  };

  static Offset _caret(RenderBox box, TextPosition position) => switch (box) {
    RenderParagraph() => box.getOffsetForCaret(position, Rect.zero),
    RenderEditable() => box.getLocalRectForCaret(position).topLeft,
    _ => Offset.zero,
  };

  static ReadingAnchor? capture(GlobalKey viewport) {
    final root = viewport.currentContext?.findRenderObject();
    if (root is! RenderBox || !root.attached || !root.hasSize) return null;
    final origin = root.localToGlobal(Offset.zero);
    final counts = <String, int>{};
    for (final paragraph in _paragraphs(root)) {
      if (!paragraph.hasSize) continue;
      final text = _text(paragraph);
      final occurrence = counts.update(
        text,
        (count) => count + 1,
        ifAbsent: () => 0,
      );
      final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
      if (text.isEmpty ||
          rect.bottom <= origin.dy ||
          rect.top >= origin.dy + root.size.height) {
        continue;
      }
      final point = Offset(
        rect.left + 1,
        origin.dy.clamp(rect.top, rect.bottom),
      );
      final position = switch (paragraph) {
        RenderParagraph() => paragraph.getPositionForOffset(
          paragraph.globalToLocal(point),
        ),
        RenderEditable() => paragraph.getPositionForPoint(point),
        _ => const TextPosition(offset: 0),
      };
      final caret = _caret(paragraph, position);
      return ReadingAnchor(
        text,
        occurrence,
        position.offset,
        paragraph.localToGlobal(caret).dy - origin.dy,
      );
    }
    return null;
  }

  void restore(GlobalKey viewport, ScrollController controller) {
    final root = viewport.currentContext?.findRenderObject();
    if (root is! RenderBox ||
        !root.attached ||
        !root.hasSize ||
        !controller.hasClients) {
      return;
    }
    var count = 0;
    for (final paragraph in _paragraphs(root)) {
      if (_text(paragraph) != text || count++ != occurrence) {
        continue;
      }
      final caret = _caret(paragraph, TextPosition(offset: character));
      final delta =
          paragraph.localToGlobal(caret).dy -
          root.localToGlobal(Offset.zero).dy -
          top;
      final position = controller.position;
      controller.jumpTo(
        (controller.offset + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      return;
    }
  }
}

/// Message IDs disambiguate equal subjects and survive lazy-list reflow.
class MessageListAnchor {
  final String id;
  final double top;
  const MessageListAnchor(this.id, this.top);

  static MessageListAnchor? capture(
    GlobalKey viewport,
    Map<String, GlobalKey> rows,
  ) {
    final box = viewport.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero).dy;
    for (final entry in rows.entries) {
      final row = entry.value.currentContext?.findRenderObject();
      if (row is! RenderBox || !row.attached || !row.hasSize) continue;
      final top = row.localToGlobal(Offset.zero).dy - origin;
      if (top + row.size.height > 0 && top < box.size.height) {
        return MessageListAnchor(entry.key, top);
      }
    }
    return null;
  }

  Future<void> restore(
    GlobalKey viewport,
    ScrollController controller,
    Map<String, GlobalKey> rows,
    List<String> order,
    bool Function() active,
  ) async {
    final index = order.indexOf(id);
    if (index < 0) return;
    var lower = 0.0;
    double? upper;
    // Seek by index only when reflow removed the anchor from the lazy viewport.
    // This never fetches another page, and user input cancels the seek.
    for (var step = 0; step < order.length.bitLength + 12; step++) {
      if (!active() || !controller.hasClients) return;
      final box = viewport.currentContext?.findRenderObject();
      final row = rows[id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      if (row is RenderBox && row.attached && row.hasSize) {
        final delta =
            row.localToGlobal(Offset.zero).dy -
            box.localToGlobal(Offset.zero).dy -
            top;
        controller.jumpTo(
          (controller.offset + delta).clamp(
            0,
            controller.position.maxScrollExtent,
          ),
        );
        return;
      }
      final built = [
        for (var i = 0; i < order.length; i++)
          if (rows[order[i]]?.currentContext != null) i,
      ];
      if (built.isEmpty) return;
      final maximum = controller.position.maxScrollExtent;
      if (index < built.first) {
        upper = controller.offset;
      } else {
        lower = controller.offset;
        upper = maximum;
      }
      final next = (lower + upper) / 2;
      if ((next - controller.offset).abs() < .5) return;
      controller.jumpTo(next.clamp(0, maximum));
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
  }
}
