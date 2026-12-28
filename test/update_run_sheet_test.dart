import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/models/media.dart';
import 'package:homebase_mobile/providers/media_provider.dart';
import 'package:homebase_mobile/services/api_service.dart';
import 'package:homebase_mobile/widgets/update_run_sheet.dart';
import 'package:provider/provider.dart';

Map<String, dynamic> _ok(Object? data) => {'success': true, 'data': data, 'status': 200};

class _RunApi implements ApiService {
  Map<String, dynamic> latest = _ok({'status': 'none'});
  Map<String, dynamic> startReply = _ok({'status': 'requested', 'type': 'FANFICTION'});
  final posts = <Map<String, dynamic>>[];
  final gets = <String>[];

  @override
  Future<Map<String, dynamic>> get(String endpoint) async {
    gets.add(endpoint);
    if (endpoint == '/media/update-runs/latest') return latest;
    return _ok(<Object>[]);
  }

  @override
  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) async {
    posts.add({'endpoint': endpoint, ...body});
    return startReply;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaTypeInfo _type(String type, String label) => MediaTypeInfo.fromJson({
      'type': type,
      'label': label,
      'addBy': 'link',
      'todoStatus': 'TODO',
      'statuses': ['TODO'],
      'filters': <String>[],
      'sorts': <String>[],
      'fields': <Object>[],
    });

Future<MediaProvider> _pump(WidgetTester tester, _RunApi api) async {
  final p = MediaProvider(api: api);
  p.seedForTest(types: [_type('FANFICTION', 'Fanfiction'), _type('MANGA', 'Manga')], items: {'FANFICTION': [], 'MANGA': []});
  p.selectedType = 'FANFICTION';
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: p,
    child: const MaterialApp(home: Scaffold(body: UpdateRunSheet())),
  ));
  await tester.pump();
  return p;
}

void main() {
  testWidgets('shows the last run and defaults to the type being viewed', (tester) async {
    final api = _RunApi()
      ..latest = _ok({
        'status': 'completed',
        'conclusion': 'failure',
        'type': 'MANGA',
        'finishedAt': DateTime.now().toUtc().toIso8601String(),
        'url': 'https://github.com/x/runs/1',
      });
    await _pump(tester, api);

    expect(find.textContaining('Last run: Manga · failed'), findsOneWidget);
    expect(find.text('GitHub'), findsOneWidget);
    expect(find.text('Fanfiction'), findsOneWidget); // the dropdown's current value
  });

  testWidgets('runs the chosen type, polls while it runs and reloads its list when done', (tester) async {
    final api = _RunApi();
    await _pump(tester, api);

    await tester.tap(find.byKey(const Key('update-run-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manga').last);
    await tester.pumpAndSettle();
    api.startReply = _ok({'status': 'requested', 'type': 'MANGA'});
    await tester.tap(find.text('Run update'));
    await tester.pump();

    expect(api.posts.single, {'endpoint': '/media/update-runs', 'type': 'MANGA'});
    expect(find.textContaining('Manga · starting…'), findsOneWidget);
    final button = tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('Run update'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(button.onPressed, isNull);

    api.latest = _ok({'status': 'completed', 'conclusion': 'success', 'type': 'MANGA', 'finishedAt': DateTime.now().toUtc().toIso8601String()});
    api.gets.clear();
    await tester.pump(updateRunPollInterval);
    await tester.pump();

    expect(find.textContaining('Manga · finished'), findsOneWidget);
    expect(api.gets, ['/media/update-runs/latest', '/media/items?type=MANGA', '/media/items/ready-counts']);
  });

  testWidgets("explains why it can't run", (tester) async {
    final api = _RunApi()
      ..latest = {'success': false, 'error': {'detail': 'set APP_GITHUB_TOKEN on Render.'}, 'status': 503};
    await _pump(tester, api);

    expect(find.textContaining('APP_GITHUB_TOKEN'), findsOneWidget);
  });

  testWidgets("a refused start keeps GitHub's reason on screen", (tester) async {
    final api = _RunApi()
      ..latest = _ok({'status': 'completed', 'conclusion': 'success', 'type': 'ALL', 'finishedAt': DateTime.now().toUtc().toIso8601String()})
      ..startReply = {'success': false, 'error': {'detail': 'Resource not accessible by personal access token'}, 'status': 502};
    await _pump(tester, api);

    await tester.tap(find.text('Run update'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Resource not accessible'), findsOneWidget);
    expect(find.textContaining('All types · finished'), findsOneWidget);
  });
}
