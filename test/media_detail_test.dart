import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/models/media.dart';
import 'package:homebase_mobile/providers/media_provider.dart';
import 'package:homebase_mobile/screens/media_detail_screen.dart';
import 'package:homebase_mobile/screens/media_edit_screen.dart';
import 'package:homebase_mobile/services/api_service.dart';
import 'package:provider/provider.dart';

class _FakeApi implements ApiService {
  final List<Map<String, dynamic>> patches = [];
  final List<String> gets = [];
  Map<String, dynamic>? patchReply;
  Completer<void>? gate;
  Map<String, dynamic> children = {};
  Map<String, dynamic> server = _raw();
  Completer<void>? getGate;

  @override
  Future<Map<String, dynamic>> get(String endpoint) async {
    gets.add(endpoint);
    if (getGate != null && endpoint.endsWith('/1')) {
      final snapshot = {...server, ...children};
      await getGate!.future;
      return {'success': true, 'data': snapshot};
    }
    if (endpoint.endsWith('/11')) {
      return {
        'success': true,
        'data': {'id': 11, 'mediaType': 'SHOW', 'parentId': 1, 'name': 'S1', 'status': 'DONE'},
      };
    }
    return {'success': true, 'data': {...server, ...children}};
  }

  @override
  Future<Map<String, dynamic>> patch(String endpoint, Map<String, dynamic> body) async {
    patches.add(body);
    if (gate != null) await gate!.future;
    return patchReply ?? {'success': true, 'data': {...server, ...body}};
  }

  @override
  Future<Map<String, dynamic>> delete(String endpoint) async => {'success': true, 'data': null};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _raw() => {
      'id': 1,
      'mediaType': 'SHOW',
      'name': 'Some Show',
      'status': 'TODO',
      'rating': 3.0,
      'currentProgress': 3,
      'total': 10,
    };

MediaTypeInfo _type({bool progress = true}) => MediaTypeInfo.fromJson({
      'type': 'SHOW',
      'label': 'Show',
      'addBy': 'name',
      'todoStatus': 'TODO',
      'statuses': ['TODO', 'DOING', 'DONE'],
      'childKind': 'Season',
      'fields': [
        {'key': 'status', 'label': 'Status', 'input': 'status'},
        {'key': 'rating', 'label': 'Rating', 'input': 'rating'},
        if (progress) {'key': 'currentProgress', 'label': 'Progress', 'input': 'number'},
        {'key': 'notes', 'label': 'Notes', 'input': 'longtext'},
        {'key': 'tags', 'label': 'Tags', 'input': 'labels'},
      ],
    });

Future<(MediaProvider, _FakeApi)> _pump(WidgetTester tester, {bool progress = true, List<Map<String, dynamic>>? children, String? notice}) async {
  final api = _FakeApi();
  if (children != null) api.children = {'children': children};
  final p = MediaProvider(api: api);
  final item = MediaItem.fromJson(_raw());
  p.seedForTest(types: [_type(progress: progress)], items: {'SHOW': [item]});
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: p,
    child: MaterialApp(home: MediaDetailScreen(item: item, notice: notice)),
  ));
  await tester.pumpAndSettle();
  return (p, api);
}

void main() {
  testWidgets('an item without a name is headed Untitled, not by its link', (tester) async {
    const link = 'https://www.example.com/book/1';
    final api = _FakeApi()..server = {..._raw(), 'name': null, 'link': link};
    final p = MediaProvider(api: api);
    final item = MediaItem.fromJson(api.server);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaDetailScreen(item: item)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Untitled'), findsOneWidget);
    expect(find.text(link), findsNothing);
  });

  testWidgets('+ on progress 3 shows 4 and sends only currentProgress', (tester) async {
    final (_, api) = await _pump(tester);
    expect(find.text('3 / 10'), findsOneWidget);
    await tester.tap(find.byKey(const Key('progress-plus')));
    await tester.pumpAndSettle();
    expect(find.text('4 / 10'), findsOneWidget);
    expect(api.patches, [
      {'currentProgress': 4}
    ]);
    expect(api.patches.single.containsKey('status'), isFalse);
  });

  testWidgets('- at 0 stays 0 and sends nothing', (tester) async {
    final api = _FakeApi()..server = {..._raw(), 'currentProgress': 0, 'total': null};
    final p = MediaProvider(api: api);
    final item = MediaItem.fromJson(api.server);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaDetailScreen(item: item)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('progress-minus')));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
    expect(api.patches, isEmpty);
  });

  testWidgets('types without progress show no progress control', (tester) async {
    await _pump(tester, progress: false);
    expect(find.byKey(const Key('progress-plus')), findsNothing);
    expect(find.byKey(const Key('progress-minus')), findsNothing);
  });

  testWidgets('a refused rating restores the old stars and shows the message', (tester) async {
    final (_, api) = await _pump(tester);
    api.patchReply = {'success': false, 'error': {'message': 'Rating refused'}, 'status': 422};
    // The whole fourth star (right half).
    await tester.tapAt(tester.getCenter(find.byKey(const Key('star-4'))) + const Offset(10, 0));
    await tester.pump();
    expect(api.patches, [
      {'rating': 4}
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Rating refused'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsNWidgets(3));
    expect(find.byIcon(Icons.star_border), findsNWidgets(2));
  });

  testWidgets('left half of a star sets a half rating; tapping the current value clears', (tester) async {
    final (_, api) = await _pump(tester);
    await tester.tapAt(tester.getCenter(find.byKey(const Key('star-4'))) - const Offset(10, 0));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byKey(const Key('star-4'))) - const Offset(10, 0));
    await tester.pumpAndSettle();
    expect(api.patches, [
      {'rating': 3.5},
      {'rating': null},
    ]);
  });

  testWidgets('Delete with 2 children names the count in the confirmation', (tester) async {
    final (_, api) = await _pump(tester, children: [
      {'id': 11, 'name': 'S1', 'status': 'DONE', 'total': 8, 'currentProgress': 8},
      {'id': 12, 'name': 'S2', 'status': 'TODO'},
    ]);
    expect(api.patches, isEmpty);
    expect(find.text('S1'), findsOneWidget);
    expect(find.text('8/8'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Its 2 seasons will be deleted too.'), findsOneWidget);
  });

  testWidgets('edit form sends only changed fields and shows a refusal', (tester) async {
    final api = _FakeApi()..server = {..._raw(), 'notes': 'old'};
    final p = MediaProvider(api: api);
    final item = MediaItem.fromJson(api.server);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaEditScreen(item: item, info: _type())),
    ));
    await tester.enterText(find.byKey(const Key('field-notes')), 'new');
    await tester.enterText(find.byKey(const Key('field-currentProgress')), '-5.');
    api.patchReply = {'success': false, 'error': {'message': 'Nope'}, 'status': 400};
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.patches, [
      {'notes': 'new', 'currentProgress': 5}
    ]);
    expect(find.text('Nope'), findsOneWidget);
    expect(find.byType(MediaEditScreen), findsOneWidget);
  });

  testWidgets('typed progress commits; empty input shows an error and keeps the dialog', (tester) async {
    final (_, api) = await _pump(tester);
    await tester.tap(find.byKey(const Key('progress-value')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a whole number'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '7');
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(api.patches, [
      {'currentProgress': 7}
    ]);
    expect(find.text('7 / 10'), findsOneWidget);
  });

  testWidgets('confirming delete returns to the list', (tester) async {
    final api = _FakeApi();
    final p = MediaProvider(api: api);
    final item = MediaItem.fromJson(_raw());
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MediaDetailScreen(item: item))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(p.itemsByType['SHOW'], isEmpty);
  });

  testWidgets('saving an empty edit closes without a request; a real edit updates the detail', (tester) async {
    final (_, api) = await _pump(tester);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaEditScreen), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaEditScreen), findsNothing);
    expect(api.patches, isEmpty);

    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('field-notes')), 'fresh notes');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaEditScreen), findsNothing);
    expect(api.patches, [
      {'notes': 'fresh notes'}
    ]);
    expect(find.text('fresh notes'), findsOneWidget);
  });

  testWidgets('tapping a child opens it, and returning refetches the parent', (tester) async {
    final (_, api) = await _pump(tester, children: [
      {'id': 11, 'name': 'S1', 'status': 'DONE', 'total': 8, 'currentProgress': 8},
    ]);
    expect(api.gets.where((g) => g.endsWith('/1')).length, 1);
    await tester.tap(find.text('S1'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailScreen, skipOffstage: false), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailScreen), findsOneWidget);
    expect(api.gets.where((g) => g.endsWith('/1')).length, 2);
  });

  testWidgets('quick controls are disabled while an edit is in flight', (tester) async {
    final (_, api) = await _pump(tester);
    api.gate = Completer<void>();
    await tester.tap(find.byKey(const Key('progress-plus')));
    await tester.pump();
    IconButton button(Key k) => tester.widget<IconButton>(find.byKey(k));
    expect(button(const Key('progress-plus')).onPressed, isNull);
    expect(button(const Key('progress-minus')).onPressed, isNull);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.edit_outlined)).onPressed, isNull);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.delete_outline)).onPressed, isNull);
    expect(tester.widget<ActionChip>(find.byType(ActionChip)).onPressed, isNull);
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(button(const Key('progress-plus')).onPressed, isNotNull);
  });

  testWidgets('the add notice shows only when given', (tester) async {
    await _pump(tester, notice: 'Filled in by the weekly update.');
    expect(find.text('Filled in by the weekly update.'), findsOneWidget);
  });

  testWidgets('no notice by default', (tester) async {
    await _pump(tester);
    expect(find.text('Filled in by the weekly update.'), findsNothing);
  });

  testWidgets('a pending label is added by Save, case-insensitively deduped', (tester) async {
    final api = _FakeApi()..server = {..._raw(), 'tags': ['Horror']};
    final p = MediaProvider(api: api);
    final item = MediaItem.fromJson(api.server);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaEditScreen(item: item, info: _type())),
    ));
    await tester.enterText(find.descendant(of: find.byKey(const Key('field-tags')), matching: find.byType(TextField)), 'scary');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.patches, [
      {'tags': ['Horror', 'scary']}
    ]);
  });

  testWidgets('typing an existing label in another case adds nothing', (tester) async {
    final api = _FakeApi()..server = {..._raw(), 'tags': ['Horror']};
    final p = MediaProvider(api: api);
    final item = MediaItem.fromJson(api.server);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaEditScreen(item: item, info: _type())),
    ));
    await tester.enterText(find.descendant(of: find.byKey(const Key('field-tags')), matching: find.byType(TextField)), 'horror');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.patches, isEmpty);
  });

  testWidgets('an initial GET that returns after a quick edit is dropped', (tester) async {
    final api = _FakeApi()..getGate = Completer<void>();
    final item = MediaItem.fromJson(_raw());
    final p = MediaProvider(api: api);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaDetailScreen(item: item)),
    ));
    await tester.pump();
    expect(api.gets, isNotEmpty);
    await tester.tap(find.byKey(const Key('progress-plus')));
    await tester.pump();
    await tester.pump();
    expect(find.text('4 / 10'), findsOneWidget);
    api.getGate!.complete();
    await tester.pumpAndSettle();
    expect(api.patches, [
      {'currentProgress': 4}
    ]);
    expect(find.text('4 / 10'), findsOneWidget);
    expect(p.itemsByType['SHOW']!.first.currentProgress, 4);
  });

  testWidgets('a child opened from a stub cannot be edited until loaded', (tester) async {
    final (_, api) = await _pump(tester, children: [
      {'id': 11, 'name': 'S1', 'status': 'DONE', 'total': 8, 'currentProgress': 8},
    ]);
    await tester.tap(find.text('S1'));
    await tester.pump();
    await tester.pump();
    IconButton edit() => tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.edit_outlined).last);
    expect(edit().onPressed, isNotNull); // fetched: the stub got loaded
    expect(api.gets.any((g) => g.endsWith('/11')), isTrue);
  });

  testWidgets('Edit and Delete stay disabled for an unloaded stub', (tester) async {
    final api = _FakeApi()..getGate = Completer<void>();
    final item = MediaItem.fromJson(_raw());
    final p = MediaProvider(api: api);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaDetailScreen(item: item, complete: false)),
    ));
    await tester.pump();
    IconButton btn(IconData i) => tester.widget<IconButton>(find.widgetWithIcon(IconButton, i));
    expect(btn(Icons.edit_outlined).onPressed, isNull);
    expect(btn(Icons.delete_outline).onPressed, isNull);
    api.getGate!.complete();
    await tester.pumpAndSettle();
    expect(btn(Icons.edit_outlined).onPressed, isNotNull);
    expect(btn(Icons.delete_outline).onPressed, isNotNull);
  });

  testWidgets('a stub whose load was overlapped by a quick edit reloads afterwards', (tester) async {
    final api = _FakeApi()..getGate = Completer<void>()..gate = Completer<void>();
    final item = MediaItem.fromJson(_raw());
    final p = MediaProvider(api: api);
    p.seedForTest(types: [_type()], items: {'SHOW': [item]});
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(home: MediaDetailScreen(item: item, complete: false)),
    ));
    await tester.pump();
    IconButton edit() => tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.edit_outlined));
    await tester.tap(find.byKey(const Key('progress-plus')));
    await tester.pump();
    api.getGate!.complete(); // GET returns mid-edit: dropped
    await tester.pump();
    expect(edit().onPressed, isNull);
    api.gate!.complete(); // patch finishes -> reload
    await tester.pumpAndSettle();
    expect(edit().onPressed, isNotNull);
    expect(api.gets.where((g) => g.endsWith('/1')).length, 2);
  });
}
