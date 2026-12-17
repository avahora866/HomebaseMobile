import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:homebase_mobile/models/project.dart';
import 'package:homebase_mobile/models/project_relation.dart';
import 'package:homebase_mobile/providers/project_provider.dart';
import 'package:homebase_mobile/screens/project_detail_screen.dart';
import 'package:homebase_mobile/services/api_service.dart';
import 'package:homebase_mobile/theme/app_theme.dart';

const _blockedByJson = {
  'id': 1,
  'type': 'BLOCKS',
  'direction': 'INCOMING',
  'label': 'Blocked by',
  'otherProjectId': 2,
  'otherProjectName': 'House move',
  'otherProjectStatus': 'IN_PROGRESS',
};

Project _project(int id, String name) => Project(
      id: id,
      name: name,
      status: ProjectStatus.idea,
      categoryId: 1,
      categoryName: 'Home',
      taskCount: 0,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

/// Records writes and answers each endpoint with a canned response.
class _FakeApi implements ApiService {
  final responses = <String, Map<String, dynamic>>{};
  final posts = <String, Map<String, dynamic>>{};
  final deletes = <String>[];
  bool offline = false;

  Map<String, dynamic> _answer(String key) {
    if (offline) throw Exception('Connection refused');
    return responses[key] ?? {'success': true, 'data': []};
  }

  @override
  Future<Map<String, dynamic>> get(String endpoint) async => _answer('GET $endpoint');
  @override
  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) async {
    posts[endpoint] = body;
    return _answer('POST $endpoint');
  }

  @override
  Future<Map<String, dynamic>> delete(String endpoint) async {
    deletes.add(endpoint);
    return _answer('DELETE $endpoint');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('ProjectRelation.fromJson reads every field', () {
    final r = ProjectRelation.fromJson(_blockedByJson);
    expect(r.id, 1);
    expect(r.type, RelationType.blocks);
    expect(r.direction, RelationDirection.incoming);
    expect(r.label, 'Blocked by');
    expect(r.otherProjectId, 2);
    expect(r.otherProjectName, 'House move');
    expect(r.otherProjectStatus, ProjectStatus.inProgress);
  });

  test('relationOptions offer the five labels, blockers first, mapped to type and direction', () {
    expect(relationOptions.map((o) => o.label).toList(),
        ['Blocked by', 'Blocks', 'Upgrade of', 'Upgraded by', 'Relates to']);
    expect(relationOptions[0].type, RelationType.blocks);
    expect(relationOptions[0].direction, RelationDirection.incoming);
    expect(relationOptions[2].type, RelationType.upgrade);
    expect(relationOptions[2].direction, RelationDirection.outgoing);
  });

  test('relationCandidates excludes self and sorts by name', () {
    final all = [_project(1, 'kitchen reno'), _project(2, 'House move'), _project(3, 'Garden')];
    expect(relationCandidates(all, 2).map((p) => p.name).toList(), ['Garden', 'kitchen reno']);
  });

  group('ProjectProvider relations', () {
    test('loadRelations fills relationsFor', () async {
      final api = _FakeApi()
        ..responses['GET /projects/1/relations'] = {
          'success': true,
          'data': [_blockedByJson]
        };
      final provider = ProjectProvider(api: api);
      await provider.loadRelations(1);
      expect(provider.relationsFor(1).single.label, 'Blocked by');
    });

    test('createRelation posts type, direction and other project, then reloads', () async {
      final api = _FakeApi()..responses['POST /projects/1/relations'] = {'success': true, 'data': _blockedByJson};
      final provider = ProjectProvider(api: api);
      api.responses['GET /projects/1/relations'] = {
        'success': true,
        'data': [_blockedByJson]
      };
      final error = await provider.createRelation(1,
          type: RelationType.blocks, direction: RelationDirection.outgoing, otherProjectId: 2);
      expect(error, isNull);
      expect(api.posts['/projects/1/relations'], {'type': 'BLOCKS', 'direction': 'OUTGOING', 'otherProjectId': 2});
      expect(provider.relationsFor(1), hasLength(1));
    });

    test('a refused link returns the server reason', () async {
      final api = _FakeApi()
        ..responses['POST /projects/1/relations'] = {
          'success': false,
          'status': 409,
          'error': {'status': 409, 'detail': 'Those projects are already linked that way'},
        };
      final provider = ProjectProvider(api: api);
      final error = await provider.createRelation(1,
          type: RelationType.relates, direction: RelationDirection.outgoing, otherProjectId: 2);
      expect(error, 'Those projects are already linked that way');
    });

    test('deleteRelation deletes by relation id and reloads', () async {
      final api = _FakeApi()..responses['DELETE /projects/2/relations/1'] = {'success': true, 'data': null};
      final provider = ProjectProvider(api: api)
        ..seedRelationsForTest(2, [ProjectRelation.fromJson(_blockedByJson)]);
      final error = await provider.deleteRelation(2, 1);
      expect(error, isNull);
      expect(api.deletes, ['/projects/2/relations/1']);
      expect(provider.relationsFor(2), isEmpty);
    });

    test('offline loadRelations keeps the cache and does not throw', () async {
      final api = _FakeApi()..offline = true;
      final provider = ProjectProvider(api: api)
        ..seedRelationsForTest(1, [ProjectRelation.fromJson(_blockedByJson)]);
      await provider.loadRelations(1);
      expect(provider.relationsFor(1), hasLength(1));
    });
  });

  testWidgets('project screen lists linked projects', (tester) async {
    final provider = ProjectProvider(api: _FakeApi())
      ..status = ProjectTrackerStatus.success
      ..categories = [ProjectCategory(id: 1, name: 'Home')]
      ..projects = [_project(1, 'Kitchen reno'), _project(2, 'House move')];

    await tester.pumpWidget(ChangeNotifierProvider<ProjectProvider>.value(
      value: provider,
      child: MaterialApp(theme: AppTheme.theme, home: const ProjectDetailScreen(projectId: 1)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No linked projects.'), findsOneWidget);

    provider.seedRelationsForTest(1, [ProjectRelation.fromJson(_blockedByJson)]);
    await tester.pumpAndSettle();
    expect(find.text('LINKED PROJECTS'), findsOneWidget);
    expect(find.text('Blocked by'), findsOneWidget);
    expect(find.text('House move'), findsOneWidget);
    expect(find.text('+ Add Link'), findsOneWidget);
  });

  testWidgets('coming back from a linked project refreshes the links', (tester) async {
    final api = _FakeApi()
      ..responses['GET /projects/1/relations'] = {
        'success': true,
        'data': [_blockedByJson]
      };
    final provider = ProjectProvider(api: api)
      ..status = ProjectTrackerStatus.success
      ..categories = [ProjectCategory(id: 1, name: 'Home')]
      ..projects = [_project(1, 'Kitchen reno'), _project(2, 'House move')];

    await tester.pumpWidget(ChangeNotifierProvider<ProjectProvider>.value(
      value: provider,
      child: MaterialApp(theme: AppTheme.theme, home: const ProjectDetailScreen(projectId: 1)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('House move'));
    await tester.pumpAndSettle();
    expect(find.text('LINKED PROJECTS'), findsOneWidget); // now on House move's screen

    // Meanwhile the link is removed on House move's side.
    api.responses['GET /projects/1/relations'] = {'success': true, 'data': []};
    Navigator.of(tester.element(find.text('LINKED PROJECTS'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('No linked projects.'), findsOneWidget);
  });

  test('a failed remove still reloads, so a stale row disappears', () async {
    final api = _FakeApi()
      ..responses['DELETE /projects/1/relations/1'] = {
        'success': false,
        'status': 404,
        'error': {'status': 404, 'detail': 'No link with id 1 on project 1'},
      };
    final provider = ProjectProvider(api: api)
      ..seedRelationsForTest(1, [ProjectRelation.fromJson(_blockedByJson)]);
    final error = await provider.deleteRelation(1, 1);
    expect(error, 'No link with id 1 on project 1');
    expect(provider.relationsFor(1), isEmpty);
  });
}
