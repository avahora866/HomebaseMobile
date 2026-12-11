import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:homebase_mobile/models/project.dart';
import 'package:homebase_mobile/models/task.dart';
import 'package:homebase_mobile/providers/budget_provider.dart';
import 'package:homebase_mobile/providers/project_provider.dart';
import 'package:homebase_mobile/services/api_service.dart';

/// Every call fails the way `http` does with no connection: by throwing.
class _OfflineApi implements ApiService {
  Never _fail() => throw Exception('Connection refused');
  @override
  Future<Map<String, dynamic>> get(String endpoint) async => _fail();
  @override
  Future<Map<String, dynamic>> getAbsolute(String url) async => _fail();
  @override
  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) async => _fail();
  @override
  Future<Map<String, dynamic>> put(String endpoint, Map<String, dynamic> body) async => _fail();
  @override
  Future<Map<String, dynamic>> patch(String endpoint, Map<String, dynamic> body) async => _fail();
  @override
  Future<Map<String, dynamic>> delete(String endpoint) async => _fail();
}

/// Answers GETs only when the test completes them, so responses can be made
/// to arrive in a different order from the requests.
class _ManualApi implements ApiService {
  final pending = <String, Completer<Map<String, dynamic>>>{};
  @override
  Future<Map<String, dynamic>> get(String endpoint) => (pending[endpoint] = Completer()).future;
  void answer(String endpointPrefix, Object? data) {
    pending.entries
        .where((e) => e.key.startsWith(endpointPrefix))
        .forEach((e) => e.value.complete({'success': true, 'data': data}));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Task _task() => Task(
      id: 7,
      projectId: 1,
      title: 'Draft',
      status: TaskStatus.todo,
      subtasks: const [],
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Map<String, dynamic> _summary(String month, double income) =>
    {'month': month, 'totalIncome': income, 'totalSpending': 0.0, 'netFlow': income};

Map<String, dynamic> _tx(int id, String date) => {
      'id': id,
      'date': date,
      'amount': -1.0,
      'description': 'tx $id',
      'source': 'test',
      'subscription': false,
    };

void main() {
  group('ProjectProvider with no connection', () {
    late ProjectProvider projects;
    setUp(() => projects = ProjectProvider(api: _OfflineApi()));

    test('loading tasks stops loading instead of spinning forever', () async {
      await projects.loadTasks(1).catchError((_) {});
      expect(projects.tasksLoading(1), isFalse);
    });

    test('writes report the failure instead of throwing, so forms can leave their saving state', () async {
      expect(await projects.createCategory('Home'), contains('Connection refused'));
      expect(
          await projects.createProject(name: 'p', status: ProjectStatus.idea, categoryId: 1),
          contains('Connection refused'));
      expect(
          await projects.updateProject(1, name: 'p', status: ProjectStatus.idea, categoryId: 1),
          contains('Connection refused'));
      expect(await projects.deleteProject(1), contains('Connection refused'));
      expect(
          await projects.createTask(1, title: 't', status: TaskStatus.todo, subtasks: const []),
          contains('Connection refused'));
      expect(
          await projects.updateTask(_task(), title: 't', status: TaskStatus.todo, subtasks: const []),
          contains('Connection refused'));
      expect(await projects.deleteTask(_task()), contains('Connection refused'));
    });
  });

  test('BudgetProvider keeps the month on screen when an older month answers last', () async {
    final api = _ManualApi();
    final budget = BudgetProvider(api: api)..selectedMonth = DateTime(2026, 3);

    final march = budget.load();
    budget.goToPreviousMonth(); // February, requested second
    api.answer('/finance/budget/summary?month=2026-02', _summary('2026-02', 2));
    api.answer('/finance/budget/transactions?from=2026-02', [_tx(2, '2026-02-10')]);
    await Future<void>.delayed(Duration.zero);
    // March's answers arrive after February's.
    api.answer('/finance/budget/summary?month=2026-03', _summary('2026-03', 3));
    api.answer('/finance/budget/transactions?from=2026-03', [_tx(3, '2026-03-10')]);
    await march;

    expect(budget.selectedMonth, DateTime(2026, 2));
    expect(budget.summary!.month, '2026-02');
    expect(budget.transactions.map((t) => t.id), [2]);
    expect(budget.status, BudgetStatus.success);
  });
}
