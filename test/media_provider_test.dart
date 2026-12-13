import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/models/media.dart';
import 'package:homebase_mobile/providers/media_provider.dart';
import 'package:homebase_mobile/services/api_service.dart';

class _Call {
  final String method;
  final String endpoint;
  final Map<String, dynamic>? body;
  final Completer<Map<String, dynamic>> reply = Completer();
  _Call(this.method, this.endpoint, this.body);
}

/// Records every call and answers it only when the test says so.
class _FakeApi implements ApiService {
  final calls = <_Call>[];
  Future<Map<String, dynamic>> _record(String m, String e, [Map<String, dynamic>? b]) {
    final c = _Call(m, e, b);
    calls.add(c);
    return c.reply.future;
  }

  _Call callTo(String method, String endpoint) =>
      calls.lastWhere((c) => c.method == method && c.endpoint == endpoint);

  static void ok(_Call c, Object? data) => c.reply.complete({'success': true, 'data': data});
  static void refuse(_Call c, String message) => c.reply.complete({
        'success': false,
        'error': {'message': message},
        'status': 400,
      });

  @override
  Future<Map<String, dynamic>> get(String endpoint) => _record('GET', endpoint);
  @override
  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) => _record('POST', endpoint, body);
  @override
  Future<Map<String, dynamic>> patch(String endpoint, Map<String, dynamic> body) => _record('PATCH', endpoint, body);
  @override
  Future<Map<String, dynamic>> delete(String endpoint) => _record('DELETE', endpoint);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> json(int id, {String type = 'FANFICTION', Map<String, dynamic> extra = const {}}) =>
    {'id': id, 'mediaType': type, 'name': 'Item $id', ...extra};

MediaItem item(int id, {Map<String, dynamic> extra = const {}}) => MediaItem.fromJson(json(id, extra: extra));

Map<String, dynamic> typeJson(String type) => {
      'type': type,
      'label': type,
      'addBy': 'link',
      'todoStatus': 'TODO',
      'statuses': ['TODO', 'DONE'],
      'sorts': ['name', 'rating'],
    };

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late _FakeApi api;
  late MediaProvider p;
  setUp(() {
    api = _FakeApi();
    p = MediaProvider(api: api, wakingDelay: const Duration(milliseconds: 30));
  });

  test('selectType caches the list; force reloads', () async {
    final f = p.selectType('FANFICTION');
    expect(p.loading, isTrue);
    _FakeApi.ok(api.callTo('GET', '/media/items?type=FANFICTION'), [json(1), json(2)]);
    await f;
    expect(p.loading, isFalse);
    expect(p.itemsByType['FANFICTION']!.length, 2);

    await p.selectType('FANFICTION');
    expect(api.calls.length, 1);

    final r = p.selectType('FANFICTION', force: true);
    expect(api.calls.length, 2);
    _FakeApi.ok(api.calls.last, [json(3)]);
    await r;
    expect(p.itemsByType['FANFICTION']!.single.id, 3);
  });

  test('waking turns on after the delay and off when done', () async {
    final f = p.selectType('FANFICTION');
    expect(p.waking, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(p.waking, isTrue);
    _FakeApi.ok(api.calls.last, []);
    await f;
    expect(p.waking, isFalse);
    expect(p.loading, isFalse);
  });

  test('overlapping loads do not clear loading/waking early', () async {
    final t = p.loadTypes();
    final f = p.selectType('FANFICTION');
    _FakeApi.ok(api.callTo('GET', '/media/types'), [typeJson('FANFICTION')]);
    await t;
    expect(p.types.single.type, 'FANFICTION');
    expect(p.loading, isTrue);
    _FakeApi.ok(api.callTo('GET', '/media/items?type=FANFICTION'), []);
    await f;
    expect(p.loading, isFalse);
  });

  test('a stale response for the same type is ignored', () async {
    final first = p.selectType('FANFICTION');
    final second = p.selectType('FANFICTION', force: true);
    _FakeApi.ok(api.calls[1], [json(2)]);
    await second;
    _FakeApi.ok(api.calls[0], [json(1)]);
    await first;
    expect(p.itemsByType['FANFICTION']!.single.id, 2);
  });

  test('network failure sets the friendly error; cached switch clears it', () async {
    final f = p.selectType('FANFICTION');
    api.calls.last.reply.completeError(Exception('down'));
    await f;
    expect(p.error, "Couldn't reach Homebase");
    expect(p.itemsByType.containsKey('FANFICTION'), isFalse);

    p.seedForTest(items: {'BOOK': []});
    await p.selectType('BOOK');
    expect(p.error, isNull);
  });

  test('successful loadTypes clears error', () async {
    final f = p.selectType('FANFICTION');
    api.calls.last.reply.completeError(Exception('down'));
    await f;
    final t = p.loadTypes();
    _FakeApi.ok(api.callTo('GET', '/media/types'), [typeJson('FANFICTION')]);
    await t;
    expect(p.error, isNull);
  });

  test('visibleItems filters and sorts the selected type', () async {
    p.seedForTest(
      types: [MediaTypeInfo.fromJson(typeJson('FANFICTION'))],
      items: {'FANFICTION': [item(1, extra: {'name': 'b'}), item(2, extra: {'name': 'a'}), item(3, extra: {'name': 'c', 'parentId': 1})]},
    );
    p.selectedType = 'FANFICTION';
    expect(p.visibleItems().map((i) => i.id), [2, 1]);
    expect(p.topLevelCount(), 2);
    p.setFilters(const MediaFilters(search: 'b'));
    expect(p.visibleItems().map((i) => i.id), [1]);
  });

  test('quickPatch applies optimistically then takes the server item', () async {
    p.seedForTest(items: {'FANFICTION': [item(1, extra: {'rating': 2.0})]});
    final f = p.quickPatch(item(1, extra: {'rating': 2.0}), {'rating': 4.5});
    expect(p.busy, isTrue);
    expect(p.itemsByType['FANFICTION']!.single.rating, 4.5);
    final c = api.callTo('PATCH', '/media/items/1');
    expect(c.body, {'rating': 4.5});
    _FakeApi.ok(c, json(1, extra: {'rating': 4.5, 'name': 'Server'}));
    final (updated, err) = await f;
    expect(err, isNull);
    expect(updated!.name, 'Server');
    expect(p.itemsByType['FANFICTION']!.single.name, 'Server');
    expect(p.busy, isFalse);
  });

  test('quickPatch refusal restores the old rating and returns the message', () async {
    final original = item(1, extra: {'rating': 2.0});
    p.seedForTest(items: {'FANFICTION': [original]});
    final f = p.quickPatch(original, {'rating': 4.5});
    _FakeApi.refuse(api.callTo('PATCH', '/media/items/1'), 'Whole stars only');
    final (updated, err) = await f;
    expect(updated, isNull);
    expect(err, 'Whole stars only');
    expect(p.itemsByType['FANFICTION']!.single.rating, 2.0);
    expect(p.busy, isFalse);
  });

  test('quickPatch network failure restores and reports', () async {
    final original = item(1, extra: {'rating': 2.0});
    p.seedForTest(items: {'FANFICTION': [original]});
    final f = p.quickPatch(original, {'rating': 4.5});
    api.callTo('PATCH', '/media/items/1').reply.completeError(Exception('down'));
    final (_, err) = await f;
    expect(err, "Couldn't reach Homebase");
    expect(p.itemsByType['FANFICTION']!.single.rating, 2.0);
  });

  test('edits are serialized while one is in flight', () async {
    final a = item(1, extra: {'rating': 2.0});
    p.seedForTest(items: {'FANFICTION': [a, item(2)]});
    final f = p.quickPatch(a, {'rating': 3.0});
    final skipped = await p.quickPatch(item(2), {'rating': 5.0});
    expect(skipped, (null, null));
    expect(await p.caughtUp(item(2)), (null, null));
    expect(await p.delete(item(2)), (false, null));
    expect(api.calls.length, 1);
    _FakeApi.ok(api.calls.single, json(1, extra: {'rating': 3.0}));
    await f;
    final g = p.quickPatch(item(2), {'rating': 5.0});
    expect(api.calls.length, 2);
    _FakeApi.ok(api.calls.last, json(2, extra: {'rating': 5.0}));
    await g;
  });

  test('null children in the response keep the previous children', () async {
    final a = item(1, extra: {'children': [{'id': 9, 'name': 'S1'}]});
    p.seedForTest(items: {'FANFICTION': [a]});
    final f = p.quickPatch(a, {'status': 'DONE'});
    _FakeApi.ok(api.callTo('PATCH', '/media/items/1'), json(1, extra: {'status': 'DONE'}));
    final (updated, _) = await f;
    expect(updated!.children!.single.id, 9);
    expect(p.itemsByType['FANFICTION']!.single.children!.single.id, 9);
  });

  test('quickPatch on an uncached child item just returns the result', () async {
    p.seedForTest(items: {'FANFICTION': [item(1)]});
    final child = item(9, extra: {'parentId': 1, 'currentProgress': 1});
    final f = p.quickPatch(child, {'currentProgress': 2});
    _FakeApi.ok(api.callTo('PATCH', '/media/items/9'), json(9, extra: {'parentId': 1, 'currentProgress': 2}));
    final (updated, err) = await f;
    expect(err, isNull);
    expect(updated!.currentProgress, 2);
    expect(p.itemsByType['FANFICTION']!.length, 1);
  });

  test('caughtUp posts and replaces the item', () async {
    p.seedForTest(items: {'FANFICTION': [item(1)]});
    final f = p.caughtUp(item(1));
    _FakeApi.ok(api.callTo('POST', '/media/items/1/caught-up'), json(1, extra: {'currentProgress': 12}));
    final (updated, err) = await f;
    expect(err, isNull);
    expect(updated!.currentProgress, 12);
    expect(p.itemsByType['FANFICTION']!.single.currentProgress, 12);
  });

  test('save with an empty patch makes no request', () async {
    final a = item(1);
    final (updated, err) = await p.save(a, {});
    expect(updated, a);
    expect(err, isNull);
    expect(api.calls, isEmpty);
  });

  test('delete removes from cache; failure keeps it', () async {
    p.seedForTest(items: {'FANFICTION': [item(1), item(2)]});
    final f = p.delete(item(1));
    _FakeApi.refuse(api.callTo('DELETE', '/media/items/1'), 'Nope');
    expect(await f, (false, 'Nope'));
    expect(p.itemsByType['FANFICTION']!.length, 2);

    final g = p.delete(item(1));
    _FakeApi.ok(api.calls.last, null);
    expect(await g, (true, null));
    expect(p.itemsByType['FANFICTION']!.map((i) => i.id), [2]);
  });

  test('create appends when the type is cached, returns the item', () async {
    p.seedForTest(items: {'FANFICTION': [item(1)]});
    final f = p.create('FANFICTION', {'link': 'http://x'});
    final c = api.callTo('POST', '/media/items');
    expect(c.body, {'link': 'http://x', 'mediaType': 'FANFICTION'});
    _FakeApi.ok(c, json(5));
    final (created, err) = await f;
    expect(err, isNull);
    expect(created!.id, 5);
    expect(p.itemsByType['FANFICTION']!.map((i) => i.id), [1, 5]);
  });

  test('create does not cache a list for an uncached type', () async {
    final f = p.create('BOOK', {'isbn': '1'});
    _FakeApi.ok(api.calls.last, json(5, type: 'BOOK'));
    await f;
    expect(p.itemsByType.containsKey('BOOK'), isFalse);
  });

  test('a throwing optimistic step releases busy so later edits still go through', () async {
    p.seedForTest(items: {'FANFICTION': [item(1), item(2)]});
    final (updated, err) = await p.quickPatch(item(1), {'children': 5});
    expect(updated, isNull);
    expect(err, isNotNull);
    expect(p.busy, isFalse);
    expect(api.calls, isEmpty);
    final f = p.quickPatch(item(2), {'rating': 3.0});
    _FakeApi.ok(api.callTo('PATCH', '/media/items/2'), json(2, extra: {'rating': 3.0}));
    expect((await f).$1!.rating, 3.0);
  });

  test('a failed load only sets error when its type is still selected', () async {
    final a = p.selectType('FANFICTION');
    final b = p.selectType('BOOK');
    _FakeApi.refuse(api.callTo('GET', '/media/items?type=FANFICTION'), 'Old failure');
    await a;
    expect(p.error, isNull);
    api.callTo('GET', '/media/items?type=BOOK').reply.completeError(Exception('down'));
    await b;
    expect(p.error, "Couldn't reach Homebase");
  });

  test('dispose cancels the waking timer and later completions do not notify', () async {
    final f = p.selectType('FANFICTION');
    p.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(p.waking, isFalse);
    _FakeApi.ok(api.calls.last, []);
    await f;
  });

  group('update runs', () {
    test('startUpdateRun posts the type (null for all) and parses the run', () async {
      final f = p.startUpdateRun('MANGA');
      final call = api.callTo('POST', '/media/update-runs');
      expect(call.body, {'type': 'MANGA'});
      _FakeApi.ok(call, {'status': 'requested', 'conclusion': null, 'type': 'MANGA', 'startedAt': '2026-12-13T10:00:00Z', 'finishedAt': null, 'url': null});
      final (run, err) = await f;
      expect(err, isNull);
      expect(run!.status, 'requested');
      expect(run.isActive, isTrue);
      expect(run.startedAt, DateTime.utc(2026, 12, 13, 10));

      final g = p.startUpdateRun(null);
      expect(api.callTo('POST', '/media/update-runs').body, {'type': null});
      _FakeApi.refuse(api.callTo('POST', '/media/update-runs'), 'An update is already running (Manga).');
      expect((await g).$2, 'An update is already running (Manga).');
    });

    test('latestUpdateRun reads the last run or the reason it cannot', () async {
      final f = p.latestUpdateRun();
      _FakeApi.ok(api.callTo('GET', '/media/update-runs/latest'),
          {'status': 'completed', 'conclusion': 'failure', 'type': 'ALL', 'startedAt': null, 'finishedAt': '2026-12-13T10:42:00Z', 'url': 'u'});
      final (run, _) = await f;
      expect(run!.conclusion, 'failure');
      expect(run.isActive, isFalse);
      expect(run.url, 'u');

      final g = p.latestUpdateRun();
      api.callTo('GET', '/media/update-runs/latest').reply.completeError(Exception('down'));
      expect((await g).$2, "Couldn't reach Homebase");
    });

    test('reloadAfterRun refreshes only the cached types the run covered, without selecting them', () async {
      final a = p.selectType('FANFICTION');
      _FakeApi.ok(api.callTo('GET', '/media/items?type=FANFICTION'), []);
      await a;
      final b = p.selectType('MANGA');
      _FakeApi.ok(api.callTo('GET', '/media/items?type=MANGA'), []);
      await b;
      api.calls.clear();

      final r = p.reloadAfterRun('FANFICTION');
      final lists = api.calls.where((c) => c.endpoint.startsWith('/media/items?type=')).toList();
      expect(lists.map((c) => c.endpoint), ['/media/items?type=FANFICTION']);
      expect(api.calls.map((c) => c.endpoint), contains('/media/items/updated'));
      _FakeApi.ok(lists.single, [json(9)]);
      await r;
      expect(p.itemsByType['FANFICTION']!.single.id, 9);
      expect(p.selectedType, 'MANGA');

      api.calls.clear();
      final all = p.reloadAfterRun('ALL');
      expect(api.calls.map((c) => c.endpoint).toSet(),
          {'/media/items?type=FANFICTION', '/media/items?type=MANGA', '/media/items/updated'});
      for (final c in [...api.calls]) {
        _FakeApi.ok(c, []);
      }
      await all;
    });
  });

  group('updated list', () {
    Map<String, dynamic> upd(int id, {String type = 'FANFICTION', String status = 'Updated'}) =>
        json(id, type: type, extra: {'status': status});

    test('loadUpdated fills the list; a failure keeps it and says why', () async {
      final f = p.loadUpdated();
      expect(p.updatedLoading, isTrue);
      _FakeApi.ok(api.callTo('GET', '/media/items/updated'), [upd(1), upd(2, type: 'MANGA')]);
      await f;
      expect(p.updated!.map((i) => i.id), [1, 2]);
      expect(p.updatedLoading, isFalse);

      final g = p.loadUpdated();
      api.callTo('GET', '/media/items/updated').reply.completeError(Exception('down'));
      await g;
      expect(p.updated!.map((i) => i.id), [1, 2]);
      expect(p.updatedError, "Couldn't reach Homebase");
    });

    test('openUpdated shows the list; choosing a type leaves it', () async {
      p.openUpdated();
      expect(p.showUpdated, isTrue);
      _FakeApi.ok(api.callTo('GET', '/media/items/updated'), []);
      final s = p.selectType('FANFICTION');
      expect(p.showUpdated, isFalse);
      _FakeApi.ok(api.callTo('GET', '/media/items?type=FANFICTION'), []);
      await s;
    });

    test('caught up removes an item from the list; deleting does too', () async {
      final f = p.loadUpdated();
      _FakeApi.ok(api.callTo('GET', '/media/items/updated'), [upd(1), upd(2)]);
      await f;

      final c = p.caughtUp(p.updated!.first);
      _FakeApi.ok(api.callTo('POST', '/media/items/1/caught-up'), upd(1, status: 'Caught Up'));
      await c;
      expect(p.updated!.map((i) => i.id), [2]);

      final d = p.delete(p.updated!.first);
      _FakeApi.ok(api.callTo('DELETE', '/media/items/2'), null);
      await d;
      expect(p.updated, isEmpty);
    });

    test('an edit that makes an item Updated adds it', () async {
      final f = p.loadUpdated();
      _FakeApi.ok(api.callTo('GET', '/media/items/updated'), []);
      await f;
      final e = p.quickPatch(MediaItem.fromJson(json(5)), {'status': 'Updated'});
      _FakeApi.ok(api.callTo('PATCH', '/media/items/5'), upd(5));
      await e;
      expect(p.updated!.map((i) => i.id), [5]);
    });
  });
}
