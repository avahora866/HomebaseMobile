import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/providers/youtube_provider.dart';
import 'package:homebase_mobile/screens/youtube_screen.dart';
import 'package:homebase_mobile/services/api_service.dart';
import 'package:provider/provider.dart';

/// Answers from a map of endpoint → response; unknown endpoints fail like Homebase's 404.
class _MapApi implements ApiService {
  final Map<String, Map<String, dynamic>> answers;
  _MapApi(this.answers);
  @override
  Future<Map<String, dynamic>> get(String endpoint) async =>
      answers[endpoint] ?? {'success': false, 'error': {'detail': 'No such playlist'}, 'status': 404};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _ok(Object data) => {'success': true, 'data': data};

Map<String, dynamic> _pl(String id, String displayTitle, {String? area, String? topic}) =>
    {'id': id, 'title': displayTitle, 'itemCount': 3, 'area': area, 'topic': topic, 'displayTitle': displayTitle};

Map<String, dynamic> _v(String id, String title, int seconds) =>
    {'id': id, 'title': title, 'channelTitle': 'Chan', 'durationSeconds': seconds, 'url': 'https://www.youtube.com/watch?v=$id'};

final _playlists = _ok([
  _pl('watch-later', 'Watch Later'),
  _pl('P1', 'Stocks', area: 'Money', topic: 'Stocks'),
  _pl('P2', 'Games', area: 'Recreation', topic: 'Games'),
  _pl('P3', 'Cooking'),
]);

Future<void> _pump(WidgetTester tester, Map<String, Map<String, dynamic>> answers) async {
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) => YouTubeProvider(api: _MapApi(answers)),
    child: const MaterialApp(home: YouTubeScreen()),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists Watch Later first and Zettle display titles', (tester) async {
    await _pump(tester, {'/youtube/playlists': _playlists});
    expect(find.text('Watch Later'), findsOneWidget);
    expect(find.text('Stocks'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Watch Later')).dy, lessThan(tester.getTopLeft(find.text('Stocks')).dy));
    expect(find.text('3 videos  ·  Money'), findsOneWidget);
  });

  testWidgets('choosing an Area narrows the list and enables Topic', (tester) async {
    await _pump(tester, {'/youtube/playlists': _playlists});
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Topic: Any')).onPressed, isNull);
    await tester.tap(find.text('Area: Any'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Money'));
    await tester.pumpAndSettle();
    expect(find.text('Stocks'), findsOneWidget);
    expect(find.text('Games'), findsNothing);
    expect(find.text('Watch Later'), findsNothing);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Topic: Any')).onPressed, isNotNull);
  });

  testWidgets('a playlist shows its videos; Length narrows; Random pick is off when nothing matches', (tester) async {
    await _pump(tester, {
      '/youtube/playlists': _playlists,
      '/youtube/playlists/P1/videos': _ok({
        'videos': [_v('a', 'Short one', 300), _v('b', 'Medium one', 900), _v('c', 'Long one', 4000)],
        'missing': 1,
      }),
    });
    await tester.tap(find.text('Stocks'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3  ·  1 unavailable'), findsOneWidget);
    await tester.tap(find.text('Any length'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medium (10–30 min)').last);
    await tester.pumpAndSettle();
    expect(find.text('Medium one'), findsOneWidget);
    expect(find.text('Short one'), findsNothing);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.casino_outlined)).onPressed, isNotNull);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.casino_outlined)).onPressed, isNull);
  });

  testWidgets('Random pick opens a video', (tester) async {
    await _pump(tester, {
      '/youtube/playlists': _playlists,
      '/youtube/playlists/P1/videos': _ok({'videos': [_v('a', 'Only one', 300)], 'missing': 0}),
    });
    await tester.tap(find.text('Stocks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Random pick'));
    await tester.pumpAndSettle();
    expect(find.text('Open on YouTube'), findsOneWidget);
    expect(find.text('5:00'), findsOneWidget);
  });

  testWidgets('without YouTube set up, Watch Later still lists and opening it explains why', (tester) async {
    await _pump(tester, {
      '/youtube/playlists': _ok([
        {..._pl('watch-later', 'Watch Later'), 'notice': 'Set APP_YOUTUBE_API_KEY and APP_YOUTUBE_CHANNEL_ID on Render to show your playlists'},
      ]),
      '/youtube/playlists/watch-later/videos': {
        'success': false,
        'error': {'detail': 'Set APP_YOUTUBE_API_KEY and APP_YOUTUBE_CHANNEL_ID on Render'},
        'status': 503,
      },
    });
    expect(find.text('Watch Later'), findsOneWidget);
    expect(find.textContaining('to show your playlists'), findsOneWidget);
    expect(find.textContaining('Area:'), findsNothing);
    await tester.tap(find.text('Watch Later'));
    await tester.pumpAndSettle();
    expect(find.textContaining('APP_YOUTUBE_API_KEY'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
