import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/models/media.dart';
import 'package:homebase_mobile/providers/media_provider.dart';
import 'package:homebase_mobile/screens/media_screen.dart';
import 'package:homebase_mobile/services/api_service.dart';
import 'package:provider/provider.dart';

class _FailingApi implements ApiService {
  @override
  Future<Map<String, dynamic>> get(String endpoint) async =>
      {'success': false, 'error': {'message': 'Server is down'}, 'status': 500};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SlowApi implements ApiService {
  final reply = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> get(String endpoint) => reply.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaTypeInfo _type() => MediaTypeInfo.fromJson({
      'type': 'FANFICTION',
      'label': 'Fanfiction',
      'addBy': 'link',
      'todoStatus': 'TODO',
      'statuses': ['TODO', 'DONE'],
      'filters': ['status', 'fandoms', 'rating'],
      'sorts': ['name', 'rating'],
      'fields': [
        {'key': 'status', 'label': 'Status', 'input': 'status'},
        {'key': 'fandoms', 'label': 'Fandom', 'input': 'labels'},
      ],
    });

MediaItem _item(int id, String name, String status, {int? parentId, List<String>? fandoms}) =>
    MediaItem.fromJson({
      'id': id,
      'mediaType': 'FANFICTION',
      'name': name,
      'status': status,
      'parentId': parentId,
      'fandoms': fandoms,
    });

Future<MediaProvider> _pump(WidgetTester tester, {MediaProvider? provider}) async {
  final p = provider ?? MediaProvider();
  if (provider == null) {
    p.seedForTest(types: [_type()], items: {
      'FANFICTION': [
        _item(1, 'Alpha', 'TODO', fandoms: ['Naruto']),
        _item(2, 'Beta', 'DONE', fandoms: ['Bleach']),
        _item(3, 'Alpha chapter', 'TODO', parentId: 1),
      ],
    });
  }
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: p,
    child: const MaterialApp(home: MediaScreen()),
  ));
  await tester.pumpAndSettle();
  return p;
}

/// Opens [row] in the filter sheet, ticks [value], and goes back to the sheet.
Future<void> _pick(WidgetTester tester, String row, String value) async {
  await tester.tap(find.widgetWithText(ListTile, row));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(CheckboxListTile, value));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the fandom row summarises, searches and filters', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Fandom'), matching: find.text('Any')), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Fandom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Search fandom…'), 'nar');
    await tester.pump();
    expect(find.widgetWithText(CheckboxListTile, 'Naruto'), findsOneWidget);
    expect(find.widgetWithText(CheckboxListTile, 'Bleach'), findsNothing);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Naruto'));
    await tester.pumpAndSettle();
    // Hidden by a new search, Naruto stays ticked.
    await tester.enterText(find.widgetWithText(TextField, 'Search fandom…'), 'ble');
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Search fandom…'), '');
    await tester.pump();
    expect(
      tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Naruto')).value,
      isTrue,
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Fandom'), matching: find.text('Naruto')), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
  });

  testWidgets('a label filter with no values says None yet and does not open', (tester) async {
    final p = MediaProvider();
    p.seedForTest(types: [_type()], items: {
      'FANFICTION': [_item(1, 'Alpha', 'TODO')],
    });
    await _pump(tester, provider: p);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Fandom'), matching: find.text('None yet')), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Fandom'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsNothing);
  });

  testWidgets('shows only top-level items', (tester) async {
    await _pump(tester);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Alpha chapter'), findsNothing);
    expect(find.text('2 of 2'), findsOneWidget);
  });

  testWidgets('search narrows the list', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'bet');
    await tester.pump();
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget);
  });

  testWidgets('a status filter from the sheet updates the count', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    await _pick(tester, 'Status', 'DONE');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('Filters (1)'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
  });

  testWidgets('an error shows Retry', (tester) async {
    await _pump(tester, provider: MediaProvider(api: _FailingApi()));
    expect(find.text('Server is down'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('Clear keeps the search text and the list stays narrowed', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pump();
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    await _pick(tester, 'Status', 'DONE');
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'a'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'bet');
    await tester.pump();
    expect(find.text('1 of 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('0 of 2'), findsOneWidget);
  });

  testWidgets('shows Loading, then the waking text after the delay', (tester) async {
    final api = _SlowApi();
    final p = MediaProvider(api: api, wakingDelay: const Duration(milliseconds: 100));
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: const MaterialApp(home: MediaScreen()),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Loading…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Waking Homebase up…'), findsOneWidget);
    api.reply.complete({'success': false, 'error': {'message': 'x'}, 'status': 500});
    await tester.pumpAndSettle();
  });

  testWidgets('backing out mid-load does not throw', (tester) async {
    final api = _SlowApi();
    final p = MediaProvider(api: api);
    p.seedForTest(types: [_type()]);
    // A saved search makes the post-load sync write to the search box.
    p.filtersByType['FANFICTION'] = const MediaFilters(search: 'x');
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const MediaScreen())),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // spinner never settles
    expect(api.reply.isCompleted, isFalse);
    Navigator.of(tester.element(find.byType(MediaScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MediaScreen), findsNothing);
    api.reply.complete({'success': true, 'data': []});
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ready stories get a count, a banner and the top of the list', (tester) async {
    final p = MediaProvider(api: _FailingApi());
    final type = MediaTypeInfo.fromJson({
      'type': 'FANFICTION',
      'label': 'Fanfiction',
      'addBy': 'link',
      'todoStatus': 'TBR',
      'statuses': ['TBR', 'Waiting', 'Ready'],
      'filters': ['status'],
      'sorts': ['name'],
      'fields': [
        {'key': 'currentProgress', 'label': 'Current progress', 'input': 'number'},
      ],
      'readyChapters': 50,
    });
    p.seedForTest(types: [type], items: {
      'FANFICTION': [
        _item(1, 'Alpha', 'TBR'),
        MediaItem.fromJson({'id': 2, 'mediaType': 'FANFICTION', 'name': 'Beta', 'status': 'Waiting', 'total': 38}),
        _item(3, 'Zeta', 'Ready'),
      ],
    });
    await _pump(tester, provider: p);

    expect(find.byKey(const Key('ready-count-FANFICTION')), findsOneWidget);
    expect(find.text('1 story is ready to read'), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
    expect(find.text('38 / 50'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.76);
    expect(tester.getTopLeft(find.text('Zeta')).dy, lessThan(tester.getTopLeft(find.text('Alpha')).dy));

    // An earlier search must not hide a ready story.
    await tester.enterText(find.byType(TextField), 'alp');
    await tester.pump();
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Zeta'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);

    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3'), findsOneWidget);
  });

  testWidgets('no banner or count when nothing is ready', (tester) async {
    await _pump(tester);
    expect(find.textContaining('ready to read'), findsNothing);
    expect(find.byKey(const Key('ready-count-FANFICTION')), findsNothing);
  });
}
