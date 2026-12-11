import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/config/job_registry.dart';
import 'package:homebase_mobile/providers/media_provider.dart';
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
}
