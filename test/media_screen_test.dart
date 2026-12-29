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
    p.seedForTest(types: [_type()], updated: const [], items: {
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

/// Answers `/media/items/updated` with [updated]; caught-up posts return the item as Caught Up, or [refuse].
class _UpdatedApi implements ApiService {
  final List<Map<String, dynamic>> updated;
  final String? refuse;
  _UpdatedApi(this.updated, {this.refuse});
  @override
  Future<Map<String, dynamic>> get(String endpoint) async =>
      endpoint == '/media/items/updated' ? {'success': true, 'data': updated} : {'success': true, 'data': []};
  @override
  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) async {
    if (refuse != null) return {'success': false, 'error': {'message': refuse}, 'status': 400};
    final id = int.parse(RegExp(r'items/(\d+)/').firstMatch(endpoint)!.group(1)!);
    final item = updated.firstWhere((u) => u['id'] == id);
    return {'success': true, 'data': {...item, 'status': 'Caught Up', 'currentProgress': item['total']}};
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _updatedJson(int id, String type, String name, int progress, int total) =>
    {'id': id, 'mediaType': type, 'name': name, 'status': 'Updated', 'currentProgress': progress, 'total': total};

MediaTypeInfo _mangaType() => MediaTypeInfo.fromJson({
      'type': 'MANGA',
      'label': 'Manga',
      'addBy': 'link',
      'todoStatus': 'TODO',
      'statuses': ['TODO', 'Updated', 'Caught Up'],
      'filters': ['status'],
      'sorts': ['name'],
      'fields': [
        {'key': 'status', 'label': 'Status', 'input': 'status'},
      ],
    });

Future<MediaProvider> _pumpUpdated(WidgetTester tester, _UpdatedApi api) async {
  final p = MediaProvider(api: api);
  p.seedForTest(types: [_type(), _mangaType()], items: {'FANFICTION': [], 'MANGA': []});
  await tester.pumpWidget(ChangeNotifierProvider.value(value: p, child: const MaterialApp(home: MediaScreen())));
  await tester.pumpAndSettle();
  return p;
}

void main() {
  group('Updated list', () {
    testWidgets('the chip shows the count and lists items grouped by type', (tester) async {
      await _pumpUpdated(tester, _UpdatedApi([
        _updatedJson(1, 'MANGA', 'One Piece', 1101, 1103),
        _updatedJson(2, 'FANFICTION', 'Mudblood', 12, 15),
      ]));
      expect(find.text('Updated (2)'), findsOneWidget);
      await tester.tap(find.text('Updated (2)'));
      await tester.pumpAndSettle();
      expect(find.text('2 with new chapters'), findsOneWidget);
      expect(find.text('3 new  ·  12 / 15'), findsOneWidget);
      expect(find.text('2 new  ·  1101 / 1103'), findsOneWidget);
      // Fanfiction is listed first, as in the type row.
      expect(tester.getTopLeft(find.text('Mudblood')).dy, lessThan(tester.getTopLeft(find.text('One Piece')).dy));
      expect(find.text('Add'), findsNothing);
      expect(find.text('Search by name…'), findsNothing);
    });

    testWidgets('Caught Up removes the row and lowers the count', (tester) async {
      await _pumpUpdated(tester, _UpdatedApi([
        _updatedJson(1, 'MANGA', 'One Piece', 1101, 1103),
        _updatedJson(2, 'FANFICTION', 'Mudblood', 12, 15),
      ]));
      await tester.tap(find.text('Updated (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('updated-2')), matching: find.text('Caught Up')));
      await tester.pumpAndSettle();
      expect(find.text('Mudblood'), findsNothing);
      expect(find.text('Updated (1)'), findsOneWidget);
    });

    testWidgets('a refused Caught Up keeps the row and shows why', (tester) async {
      await _pumpUpdated(tester, _UpdatedApi([_updatedJson(2, 'FANFICTION', 'Mudblood', 12, 15)], refuse: 'Nope'));
      await tester.tap(find.text('Updated (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Caught Up'));
      await tester.pumpAndSettle();
      expect(find.text('Mudblood'), findsOneWidget);
      expect(find.text('Nope'), findsOneWidget);
    });

    testWidgets('an empty list says you are caught up, and a type chip leaves the list', (tester) async {
      await _pumpUpdated(tester, _UpdatedApi([]));
      await tester.tap(find.text('Updated (0)'));
      await tester.pumpAndSettle();
      expect(find.text("Nothing new. You're caught up on everything."), findsOneWidget);
      await tester.tap(find.text('Manga'));
      await tester.pumpAndSettle();
      expect(find.text("Nothing new. You're caught up on everything."), findsNothing);
      expect(find.text('Search by name…'), findsOneWidget);
    });
  });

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
}
