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
  Map<String, dynamic>? patchReply;
  Map<String, dynamic> children = {};
  Map<String, dynamic> server = _raw();

  @override
  Future<Map<String, dynamic>> get(String endpoint) async => {
        'success': true,
        'data': {...server, ...children},
      };

  @override
  Future<Map<String, dynamic>> patch(String endpoint, Map<String, dynamic> body) async {
    patches.add(body);
    return patchReply ?? {'success': true, 'data': {...server, ...body}};
  }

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
      ],
    });

Future<(MediaProvider, _FakeApi)> _pump(WidgetTester tester, {bool progress = true, List<Map<String, dynamic>>? children}) async {
  final api = _FakeApi();
  if (children != null) api.children = {'children': children};
  final p = MediaProvider(api: api);
  final item = MediaItem.fromJson(_raw());
  p.seedForTest(types: [_type(progress: progress)], items: {'SHOW': [item]});
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: p,
    child: MaterialApp(home: MediaDetailScreen(item: item)),
  ));
  await tester.pumpAndSettle();
  return (p, api);
}

void main() {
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
}
