import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fido/api/api_exceptions.dart';
import 'package:fido/api/generated/ffido/v1/ffido.pb.dart' as wire;
import 'package:fido/pages/message_screen.dart';
import 'package:fido/repositories/message_repository.dart';

import '../support/fake_transport.dart';

import 'package:fido/widgets/uue_body.dart';
import 'package:fido/widgets/reading_anchor.dart';
import 'package:fido/widgets/adaptive_layout.dart';

wire.Message row(String id) =>
    wire.Message(id: id, subject: 'Тема $id', body: 'Тело $id');
Widget screen(FakeTransport api) => MaterialApp(
  home: MessageScreen(
    conferenceId: 'echo',
    conferenceName: 'Эха',
    conferenceDescription: '',
    canRead: true,
    canPost: true,
    repository: MessageRepository(api),
  ),
);
Future<void> tap(WidgetTester tester, String text) async {
  if (find.text(text).evaluate().isEmpty && text == 'Цепочка сообщений') {
    await tester.ensureVisible(find.text('Действия письма'));
    await tester.tap(find.text('Действия письма'));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('navigation crosses pages, preserves order and returns to list', (
    tester,
  ) async {
    final api = FakeTransport()
      ..messages = (r) async => wire.ListMessagesResponse(
        messages: [row(r.page.offset.toInt() == 0 ? 'g#42' : 'g#99')],
        hasMore: r.page.offset.toInt() == 0,
      );
    api.message = (r) async => row(r.messageId);
    addTearDown(api.dispose);
    await tester.pumpWidget(screen(api));
    await tester.pumpAndSettle();
    await tap(tester, 'Тема g#42');
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Предыдущее'))
          .onPressed,
      isNull,
    );
    await tap(tester, 'Следующее');
    expect(find.text('Тело g#99'), findsOneWidget);
    expect(
      api.calls.whereType<wire.ListMessagesRequest>().last.page.offset.toInt(),
      1,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Следующее'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Предыдущее'))
          .onPressed,
      isNull,
    ); // Уже прочитанное письмо доступно через ручной выбор в списке.

    await tap(tester, 'К списку');
    expect(find.text('Тема g#99'), findsOneWidget);
  });
  testWidgets(
    'failed detail keeps current letter and retries without parallel calls',
    (tester) async {
      final pending = Completer<wire.Message>();
      final api = FakeTransport()
        ..messages = (_) async =>
            wire.ListMessagesResponse(messages: [row('a'), row('b')]);
      api.message = (r) =>
          r.messageId == 'a' ? Future.value(row('a')) : pending.future;
      addTearDown(api.dispose);
      await tester.pumpWidget(screen(api));
      await tester.pumpAndSettle();
      await tap(tester, 'Тема a');
      await tester.tap(find.text('Следующее'));
      await tester.pump();
      expect(find.text('Тело a'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Следующее'))
            .onPressed,
        isNull,
      );
      pending.completeError(const NetworkException());
      await tester.pumpAndSettle();
      api.message = (r) async => row(r.messageId);
      await tap(tester, 'Повторить');
      expect(find.text('Тело b'), findsOneWidget);
    },
  );
  testWidgets(
    'duplicate and empty pages terminate and stale detail suggests refresh',
    (tester) async {
      final api = FakeTransport()
        ..messages = (_) async =>
            wire.ListMessagesResponse(messages: [row('a')], hasMore: true);
      api.message = (r) async => row(r.messageId);
      addTearDown(api.dispose);
      await tester.pumpWidget(screen(api));
      await tester.pumpAndSettle();
      await tap(tester, 'Тема a');
      await tap(tester, 'Следующее');
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Следующее'))
            .onPressed,
        isNull,
      );
      await tap(tester, 'К списку');
      api.message = (_) async => throw const NotFoundException();
      await tap(tester, 'Тема a');
      expect(find.textContaining('Список устарел'), findsOneWidget);
      await tap(tester, 'Повторить');
      expect(find.text('Тема a'), findsOneWidget);
    },
  );
  testWidgets(
    'thread navigation stays in thread and late detail cannot cross sessions',
    (tester) async {
      final api = FakeTransport()
        ..messages = (_) async =>
            wire.ListMessagesResponse(messages: [row('a')]);
      api.thread = (_) async =>
          wire.ListMessagesResponse(messages: [row('a'), row('c')]);
      api.message = (r) async => row(r.messageId);
      addTearDown(api.dispose);
      await tester.pumpWidget(screen(api));
      await tester.pumpAndSettle();
      await tap(tester, 'Тема a');
      await tap(tester, 'Цепочка сообщений');
      await tap(tester, 'Тема a');
      await tap(tester, 'Следующее');
      expect(find.text('Тело c'), findsOneWidget);
      final pending = Completer<wire.Message>();
      api.message = (_) => pending.future;
      await tester.tap(find.text('Предыдущее'));
      await tester.pump();
      api.messages = (_) async => wire.ListMessagesResponse();
      api.switchSession();
      pending.complete(row('a'));
      await tester.pumpAndSettle();
      expect(find.text('Тело a'), findsNothing);
    },
  );
  testWidgets(
    'narrow reader keeps bottom navigation visible and handles denied transition',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FakeTransport();
      api.messages = (_) async =>
          wire.ListMessagesResponse(messages: [row('a'), row('b')]);
      api.message = (r) async => r.messageId == 'a'
          ? wire.Message(
              id: 'a',
              subject: 'Тема a',
              body: List.filled(100, '> цитата').join('\n'),
            )
          : throw const ServerException(statusCode: 7);
      addTearDown(api.dispose);
      await tester.pumpWidget(screen(api));
      await tester.pumpAndSettle();
      await tap(tester, 'Тема a');
      expect(find.text('Следующее').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, 'Следующее');
      expect(find.byType(SelectableText), findsNothing);
    },
  );
  testWidgets(
    'page error retry completes transition and empty page ends navigation',
    (tester) async {
      final api = FakeTransport();
      var fail = true;
      api.messages = (r) async {
        if (r.page.offset.toInt() == 0) {
          return wire.ListMessagesResponse(messages: [row('a')], hasMore: true);
        }
        if (fail) throw const NetworkException();
        return wire.ListMessagesResponse(messages: [row('b')], hasMore: true);
      };
      api.message = (r) async => row(r.messageId);
      addTearDown(api.dispose);
      await tester.pumpWidget(screen(api));
      await tester.pumpAndSettle();
      await tap(tester, 'Тема a');
      await tap(tester, 'Следующее');
      expect(find.text('Тело a'), findsOneWidget);
      fail = false;
      await tap(tester, 'Повторить');
      expect(find.text('Тело b'), findsOneWidget);
      api.messages = (r) async => r.page.offset.toInt() == 0
          ? wire.ListMessagesResponse(
              messages: [row('a'), row('b')],
              hasMore: true,
            )
          : wire.ListMessagesResponse(hasMore: true);
      await tap(tester, 'Следующее');
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Следующее'))
            .onPressed,
        isNull,
      );
    },
  );
  testWidgets(
    'changed JAM generation requires refresh instead of mixing pages',
    (tester) async {
      final api = FakeTransport();
      api.messages = (r) async => wire.ListMessagesResponse(
        messages: [row(r.page.offset.toInt() == 0 ? 'old#42' : 'new#43')],
        hasMore: true,
      );
      api.message = (r) async => row(r.messageId);
      addTearDown(api.dispose);
      await tester.pumpWidget(screen(api));
      await tester.pumpAndSettle();
      await tap(tester, 'Тема old#42');
      await tap(tester, 'Следующее');
      expect(find.text('Тело old#42'), findsOneWidget);
      expect(find.textContaining('Список устарел'), findsOneWidget);
      api.messages = (_) async =>
          wire.ListMessagesResponse(messages: [row('new#43')]);
      await tap(tester, 'Повторить');
      expect(find.text('Тема new#43'), findsOneWidget);
      expect(find.text('Тело old#42'), findsNothing);
    },
  );
  testWidgets(
    'two panels reflow while keeping the source text anchor and RPC count',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(800, 700);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final source = List.generate(
        160,
        (i) => '$i AB> Длинная цитата для проверки положения исходного текста.',
      ).join('\n');
      final api = FakeTransport()
        ..messages = (_) async =>
            wire.ListMessagesResponse(messages: [row('g#1')]);
      api.message = (_) async =>
          wire.Message(id: 'g#1', subject: 'Тема g#1', body: source);
      addTearDown(api.dispose);
      await t.pumpWidget(screen(api));
      await t.pumpAndSettle();
      expect(t.widget<ReaderPanes>(find.byType(ReaderPanes)).wide, isFalse);
      await tap(t, 'Тема g#1');
      final bodyScroll = find
          .ancestor(
            of: find.byType(UueBody),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      final view = t.widget<SingleChildScrollView>(bodyScroll);
      view.controller!.jumpTo(900);
      await t.pumpAndSettle();
      final anchor = ReadingAnchor.capture(view.key! as GlobalKey)!;
      final calls = api.calls.length;
      for (final width in [599.0, 600.0, 1023.0, 1024.0, 1440.0, 800.0]) {
        t.view.physicalSize = Size(width, 700);
        await t.pumpAndSettle();
        final current = ReadingAnchor.capture(view.key! as GlobalKey)!;
        expect((current.character - anchor.character).abs(), lessThan(120));
        expect(api.calls.length, calls);
        expect(find.byType(UueBody), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(UueBody), findsNothing);
      expect(find.text('Тема g#1'), findsOneWidget);
    },
  );
  testWidgets(
    'lazy list keeps the same message ID with equal subjects at 200 percent',
    (t) async {
      var scale = 1.0;
      late StateSetter update;
      final api = FakeTransport()
        ..messages = (_) async => wire.ListMessagesResponse(
          messages: List.generate(
            120,
            (i) => wire.Message(
              id: 'g#$i',
              subject: 'Одинаковая тема',
              fromName: 'Автор $i',
            ),
          ),
        );
      final repository = MessageRepository(api);
      addTearDown(api.dispose);
      await t.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: MessageScreen(
                conferenceId: 'echo',
                conferenceName: 'Эха',
                conferenceDescription: '',
                canRead: true,
                repository: repository,
              ),
            );
          },
        ),
      );
      await t.pumpAndSettle();
      final list = find.byType(ListView);
      final controller = t.widget<ListView>(list).controller!;
      controller.jumpTo(4500);
      await t.pumpAndSettle();
      final viewportTop = t.getTopLeft(list).dy;
      final visible = find
          .byType(ListTile)
          .evaluate()
          .where(
            (e) =>
                t
                    .getRect(
                      find.byElementPredicate((candidate) => candidate == e),
                    )
                    .bottom >
                viewportTop,
          )
          .first;
      final tile = visible.widget as ListTile;
      final author = (tile.subtitle! as Text).data!;
      final originalTop = t.getTopLeft(find.byWidget(tile)).dy;
      final calls = api.calls.length;
      update(() => scale = 2);
      await t.pumpAndSettle();
      final restored = find.widgetWithText(ListTile, author);
      expect(restored, findsOneWidget);
      expect((t.getTopLeft(restored).dy - originalTop).abs(), lessThan(2));
      expect(api.calls.length, calls);
      expect(api.calls.whereType<wire.MessageReference>(), isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('initial list error is not an empty mailbox and offers a retry', (
    tester,
  ) async {
    final api = FakeTransport()
      ..messages = (_) async => throw const NetworkException();
    addTearDown(api.dispose);
    await tester.pumpWidget(screen(api));
    await tester.pumpAndSettle();
    expect(find.text('Сообщений нет'), findsNothing);
    expect(find.text('Повторить'), findsOneWidget);
    api.messages = (_) async =>
        wire.ListMessagesResponse(messages: [row('g#1')]);
    await tap(tester, 'Повторить');
    expect(find.text('Тема g#1'), findsOneWidget);
  });
}
