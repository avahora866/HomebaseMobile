import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:homebase_mobile/main.dart';
import 'package:homebase_mobile/models/learning.dart';
import 'package:homebase_mobile/models/project.dart' as pm;
import 'package:homebase_mobile/providers/learning_provider.dart';
import 'package:homebase_mobile/providers/project_provider.dart';
import 'package:homebase_mobile/screens/learning_path_screen.dart';
import 'package:homebase_mobile/screens/specialisation_screen.dart';
import 'package:homebase_mobile/screens/topic_detail_screen.dart';
import 'package:homebase_mobile/theme/app_theme.dart';

import 'learning_fixtures.dart';

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: 'X_INTERNAL_HEADER=test\nGAS_SECRET=test');
  });

  /// A phone-sized viewport, so any layout overflow fails the test.
  void usePhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpScreen(WidgetTester tester, LearningProvider provider, Widget screen) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<LearningProvider>.value(
        value: provider,
        child: MaterialApp(theme: AppTheme.theme, home: screen),
      ),
    );
    // Let the screen's own (network-less, failing) load settle before seeding.
    await tester.pumpAndSettle();
  }

  testWidgets('Drawer opens the Learning Path screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learning Path'));
    await tester.pumpAndSettle();

    // No network here, so the screen settles into its error state.
    expect(find.text('Learning Path'), findsOneWidget);
  });

  testWidgets('Fields overview shows capabilities and each rollup with coverage', (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider();
    await pumpScreen(tester, provider, const LearningPathScreen());
    provider.seedFieldsForTest([cooking, robotics]);
    await tester.pumpAndSettle();

    expect(find.text('Cooking'), findsOneWidget);
    expect(find.text('2 specialisations'), findsNWidgets(2));
    expect(find.text('suggested order'), findsOneWidget);
    expect(find.text('nesting: flat'), findsOneWidget);
    expect(find.text('3.3 avg · 3 of 3 rated'), findsOneWidget);
    expect(find.text('no topics yet'), findsOneWidget);
    expect(find.text('BASIC'), findsNWidgets(2));

    await tester.tap(find.text('+ Specialisation').first);
    await tester.pumpAndSettle();
    expect(find.text('New Specialisation'), findsOneWidget);
  });

  testWidgets('Field cards show what is active, and tapping an item opens its specialisation',
      (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider();
    await pumpScreen(tester, provider, const LearningPathScreen());
    provider.seedFieldsForTest([cooking, robotics]);
    await tester.pumpAndSettle();

    expect(find.text('ACTIVE'), findsNWidgets(2));
    expect(find.text('Salt Fat Acid Heat'), findsOneWidget);
    expect(find.text('Book'), findsOneWidget);
    expect(find.text('Seasoning · Basic'), findsOneWidget);
    expect(find.text('4 of 12'), findsOneWidget);
    expect(find.text('Dinner party'), findsOneWidget);
    expect(find.text('Project'), findsOneWidget);
    expect(find.text('Nothing active'), findsOneWidget);

    await tester.tap(find.text('Dinner party'));
    await tester.pumpAndSettle();
    expect(find.byType(SpecialisationScreen), findsOneWidget);
  });

  testWidgets('Specialisation tree starts collapsed and expands level by level', (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider();
    await pumpScreen(tester, provider, const SpecialisationScreen(specialisationId: 3));
    provider.seedDetailForTest(SpecialisationDetail.fromJson(frenchJson()));
    await tester.pumpAndSettle();

    expect(find.text('LEARNING PATH — COOKING'), findsOneWidget);
    expect(find.text('2.5 avg · 2 of 2 rated'), findsOneWidget);
    expect(find.text('Mother Sauces'), findsOneWidget);
    expect(find.text('DERIVED'), findsOneWidget);
    expect(find.text('Béchamel'), findsNothing);

    await tester.tap(find.byKey(const Key('topic-caret-1')));
    await tester.pumpAndSettle();
    expect(find.text('Béchamel'), findsOneWidget);
    expect(find.text('Velouté'), findsOneWidget);
    expect(find.text('Mornay'), findsNothing);

    await tester.tap(find.byKey(const Key('topic-caret-2')));
    await tester.pumpAndSettle();
    expect(find.text('Mornay'), findsOneWidget);
    expect(find.text('1 prereq · 1 log · 1 resource'), findsOneWidget);
    expect(find.text('Dinner party'), findsOneWidget);
    // Specialisation-level resource.
    expect(find.text('Larousse Gastronomique'), findsOneWidget);
    expect(find.text('Planned'), findsOneWidget);
  });

  testWidgets('Topic resources show status, type and progress, and open the add/edit sheets',
      (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(frenchJson()));
    await pumpScreen(tester, provider, const TopicDetailScreen(specialisationId: 3, topicId: 3));

    await tester.scrollUntilVisible(find.text('Sauce masterclass'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Sauce masterclass'));
    await tester.pumpAndSettle();
    expect(find.text('RESOURCES'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('COURSE'), findsOneWidget);
    expect(find.text('4 of 12'), findsOneWidget);
    expect(find.text('One module a week'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);

    await tester.tap(find.text('Sauce masterclass'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Resource'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Sauce masterclass'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);

    // Client-side checks fail before any request is made.
    await tester.enterText(find.widgetWithText(TextField, '12'), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Progress needs both numbers, or neither'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ Add').last);
    await tester.pumpAndSettle();
    expect(find.text('New Resource'), findsOneWidget);
    expect(find.text('Adds to Mornay. Resources never change a topic\'s rating.'), findsOneWidget);
  });

  testWidgets('Topic detail: leaf is rateable, ancestors and subtopics navigate in place',
      (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(frenchJson()));
    await pumpScreen(tester, provider, const TopicDetailScreen(specialisationId: 3, topicId: 3));

    // Mornay: a rated leaf in a field with logs and suggested order.
    expect(find.text('Mornay'), findsOneWidget);
    expect(find.text('Béchamel finished with cheese.'), findsOneWidget);
    expect(find.text('Set by hand — this is a leaf topic. Tap the same dot again to clear it.'), findsOneWidget);
    expect(find.byKey(const Key('confidence-dot-1')), findsOneWidget);
    expect(find.text('Suggested order 10'), findsOneWidget);
    expect(find.text('Gruyère melts smoother than cheddar here.'), findsOneWidget);
    expect(find.text('23 Sep 2026'), findsOneWidget);
    // The list builds lazily — scroll down to the bottom button, then back up to the breadcrumb.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('+ Add Subtopic'), 200, scrollable: list);
    expect(find.text('+ Add Subtopic'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('MOTHER SAUCES'), -200, scrollable: list);
    await tester.pumpAndSettle();

    // Jump two levels up via the breadcrumb.
    await tester.tap(find.text('MOTHER SAUCES'));
    await tester.pumpAndSettle();
    expect(find.text('Add a description'), findsOneWidget);
    expect(find.text('DERIVED · READ-ONLY'), findsOneWidget);
    expect(find.text('Averaged from 2 subtopics. Unrated subtopics are excluded.'), findsOneWidget);
    expect(find.byKey(const Key('confidence-dot-1')), findsNothing);

    // And back down through the subtopic list.
    await tester.tap(find.text('Béchamel'));
    await tester.pumpAndSettle();
    expect(find.text('MOTHER SAUCES'), findsOneWidget);
    expect(find.text('Averaged from 1 subtopic. Unrated subtopics are excluded.'), findsOneWidget);
  });

  testWidgets('Tapping the description opens the edit sheet with it filled in', (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(frenchJson()));
    await pumpScreen(tester, provider, const TopicDetailScreen(specialisationId: 3, topicId: 3));

    await tester.tap(find.text('Béchamel finished with cheese.'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Topic'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Béchamel finished with cheese.'), findsOneWidget);
    expect(find.text('Suggested order'), findsOneWidget);
  });

  testWidgets('Adding a subtopic to a hand-rated leaf warns the rating will be discarded',
      (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(frenchJson()));
    await pumpScreen(tester, provider, const TopicDetailScreen(specialisationId: 3, topicId: 3));

    await tester.scrollUntilVisible(find.text('+ Add Subtopic'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('+ Add Subtopic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add Subtopic'));
    await tester.pumpAndSettle();

    expect(find.text('New Subtopic'), findsOneWidget);
    expect(find.text('Under Mother Sauces › Béchamel › Mornay.'), findsOneWidget);
    expect(find.textContaining('Adding a subtopic discards that rating'), findsOneWidget);
  });

  testWidgets('Tapping a linked project opens its project page, and Back returns to the topic',
      (WidgetTester tester) async {
    // Wider than a phone: the project page's status tabs overflow 390px in the test font (much
    // wider than Archivo), which is why the existing project-page tests use a wide view too.
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 1, 1);
    final learning = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(dronesJson()));
    final projects = ProjectProvider()
      ..seedProjectsForTest(categories: [pm.ProjectCategory(id: 1, name: 'Hobbies')], projects: [
        pm.Project(
          id: 8,
          name: 'FPV quad build',
          description: 'Five-inch freestyle quad.',
          status: pm.ProjectStatus.inProgress,
          categoryId: 1,
          categoryName: 'Hobbies',
          taskCount: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ]);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<LearningProvider>.value(value: learning),
        ChangeNotifierProvider<ProjectProvider>.value(value: projects),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: const TopicDetailScreen(specialisationId: 6, topicId: 11)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('FPV quad build'));
    await tester.pumpAndSettle();
    expect(find.text('Five-inch freestyle quad.'), findsOneWidget); // the project page
    expect(find.text('+ Add Task'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(find.text('ESC & Motor Tuning'), findsOneWidget);
  });

  testWidgets("A linked project that can't be loaded shows a message instead of a blank page",
      (WidgetTester tester) async {
    usePhone(tester);
    final learning = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(dronesJson()));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<LearningProvider>.value(value: learning),
        ChangeNotifierProvider<ProjectProvider>(create: (_) => ProjectProvider()),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: const TopicDetailScreen(specialisationId: 6, topicId: 11)),
    ));
    await tester.pumpAndSettle();

    // No network in tests, so loading the project list fails.
    await tester.tap(find.text('FPV quad build'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('ESC & Motor Tuning'), findsOneWidget);
  });

  testWidgets('A flat field hides logs and blocks subtopics', (WidgetTester tester) async {
    usePhone(tester);
    final provider = LearningProvider()..seedDetailForTest(SpecialisationDetail.fromJson(dronesJson()));
    await pumpScreen(tester, provider, const TopicDetailScreen(specialisationId: 6, topicId: 11));

    expect(find.text('ESC & Motor Tuning'), findsOneWidget);
    expect(find.text('Flight Dynamics'), findsOneWidget); // prerequisite chip
    expect(find.text('FPV quad build'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('LOGS'), findsNothing);
    expect(find.textContaining('Suggested order'), findsNothing);
    expect(find.text('Subtopics not allowed (flat field)'), findsOneWidget);
  });
}
