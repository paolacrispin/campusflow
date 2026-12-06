import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/design_system/campus_tokens.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:flutter/material.dart';

import 'support/full_demo_fixture.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final query = Uri.base.queryParameters;
  final fixture = await FullDemoFixture.create(fault: query['fallo']);
  runApp(
    CampusFlowFullDemo(
      fixture: fixture,
      expandText: query['texto'] == '200',
    ),
  );
}

class CampusFlowFullDemo extends StatelessWidget {
  const CampusFlowFullDemo({
    super.key,
    required this.fixture,
    this.expandText = false,
  });

  final FullDemoFixture fixture;
  final bool expandText;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: expandText
          ? media.copyWith(textScaler: const TextScaler.linear(2))
          : media,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: CampusColors.green,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: CampusSpace.md,
                    vertical: CampusSpace.xxs,
                  ),
                  child: Text(
                    'Demo · Datos en memoria',
                    style: CampusTheme.light.textTheme.labelLarge!
                        .copyWith(color: CampusColors.surface),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              Expanded(
                child: StreamBuilder<AuthUser?>(
                  stream: fixture.auth.userChanges,
                  initialData: fixture.auth.currentUser,
                  builder: (context, _) {
                    final id = fixture.auth.currentUser?.id;
                    final account = id == null ? null : fixture.account(id);
                    return StudentPlannerApp(
                      repository: fixture.auth,
                      clock: () => fixture.first.agenda.now,
                      taskRepositoryFactory: (id) => fixture.account(id).tasks,
                      subjectRepositoryFactory: (id, _) =>
                          fixture.account(id).agenda.subjects,
                      studyPreferencesRepositoryFactory: (id) =>
                          fixture.account(id).agenda.preferences,
                      agendaSources: account?.agenda.sources(),
                      recommendationServiceFactory: (id, _, __) =>
                          fixture.account(id).dashboard,
                      recommendationDecisionRepositoryFactory: (id) =>
                          fixture.account(id).interactions,
                      recommendationFeedbackRepositoryFactory: (id) =>
                          fixture.account(id).interactions,
                      studySessionRepositoryFactory: (id) =>
                          fixture.account(id).sessions,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
