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
}
