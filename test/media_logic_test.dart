import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/models/media.dart';
import 'package:homebase_mobile/utils/media_logic.dart';

int _nextId = 1;
MediaItem item({
  String? name = 'Untitled',
  String? status,
  String? publicationStatus,
  Object? rating,
  String? summary,
  String? link,
  String? isbn,
  int? total,
  bool? animated,
  int? parentId,
  String? logDate,
  List<String>? fandoms = const [],
  List<String>? tags = const [],
  List<Map<String, dynamic>>? children,
}) {
  return MediaItem.fromJson({
    'id': _nextId++,
    'mediaType': 'FANFICTION',
    'name': name,
    'status': status,
    'publicationStatus': publicationStatus,
    'rating': rating,
    'summary': summary,
    'link': link,
    'isbn': isbn,
    'total': total,
    'animated': animated,
    'parentId': parentId,
    'logDate': logDate,
    'fandoms': fandoms,
    'tags': tags,
    'children': children,
  });
}

const _f = MediaFilters.empty();

void main() {
  group('filterItems', () {
    test('hides children', () {
      final top = item(), child = item(parentId: top.id);
      expect(filterItems([top, child], _f), [top]);
    });
    test('searches names case-insensitively', () {
      final a = item(name: "The Dragon's Fic"), b = item(name: 'Other'), c = item(name: null);
      expect(filterItems([a, b, c], _f.copyWith(search: ' dragon ')), [a]);
    });
    test('matches any selected option', () {
      final a = item(status: 'Caught Up'), b = item(status: 'Updated'), c = item(status: 'TBR'), d = item();
      final f = _f.copyWith(options: {'status': {'Caught Up', 'Updated'}});
      expect(filterItems([a, b, c, d], f), [a, b]);
    });
    test('matches any selected label, excluding empty and missing', () {
      final a = item(fandoms: ['Bleach', 'Naruto']), b = item(fandoms: []), c = item(fandoms: null);
      final f = _f.copyWith(labels: {'fandoms': {'Naruto'}});
      expect(filterItems([a, b, c], f), [a]);
    });
    test('filters by minimum rating', () {
      final items = [3.5, 4, 4.5, null].map((r) => item(rating: r)).toList();
      expect(filterItems(items, _f.copyWith(minRating: 4.0)), [items[1], items[2]]);
    });
    test('keeps only unrated for unrated', () {
      final items = [3.5, null].map((r) => item(rating: r)).toList();
      expect(filterItems(items, _f.copyWith(minRating: 'unrated')), [items[1]]);
    });
    test('filters live action and animated', () {
      final a = item(animated: true), b = item(animated: false), c = item();
      expect(filterItems([a, b, c], _f.copyWith(animated: 'live')), [b]);
      expect(filterItems([a, b, c], _f.copyWith(animated: 'animated')), [a]);
    });
    test('ANDs filters together', () {
      final a = item(status: 'TBR', rating: 5), b = item(status: 'TBR', rating: 2), c = item(status: 'Done', rating: 5);
      final f = _f.copyWith(options: {'status': {'TBR'}}, minRating: 4.0);
      expect(filterItems([a, b, c], f), [a]);
    });
  });

  group('sortItems', () {
    test('name case-insensitive, null last', () {
      final items = [item(name: 'b'), item(name: null), item(name: 'A')];
      expect(sortItems(items, 'name').map((i) => i.name), ['A', 'b', null]);
    });
    test('rating high to low, null last', () {
      final items = [item(rating: 3), item(rating: null), item(rating: 5)];
      expect(sortItems(items, 'rating').map((i) => i.rating), [5, 3, null]);
    });
    test('logDate newest first, null last', () {
      final items = [item(logDate: '2024-01-01'), item(logDate: null), item(logDate: '2025-06-01')];
      expect(sortItems(items, 'logDate').map((i) => i.logDate), ['2025-06-01', '2024-01-01', null]);
    });
    test('ties keep their order and input is not mutated', () {
      final items = [item(name: 'b', rating: 3), item(name: 'a', rating: 3), item(name: 'c', rating: 3)];
      final copy = [...items];
      expect(sortItems(items, 'rating'), copy);
      expect(items, copy);
    });
  });

  test('labelOptions is distinct, sorted, top-level only', () {
    final top = item(fandoms: ['b', 'A']), top2 = item(fandoms: ['b', 'c']), nul = item(fandoms: null);
    final child = item(parentId: top.id, fandoms: ['Z']);
    expect(labelOptions([top, top2, nul, child], 'fandoms'), ['A', 'b', 'c']);
  });

  group('buildPatch', () {
    const fields = [
      MediaFieldInfo(key: 'name', label: 'Name', input: 'text'),
      MediaFieldInfo(key: 'summary', label: 'Summary', input: 'longtext'),
      MediaFieldInfo(key: 'rating', label: 'Rating', input: 'rating'),
      MediaFieldInfo(key: 'tags', label: 'Tags', input: 'labels'),
      MediaFieldInfo(key: 'total', label: 'Total', input: 'number'),
      MediaFieldInfo(key: 'animated', label: 'Animated', input: 'boolean'),
    ];
    final original = item(name: 'N', summary: 'S', rating: 4, tags: ['a', 'b'], total: 3);
    Map<String, dynamic> same() => {'name': 'N', 'summary': 'S', 'rating': 4.0, 'tags': ['a', 'b'], 'total': 3};

    test('empty when unchanged', () => expect(buildPatch(original, same(), fields), {}));
    test('changed name', () => expect(buildPatch(original, {...same(), 'name': 'M'}, fields), {'name': 'M'}));
    test('cleared summary', () => expect(buildPatch(original, {...same(), 'summary': ''}, fields), {'summary': null}));
    test('cleared rating', () => expect(buildPatch(original, {...same(), 'rating': null}, fields), {'rating': null}));
    test('half rating stays double', () => expect(buildPatch(original, {...same(), 'rating': 4.5}, fields), {'rating': 4.5}));
    test('reordered tags', () => expect(buildPatch(original, {...same(), 'tags': ['b', 'a']}, fields), {}));
    test('emptied tags', () => expect(buildPatch(original, {...same(), 'tags': <String>[]}, fields), {'tags': <String>[]}));
    test('non-field key ignored', () => expect(buildPatch(original, {...same(), 'logDate': 'x'}, fields), {}));
    test('absent keys skipped', () => expect(buildPatch(original, {}, fields), {}));
    test('unparseable numbers dropped', () {
      expect(buildPatch(original, {...same(), 'total': 'abc'}, fields), {});
      expect(buildPatch(original, {...same(), 'total': double.nan}, fields), {});
      expect(buildPatch(original, {...same(), 'total': double.infinity}, fields), {});
    });
    test('number strings become int', () => expect(buildPatch(original, {...same(), 'total': '12'}, fields), {'total': 12}));
    test('boolean set and cleared', () {
      expect(buildPatch(original, {'animated': true}, fields), {'animated': true});
      expect(buildPatch(original, {'animated': ''}, fields), {});
    });
  });

  test('ratingSteps', () {
    expect(ratingSteps(true), [0, 1, 2, 3, 4, 5]);
    final s = ratingSteps(false);
    expect(s.length, 11);
    expect(s, contains(3.5));
  });

  test('nextProgress', () {
    expect(nextProgress(null, 1), 1);
    expect(nextProgress(0, -1), 0);
    expect(nextProgress(12, 1), 13);
  });

  test('displayName prefers name, then link, then isbn', () {
    expect(displayName(item(name: 'A', link: 'http://x')), 'A');
    expect(displayName(item(name: null, link: 'http://x', isbn: '1')), 'http://x');
    expect(displayName(item(name: null, isbn: '978')), '978');
    expect(displayName(item(name: null)), isNull);
  });

  group('deleteConfirmText', () {
    final kids = [
      for (final id in [1, 2]) {'id': id, 'name': null, 'status': null, 'total': null, 'currentProgress': null},
    ];
    test('plain without children', () {
      expect(deleteConfirmText(item(name: 'Dune'), null), 'Delete "Dune"?');
      expect(deleteConfirmText(item(name: 'Dune', children: []), 'Season'), 'Delete "Dune"?');
    });
    test('names how many children go too', () {
      expect(deleteConfirmText(item(name: 'Show', children: kids), 'Season'),
          'Delete "Show"? Its 2 seasons will be deleted too.');
      expect(deleteConfirmText(item(name: 'Show', children: kids.sublist(0, 1)), 'Issue'),
          'Delete "Show"? Its 1 issue will be deleted too.');
    });
  });

  group('MediaTypeInfo', () {
    final info = MediaTypeInfo.fromJson({
      'type': 'FANFICTION',
      'label': 'Fanfiction',
      'addBy': 'link',
      'todoStatus': 'TBR',
      'statuses': ['TBR', 'Updated', 'Caught Up', 'Reading', 'DNF', 'Read'],
      'publicationStatuses': ['Hiatus', 'In Progress', 'Completed', 'Unknown'],
      'kinds': [],
      'wholeStarsOnly': false,
      'hasCaughtUp': true,
      'parentKind': null,
      'childKind': null,
      'fields': [
        {'key': 'name', 'label': 'Name', 'input': 'text'},
        {'key': 'currentProgress', 'label': 'Current progress', 'input': 'number'},
      ],
      'readOnly': [
        {'key': 'kind', 'label': 'Kind', 'input': 'text'},
      ],
      'filters': ['status'],
      'sorts': ['name', 'rating', 'logDate'],
    });
    test('parses', () {
      expect(info.hasProgress, isTrue);
      expect(info.statuses, ['TBR', 'Updated', 'Caught Up', 'Reading', 'DNF', 'Read']);
      expect(info.hasCaughtUp, isTrue);
      expect(info.childKind, isNull);
    });
    test('fieldLabel looks in fields and readOnly, else the key', () {
      expect(fieldLabel(info, 'currentProgress'), 'Current progress');
      expect(fieldLabel(info, 'kind'), 'Kind');
      expect(fieldLabel(info, 'mystery'), 'mystery');
    });
  });

  test('MediaItem parses int and double ratings', () {
    expect(item(rating: 4).rating, 4.0);
    expect(item(rating: 4.5).rating, 4.5);
  });

  group('errorMessage', () {
    test('null on success', () => expect(errorMessage({'success': true, 'data': 1}), isNull));
    test('picks message, then detail, then raw', () {
      expect(errorMessage({'success': false, 'error': {'message': 'm', 'detail': 'd'}}), 'm');
      expect(errorMessage({'success': false, 'error': {'detail': 'd'}}), 'd');
      expect(errorMessage({'success': false, 'error': 'plain', 'status': 500}), 'plain');
      expect(errorMessage({'success': false, 'status': 502}), 'Unknown error (502)');
    });
    test('a thrown network failure is "Couldn\'t reach Homebase"', () {
      expect(errorMessage(Exception('Connection refused')), "Couldn't reach Homebase");
    });
  });

  group('filterSummary', () {
    test('says Any, the value, or how many', () {
      expect(filterSummary(const []), 'Any');
      expect(filterSummary(const ['Naruto']), 'Naruto');
      expect(filterSummary(const ['A', 'B']), '2 selected');
    });
  });

  group('matchOptions', () {
    const opts = ['Naruto', 'Bleach', 'One Piece'];
    test('returns everything for a blank query', () {
      expect(matchOptions(opts, ''), opts);
      expect(matchOptions(opts, '  '), opts);
    });
    test('matches any part of a name, ignoring case, in order', () {
      expect(matchOptions(opts, 'nar'), ['Naruto']);
      expect(matchOptions(opts, 'E'), ['Bleach', 'One Piece']);
      expect(matchOptions(opts, 'zzz'), isEmpty);
    });
  });

  group('runSummary', () {
    final now = DateTime(2026, 12, 13, 12);
    const labels = {'MANGA': 'Manga'};
    UpdateRun run({String status = 'completed', String? conclusion = 'success', String? type = 'ALL', DateTime? finished}) =>
        UpdateRun(
          status: status,
          conclusion: conclusion,
          type: type,
          startedAt: DateTime(2026, 12, 13, 10, 31),
          finishedAt: finished ?? DateTime(2026, 12, 13, 10, 42),
          url: 'u',
        );

    test('describes each state with the type and time', () {
      expect(runSummary(run(), labels, now), 'All types · finished 10:42');
      expect(runSummary(run(conclusion: 'failure', type: 'MANGA'), labels, now), 'Manga · failed 10:42');
      expect(runSummary(run(conclusion: 'cancelled'), labels, now), 'All types · cancelled 10:42');
      expect(runSummary(run(status: 'in_progress'), labels, now), 'All types · running since 10:31');
      expect(runSummary(run(status: 'queued'), labels, now), 'All types · queued');
      expect(runSummary(run(status: 'requested'), labels, now), 'All types · starting…');
    });

    test('adds the date for other days and copes with unknown types and no runs', () {
      expect(runSummary(run(finished: DateTime(2026, 12, 8, 2, 40)), labels, now), 'All types · finished 8 Dec 02:40');
      expect(runSummary(run(type: null), labels, now), 'Update · finished 10:42');
      expect(runSummary(run(status: 'none'), labels, now), 'No updates run yet');
      expect(runSummary(run(conclusion: 'timed_out'), labels, now), 'All types · timed out 10:42');
      expect(runSummary(run(conclusion: null), labels, now), 'All types · finished 10:42');
    });
  });

  group('updated list helpers', () {
    MediaItem m(int id, {String type = 'FANFICTION', int? total, int? progress}) =>
        MediaItem.fromJson({'id': id, 'mediaType': type, 'total': total, 'currentProgress': progress});

    test('newCount only when both numbers are known and the total is ahead', () {
      expect(newCount(m(1, total: 15, progress: 12)), 3);
      expect(newCount(m(1, total: 15)), isNull);
      expect(newCount(m(1, progress: 3)), isNull);
      expect(newCount(m(1, total: 10, progress: 12)), isNull);
      expect(newCount(m(1, total: 10, progress: 10)), isNull);
    });

    test('groupByType follows the types order and drops empty groups', () {
      final types = [
        MediaTypeInfo.fromJson({'type': 'FANFICTION', 'label': 'Fanfiction', 'addBy': 'link', 'todoStatus': 'TBR'}),
        MediaTypeInfo.fromJson({'type': 'NOVEL', 'label': 'Novel', 'addBy': 'isbn', 'todoStatus': 'TBR'}),
        MediaTypeInfo.fromJson({'type': 'MANGA', 'label': 'Manga', 'addBy': 'link', 'todoStatus': 'TBR'}),
      ];
      final groups = groupByType([m(1, type: 'MANGA'), m(2), m(3, type: 'MANGA')], types);
      expect(groups.map((g) => '${g.label}: ${g.items.map((i) => i.id).join(',')}').toList(), ['Fanfiction: 2', 'Manga: 1,3']);
    });
  });
}
