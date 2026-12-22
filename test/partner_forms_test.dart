import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/core/network/api_client.dart';
import 'package:fofo_onboarding/core/theme/app_theme.dart';
import 'package:fofo_onboarding/core/widgets/file_pick.dart';
import 'package:fofo_onboarding/features/onboarding/onboarding.dart';
import 'package:fofo_onboarding/features/tracking/partner.dart';
import 'package:fofo_onboarding/features/tracking/partner_forms.dart';
import 'package:fofo_onboarding/features/tracking/track_session.dart';
import 'package:material_ui/material_ui.dart';

/// Answers `/partner/masters` with [masters] (an error when null) and keeps the form that was sent.
class _Server implements HttpClientAdapter {
  _Server(this.masters);

  Map<String, dynamic>? masters;
  FormData? sent;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    if (options.data is FormData) {
      sent = options.data as FormData;
      await body?.drain<void>();
    }
    final ok = options.method != 'GET' || masters != null;
    return ResponseBody.fromString(
      jsonEncode({'success': ok, 'data': options.method == 'GET' ? masters : <String, dynamic>{}}),
      ok ? 200 : 500,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _formats = [
  {'value': 'standard', 'label': 'Standard'},
  {'value': 'kiosk', 'label': 'Kiosk'},
];

Map<String, dynamic> _masters() => {
  'store_formats': _formats,
  'document_types': [
    {'type': 'owner_pan', 'label': 'Owner PAN', 'required': true, 'field': 'owner_pan_file'},
    {
      'type': 'rent_agreement',
      'label': 'Rent agreement',
      'required': true,
      'needs_number': true,
      'field': 'rent_agreement',
    },
    {'type': 'drug_licence', 'label': 'Drug licence', 'field': 'drug_licence', 'alternative': 'dl_fee_receipt'},
    {'type': 'dl_fee_receipt', 'label': 'Fee receipt', 'field': 'dl_fee_receipt', 'alternative_for': 'drug_licence'},
  ],
};

PartnerMe _me({List<Map<String, dynamic>> documents = const [], String? format}) => PartnerMe.fromJson({
  'partner_no': 'PT-000001',
  'status': 'BASIC_APPROVED',
  'model': 'FOFO',
  'store': {'name': 'Kumar Medicals', 'format': ?format},
  'owner': {'name': 'Kumar', 'mobile': '9876543210', 'pan': 'ABCDE1234F'},
  'documents': documents,
});

Future<_Server> _pump(WidgetTester tester, Widget screen, {Map<String, dynamic>? masters}) async {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final server = _Server(masters);
  final dio = Dio(BaseOptions(baseUrl: 'http://crm.test'))..httpClientAdapter = server;
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        trackApiProvider.overrideWithValue(ApiClient(token: () async => 't', onUnauthorized: () {}, dio: dio)),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
  return server;
}

Finder _slot(String label) => find.byWidgetPredicate((w) => w is FileSlot && w.label.startsWith(label));

void main() {
  test('a document sends its file under the field the CRM names', () {
    final types = OnboardingMasters.fromJson(_masters()).documentTypes;
    expect(types.first.field, 'owner_pan_file');
    expect(DocType.fromJson({'type': 'id_proof'}).field, 'id_proof');
  });

  testWidgets('a document HO added is asked for and sent with its number', (tester) async {
    final photo = File('${Directory.systemTemp.createTempSync('docs').path}/rent.jpg')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
        ),
      );
    addTearDown(() => photo.parent.deleteSync(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => photo.path);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final server = await _pump(
      tester,
      PartnerDocsScreen(
        me: _me(
          documents: [
            {'id': 1, 'type': 'owner_pan', 'status': 'verified'},
            {'id': 2, 'type': 'dl_fee_receipt', 'status': 'pending'},
          ],
        ),
      ),
      masters: _masters(),
    );
    expect(tester.widget<FileSlot>(_slot('Owner PAN')).locked, isTrue);

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Add this.'), findsOneWidget);
    expect(server.sent, isNull);

    await tester.tap(_slot('Rent agreement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the number.'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).last, 'RA-7');
    await tester.tap(find.text('Send'));
    for (var i = 0; i < 50 && find.text('Documents sent').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(server.sent!.files.map((f) => f.key), ['rent_agreement']);
    expect(Map.fromEntries(server.sent!.fields)['rent_agreement_number'], 'RA-7');
    expect(find.text('Documents sent'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // the message fades
  });

  testWidgets('either document of a pair is enough', (tester) async {
    await _pump(tester, PartnerDocsScreen(me: _me()), masters: _masters());
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Add this, or the Fee receipt below.'), findsOneWidget);
    expect(find.text('Add this.'), findsNWidgets(2));
  });

  testWidgets('store formats come from the CRM, and an older label still matches', (tester) async {
    await _pump(
      tester,
      PartnerStoreScreen(me: _me(format: 'Standard')),
      masters: _masters(),
    );
    expect(find.text('Kiosk'), findsOneWidget);
    expect(find.text('Mega'), findsNothing);
  });

  testWidgets('when the lists fail to load the form says so and can try again', (tester) async {
    final server = await _pump(tester, PartnerDocsScreen(me: _me()));
    expect(find.text("Couldn't load this part of the form"), findsOneWidget);
    server.masters = _masters();
    await tester.tap(find.text('Try again'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(_slot('Rent agreement'), findsOneWidget);
  });
}
