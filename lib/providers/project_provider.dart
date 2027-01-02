import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/project.dart';
import '../models/project_relation.dart';
import '../models/task.dart';
import '../services/api_service.dart';

enum ProjectTrackerStatus { idle, loading, success, error }

/// Owns the Project Tracker's projects + categories list, and caches each
/// open project's tasks by project id so navigating back to Tracker Home
/// and back into a project doesn't force a re-fetch.
class ProjectProvider extends ChangeNotifier {
  ProjectProvider({ApiService? api}) : _api = api ?? ApiService();

  final ApiService _api;

  ProjectTrackerStatus status = ProjectTrackerStatus.idle;
  String? errorMessage;
  List<Project> projects = [];
  List<ProjectCategory> categories = [];

  final Map<int, List<Task>> _tasksByProject = {};
  final Map<int, bool> _tasksLoading = {};

  final Map<int, List<ProjectRelation>> _relationsByProject = {};

  List<Task> tasksFor(int projectId) => _tasksByProject[projectId] ?? [];
  List<ProjectRelation> relationsFor(int projectId) => _relationsByProject[projectId] ?? [];
  bool tasksLoading(int projectId) => _tasksLoading[projectId] ?? false;

  /// Seeds the task cache directly, bypassing the network call — for widget
  /// tests that need a project's tasks without a live API.
  @visibleForTesting
  void seedTasksForTest(int projectId, List<Task> tasks) {
    _tasksByProject[projectId] = tasks;
    notifyListeners();
  }

  /// Seeds a project's linked projects directly — for widget tests.
  @visibleForTesting
  void seedRelationsForTest(int projectId, List<ProjectRelation> relations) {
    _relationsByProject[projectId] = relations;
    notifyListeners();
  }

  /// Seeds projects + categories directly as a successful load, bypassing
  /// the network call — for widget tests. Safe to call after the screen's
  /// own (network-less, failing) `load()` has already run once.
  @visibleForTesting
  void seedProjectsForTest({required List<ProjectCategory> categories, required List<Project> projects}) {
    status = ProjectTrackerStatus.success;
    errorMessage = null;
    this.categories = categories;
    this.projects = projects;
    notifyListeners();
  }

  Future<void> load() async {
    status = ProjectTrackerStatus.loading;
    errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait([_api.get('/projects'), _api.get('/categories')]);
      final projectsResponse = results[0];
      final categoriesResponse = results[1];

      if (projectsResponse['success'] == true && categoriesResponse['success'] == true) {
        projects = (projectsResponse['data'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(Project.fromJson)
            .toList();
        categories = (categoriesResponse['data'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(ProjectCategory.fromJson)
            .toList();
        status = ProjectTrackerStatus.success;
      } else {
        status = ProjectTrackerStatus.error;
        errorMessage =
            (projectsResponse['error'] ?? categoriesResponse['error'] ?? 'Unknown error').toString();
      }
    } catch (e) {
      status = ProjectTrackerStatus.error;
      errorMessage = e.toString();
    }

    notifyListeners();
  }

  // ── Categories ──────────────────────────────────────────────────────

  /// Returns the new category on success, or an error message on failure.
  Future<Object> createCategory(String name) async {
    final response = await _post('/categories', {'name': name});
    if (response['success'] == true) {
      final category = ProjectCategory.fromJson(response['data'] as Map<String, dynamic>);
      categories = [...categories, category]..sort((a, b) => a.name.compareTo(b.name));
      notifyListeners();
      return category;
    }
    return response['error'].toString();
  }

  // ── Projects ────────────────────────────────────────────────────────

  Future<String?> createProject({
    required String name,
    String? description,
    required ProjectStatus status,
    required int categoryId,
  }) async {
    final response = await _post('/projects', {
      'name': name,
      'description': description,
      'status': status.toJson,
      'categoryId': categoryId,
    });
    if (response['success'] == true) {
      projects = [Project.fromJson(response['data'] as Map<String, dynamic>), ...projects];
      notifyListeners();
      return null;
    }
    return response['error'].toString();
  }

  Future<String?> updateProject(
    int id, {
    required String name,
    String? description,
    required ProjectStatus status,
    required int categoryId,
  }) async {
    final response = await _put('/projects/$id', {
      'name': name,
      'description': description,
      'status': status.toJson,
      'categoryId': categoryId,
    });
    if (response['success'] == true) {
      final updated = Project.fromJson(response['data'] as Map<String, dynamic>);
      projects = [for (final p in projects) if (p.id == id) updated else p];
      notifyListeners();
      return null;
    }
    return response['error'].toString();
  }

  /// [confirm] must be true when the project has tasks — the UI shows a
  /// confirmation dialog first in that case (driven off [Project.taskCount],
  /// no separate probe needed).
  Future<String?> deleteProject(int id, {bool confirm = false}) async {
    final response = await _delete('/projects/$id${confirm ? '?confirm=true' : ''}');
    if (response['success'] == true) {
      projects = projects.where((p) => p.id != id).toList();
      _tasksByProject.remove(id);
      _relationsByProject.remove(id);
      notifyListeners();
      return null;
    }
    return response['error'].toString();
  }

  // ── Tasks ───────────────────────────────────────────────────────────

  Future<void> loadTasks(int projectId) async {
    _tasksLoading[projectId] = true;
    notifyListeners();

    try {
      final response = await _api.get('/projects/$projectId/tasks');
      if (response['success'] == true) {
        _tasksByProject[projectId] = (response['data'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(Task.fromJson)
            .toList();
      }
    } catch (_) {
      // Offline or unreachable: keep whatever is cached. Leaving the flag set
      // would spin the project screen's loader forever.
    } finally {
      _tasksLoading[projectId] = false;
      notifyListeners();
    }
  }

  Future<String?> createTask(
    int projectId, {
    required String title,
    String? description,
    required TaskStatus status,
    TaskPriority? priority,
    required List<Subtask> subtasks,
  }) async {
    final response = await _post('/projects/$projectId/tasks', {
      'title': title,
      'description': description,
      'status': status.toJson,
      'priority': priority?.toJson,
      'subtasks': subtasks.map((s) => s.toJson()).toList(),
    });
    if (response['success'] == true) {
      final task = Task.fromJson(response['data'] as Map<String, dynamic>);
      _tasksByProject[projectId] = [...tasksFor(projectId), task];
      if (_isActiveStatus(task.status)) _bumpTaskCount(projectId, 1);
      notifyListeners();
      return null;
    }
    return response['error'].toString();
  }

  Future<String?> updateTask(
    Task task, {
    required String title,
    String? description,
    required TaskStatus status,
    TaskPriority? priority,
    required List<Subtask> subtasks,
  }) async {
    final response = await _put('/tasks/${task.id}', {
      'title': title,
      'description': description,
      'status': status.toJson,
      'priority': priority?.toJson,
      'subtasks': subtasks.map((s) => s.toJson()).toList(),
    });
    if (response['success'] == true) {
      final updated = Task.fromJson(response['data'] as Map<String, dynamic>);
      _tasksByProject[task.projectId] = [
        for (final t in tasksFor(task.projectId)) if (t.id == task.id) updated else t
      ];
      final delta = (_isActiveStatus(updated.status) ? 1 : 0) - (_isActiveStatus(task.status) ? 1 : 0);
      _bumpTaskCount(task.projectId, delta);
      notifyListeners();
      return null;
    }
    return response['error'].toString();
  }

  Future<String?> deleteTask(Task task) async {
    final response = await _delete('/tasks/${task.id}');
    if (response['success'] == true) {
      _tasksByProject[task.projectId] =
          tasksFor(task.projectId).where((t) => t.id != task.id).toList();
      if (_isActiveStatus(task.status)) _bumpTaskCount(task.projectId, -1);
      notifyListeners();
      return null;
    }
    return response['error'].toString();
  }

  // ── Linked projects ─────────────────────────────────────────────────

  Future<void> loadRelations(int projectId) async {
    try {
      final response = await _api.get('/projects/$projectId/relations');
      if (response['success'] == true) {
        _relationsByProject[projectId] = (response['data'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(ProjectRelation.fromJson)
            .toList();
        notifyListeners();
      }
    } catch (_) {
      // Offline or unreachable: keep whatever is cached.
    }
  }

  /// [direction] is from [projectId]'s side. Returns null on success, or the
  /// server's reason (e.g. a duplicate link) on failure.
  Future<String?> createRelation(
    int projectId, {
    required RelationType type,
    required RelationDirection direction,
    required int otherProjectId,
  }) async {
    final response = await _post('/projects/$projectId/relations', {
      'type': type.wireName,
      'direction': direction.wireName,
      'otherProjectId': otherProjectId,
    });
    if (response['success'] != true) return _errorText(response);
    await loadRelations(projectId);
    return null;
  }

  Future<String?> deleteRelation(int projectId, int relationId) async {
    final response = await _delete('/projects/$projectId/relations/$relationId');
    if (response['success'] != true) {
      // Most likely the link was already removed from the other end: refetch
      // so a stale row doesn't linger.
      await loadRelations(projectId);
      return _errorText(response);
    }
    _relationsByProject[projectId] = relationsFor(projectId).where((r) => r.id != relationId).toList();
    notifyListeners();
    await loadRelations(projectId);
    return null;
  }

  /// Project tracker errors are problem+json; the reason is in `detail`.
  static String _errorText(Map<String, dynamic> response) {
    final error = response['error'];
    if (error is Map) return (error['detail'] ?? error['message'] ?? error['error'] ?? error).toString();
    return (error ?? 'Unknown error (${response['status']})').toString();
  }

  // Writes go through these, so a thrown network error (no connection, DNS,
  // TLS) comes back as a failed response like any HTTP error. Callers then
  // return an error message instead of throwing, which left the form sheets
  // stuck in their saving state.
  Future<Map<String, dynamic>> _post(String endpoint, Map<String, dynamic> body) =>
      _safely(() => _api.post(endpoint, body));
  Future<Map<String, dynamic>> _put(String endpoint, Map<String, dynamic> body) =>
      _safely(() => _api.put(endpoint, body));
  Future<Map<String, dynamic>> _delete(String endpoint) => _safely(() => _api.delete(endpoint));

  Future<Map<String, dynamic>> _safely(Future<Map<String, dynamic>> Function() call) async {
    try {
      return await call();
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  bool _isActiveStatus(TaskStatus status) => status != TaskStatus.done;

  void _bumpTaskCount(int projectId, int delta) {
    final index = projects.indexWhere((p) => p.id == projectId);
    if (index == -1) return;
    final p = projects[index];
    final updated = Project(
      id: p.id,
      name: p.name,
      description: p.description,
      status: p.status,
      categoryId: p.categoryId,
      categoryName: p.categoryName,
      taskCount: p.taskCount + delta,
      createdAt: p.createdAt,
      updatedAt: p.updatedAt,
    );
    projects = [for (final proj in projects) if (proj.id == projectId) updated else proj];
  }
}
