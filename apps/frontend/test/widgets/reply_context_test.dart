import 'package:fixnum/fixnum.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fido/api/api_exceptions.dart';
import 'package:fido/api/generated/ffido/v1/ffido.pb.dart' as wire;
import 'package:fido/models/conference.dart';
import 'package:fido/pages/message_screen.dart';
import 'package:fido/repositories/message_repository.dart';

import '../support/fake_transport.dart';
import '../support/cross_area_reply.dart';
import '../support/message_identity.dart';

Future<void> tap(WidgetTester t, String label) async {
  if (find.text(label).evaluate().isEmpty && label == 'Цепочка сообщений') {
    await t.ensureVisible(find.text('Действия письма'));
    await t.tap(find.text('Действия письма'));
    await t.pumpAndSettle();
  }
  await t.ensureVisible(find.text(label).first);
  await t.tap(find.text(label).first);
  await t.pumpAndSettle();
}

wire.Message letter(String id) => wire.Message(
  id: id,
  subject: 'Тема $id',
  body: 'Текст $id',
  fromName: 'Автор',
  fromAddress: '2:1/2',
);

void main() {
  setUp(() {
    mockMessageIdentity();
    SharedPreferences.setMockInitialValues({});
  });
  for (final mode in ['echo', 'netmail', 'mailbox', 'thread']) {
    final kind = (mode == 'netmail' || mode == 'mailbox')
        ? AreaKind.netmail
        : AreaKind.echo;
    for (final failRefresh in [false, true]) {
      testWidgets(
        'reply preserves original in $mode, refresh error=$failRefresh',
        (t) async {
          final api = FakeTransport();
          addTearDown(api.dispose);
          var saved = false;
          api.messages = (r) async {
            if (saved && failRefresh) throw const NetworkException();
            if (r.anchorMessageId.isNotEmpty) {
              return wire.ListMessagesResponse(
                messages: [letter(r.anchorMessageId)],
                actualOffset: Int64(r.anchorMessageId == 'g#2' ? 1 : 0),
              );
            }
            return wire.ListMessagesResponse(
              messages: [letter(r.page.offset.toInt() == 0 ? 'g#1' : 'g#2')],
              hasMore: r.page.offset.toInt() == 0,
            );
          };
          api.conference = (_) async =>
              wire.Conference(id: 'echo', canRead: true, personalMailbox: true);
          api.message = (r) async => letter(r.messageId);
          api.create = (_) async {
            saved = true;
            return wire.CreateMessageResponse(
              status: wire.SaveStatus.SAVE_STATUS_SAVED_LOCALLY,
              message: wire.MessageReference(messageId: 'g#3'),
            );
          };
          await t.pumpWidget(
            MaterialApp(
              home: MessageScreen(
                conferenceId: 'echo',
                conferenceName: 'Эха',
                conferenceDescription: '',
                canRead: true,
                canPost: true,
                kind: kind,
                personalMailbox: mode == 'mailbox',
                repository: MessageRepository(api),
              ),
            ),
          );
          await t.pumpAndSettle();
          await tap(t, 'Загрузить ещё');
          await tap(t, 'Тема g#2');
          if (mode == 'thread') {
            api.thread = (_) async {
              if (saved && failRefresh) throw const NetworkException();
              return wire.ListMessagesResponse(
                messages: [letter('g#1'), letter('g#2')],
              );
            };
            await tap(t, 'Цепочка сообщений');
            await tap(t, 'Тема g#2');
          }
          final reads = api.calls.whereType<wire.MessageReference>().length;
          await tap(t, kind.replyLabel);
          await tap(t, 'Отправить');
          expect(find.text('Текст g#2'), findsOneWidget);
          expect(
            api.calls.whereType<wire.MessageReference>(),
            hasLength(reads),
          );
          expect(
            api.calls.whereType<wire.CreateMessageRequest>(),
            hasLength(1),
          );
          if (failRefresh) {
            api.messages = (_) async => wire.ListMessagesResponse(
              messages: [letter('g#1'), letter('g#2')],
            );
            api.thread = (_) async => wire.ListMessagesResponse(
              messages: [letter('g#1'), letter('g#2')],
            );
            await tap(t, 'Повторить');
            expect(find.text('Текст g#2'), findsOneWidget);
            expect(
              api.calls.whereType<wire.CreateMessageRequest>(),
              hasLength(1),
            );
          }
          await tap(t, 'К списку');
          expect(find.text('Тема g#1'), findsOneWidget);
          expect(find.text('Тема g#2'), findsOneWidget);
          if (mode == 'thread') {
            expect(
              api.calls.whereType<wire.GetThreadRequest>(),
              hasLength(failRefresh ? 3 : 2),
            );
          }
        },
      );
    }
  }
  testWidgets('cancel and successful reply preserve search result and query', (
    t,
  ) async {
    final api = FakeTransport()
      ..messages = (_) async =>
          wire.ListMessagesResponse(messages: [letter('g#1')]);
    api.find = (_) async => wire.FindMessageResponse(
      message: letter('g#1'),
      matches: [
        wire.SearchMatch(
          field_1: wire.MessageSearchField.MESSAGE_SEARCH_BODY,
          startUtf16: 0,
          lengthUtf16: 5,
        ),
      ],
    );
    addTearDown(api.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: MessageScreen(
          conferenceId: 'echo',
          conferenceName: 'Эха',
          conferenceDescription: '',
          canRead: true,
          canPost: true,
          repository: MessageRepository(api),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Поиск по письмам'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Текст');
    await tap(t, 'Найти далее');
    await tap(t, 'Ответить в эху');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Поиск: Текст'), findsOneWidget);
    await tap(t, 'Ответить в эху');
    await tap(t, 'Отправить');
    expect(find.text('Поиск: Текст'), findsOneWidget);
    expect(api.calls.whereType<wire.MessageReference>(), isEmpty);
    expect(api.calls.whereType<wire.CreateMessageRequest>(), hasLength(1));
  });
  for (final failure in ['deleted', 'generation', 'denied', 'session']) {
    testWidgets('confirmed reply does not restore stale source: $failure', (
      t,
    ) async {
      final api = FakeTransport();
      addTearDown(api.dispose);
      await openReplySource(t, api, canPost: true);
      await replyTap(t, 'Ответить в эху');
      api.create = (_) async {
        api.messages = (_) async {
          if (failure == 'denied') {
            throw const ApiException(statusCode: 7, message: 'denied');
          }
          throw const NotFoundException();
        };
        if (failure == 'session') api.switchSession();
        return wire.CreateMessageResponse(
          status: wire.SaveStatus.SAVE_STATUS_SAVED_LOCALLY,
          message: wire.MessageReference(
            conferenceId: 'SOURCE',
            messageId: 'new#2',
          ),
        );
      };
      await replyTap(t, 'Отправить');
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Привет\n АБ> Уже цитата'), findsNothing);
      if (failure == 'denied') {
        expect(find.textContaining('Доступ к области отозван'), findsOneWidget);
        expect(find.text('Сообщений нет'), findsNothing);
      }
      expect(api.calls.whereType<wire.CreateMessageRequest>(), hasLength(1));
      expect(t.takeException(), isNull);
    });
  }
}
