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
      'filters': ['status', 'rating'],
      'sorts': ['name', 'rating'],
      'fields': [
        {'key': 'status', 'label': 'Status', 'input': 'select'},
      ],
    });

MediaItem _item(int id, String name, String status, {int? parentId}) => MediaItem.fromJson(
    {'id': id, 'mediaType': 'FANFICTION', 'name': name, 'status': status, 'parentId': parentId});

Future<MediaProvider> _pump(WidgetTester tester, {MediaProvider? provider}) async {
  final p = provider ?? MediaProvider();
  if (provider == null) {
    p.seedForTest(types: [_type()], items: {
      'FANFICTION': [
        _item(1, 'Alpha', 'TODO'),
        _item(2, 'Beta', 'DONE'),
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

void main() {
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
    await tester.tap(find.widgetWithText(FilterChip, 'DONE'));
    await tester.pumpAndSettle();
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
    await tester.tap(find.widgetWithText(FilterChip, 'DONE'));
    await tester.pumpAndSettle();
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
