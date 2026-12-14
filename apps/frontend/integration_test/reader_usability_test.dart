import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fido/api/generated/ffido/v1/ffido.pb.dart' as wire;
import 'package:fido/pages/reader_app.dart';
import 'package:fido/platform/desktop_profile.dart';
import 'package:fido/repositories/conference_repository.dart';
import 'package:fido/widgets/adaptive_layout.dart';

import '../test/support/fake_transport.dart';

/// Isolated native UI acceptance: no real account, endpoint or FTN publication.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native reading and reply keep the original through reflow', (
    tester,
  ) async {
    await DesktopProfile.initialize();
    SharedPreferences.setMockInitialValues({});
    final api = FakeTransport()..supportsLightweightConferenceCatalog = true;
    api.conferences = (_) async => wire.ListConferencesResponse(
      conferences: [
        wire.Conference(
          id: 'ux',
          name: 'UX.TEST',
          canRead: true,
          canPost: true,
          isBookmarked: true,
        ),
      ],
    );
    api.messages = (_) async => wire.ListMessagesResponse(
      messages: [
        wire.Message(id: 'g#1', subject: 'Исходное письмо', isRead: true),
      ],
    );
    api.message = (_) async => wire.Message(
      id: 'g#1',
      subject: 'Исходное письмо',
      fromName: 'Автор',
      fromAddress: '2:1/2',
      body: 'Тестовый текст\n AB> FTN-цитата',
      isRead: true,
    );
    api.conference = (_) async => wire.Conference(
      id: 'ux',
      name: 'UX.TEST',
      canRead: true,
      canPost: true,
    );
    final repository = ConferenceRepository(
      apiClient: api,
      prefs: await SharedPreferences.getInstance(),
    );
    addTearDown(repository.dispose);
    addTearDown(api.dispose);
    await binding.setSurfaceSize(const Size(800, 700));
    await tester.pumpWidget(
      MaterialApp(home: MainScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('UX.TEST'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Исходное письмо'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ответить в эху'));
    await tester.tap(find.text('Ответить в эху'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(TextField, 'Текст'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Текст'),
      'Ответ на тестовую цитату',
    );
    await tester.tap(find.text('Отправить'));
    await tester.pumpAndSettle();
    expect(find.text('Тестовый текст\n AB> FTN-цитата'), findsOneWidget);
    expect(api.calls.whereType<wire.CreateMessageRequest>(), hasLength(1));
    final reads = api.calls.whereType<wire.MessageReference>().length;
    for (final width in [1440.0, 599.0, 1024.0, 800.0]) {
      await binding.setSurfaceSize(Size(width, 700));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReaderPanes>(find.byType(ReaderPanes)).wide,
        width >= 1024,
      );
      expect(api.calls.whereType<wire.MessageReference>(), hasLength(reads));
    }
    await tester.ensureVisible(find.text('К списку'));
    await tester.tap(find.text('К списку'));
    await tester.pumpAndSettle();
    expect(find.text('Исходное письмо'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('FFIDO_UX_INSPECT')) {
      await tester.tap(find.text('Исходное письмо'));
      await tester.pumpAndSettle();
      // Explicit inspection mode keeps the fixture alive for MCP and visual QA.
      await Future<void>.delayed(const Duration(seconds: 60));
    }
  });
}
