import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/config/job_registry.dart';
import 'package:homebase_mobile/providers/media_provider.dart';
import 'package:homebase_mobile/screens/media_detail_screen.dart';
import 'package:homebase_mobile/services/api_service.dart';
import 'package:homebase_mobile/widgets/media_result_card.dart';
import 'package:provider/provider.dart';

Widget _card(Map<String, dynamic> media) => ChangeNotifierProvider(
  create: (_) => MediaProvider(),
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: MediaResultCard(
          result: {'media': media, 'count': 3},
          category: 'novel',
        ),
      ),
    ),
  ),
);

void main() {
  test('the job registry has no media_search job', () {
    dotenv.testLoad(fileInput: 'X_INTERNAL_HEADER=test\nGAS_SECRET=test');
    expect(jobRegistry.any((j) => j.id == 'media_search'), isFalse);
  });

  testWidgets('shows Open when the picked media has an id', (tester) async {
    await tester.pumpWidget(_card({'id': 7, 'name': 'Dune'}));
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('no Open without an id, and no Notion row', (tester) async {
    await tester.pumpWidget(
      _card({'name': 'Dune', 'notionUrl': 'https://example.com/x'}),
    );
    expect(find.text('Open'), findsNothing);
    expect(find.text('Notion'), findsNothing);
  });

  testWidgets('a second Open tap while fetching makes no second request', (tester) async {
    final api = _GateApi();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => MediaProvider(api: api),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MediaResultCard(
              result: {'media': {'id': 7, 'name': 'Dune'}, 'count': 1},
              category: 'novel',
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(find.text('Opening…'), findsOneWidget);
    await tester.tap(find.text('Opening…'));
    await tester.pump();
    expect(api.itemGets, 1); // the second tap sent nothing
    api.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailScreen), findsOneWidget);
    expect(find.text('Open', skipOffstage: false), findsOneWidget);
  });
}

class _GateApi implements ApiService {
  final gate = Completer<void>();
  int itemGets = 0;

  @override
  Future<Map<String, dynamic>> get(String endpoint) async {
    if (endpoint.contains('/media/items/')) {
      itemGets++;
      await gate.future;
      return {
        'success': true,
        'data': {'id': 7, 'mediaType': 'NOVEL', 'name': 'Dune'},
      };
    }
    return {'success': true, 'data': <dynamic>[]};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
