import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/supabase_auth_repository.dart';
import 'data/supabase_task_repository.dart';
import 'data/supabase_subject_repository.dart';
import 'data/supabase_manual_class_repository.dart';
import 'data/supabase_personal_block_repository.dart';
import 'data/supabase_recommendation_decision_repository.dart';
import 'data/supabase_recommendation_feedback_repository.dart';
import 'data/supabase_schedule_repository.dart';
import 'data/supabase_study_session_repository.dart';
import 'data/supabase_study_preferences_repository.dart';
import 'app_shell.dart';
import 'design_system/campus_theme.dart';
import 'domain/availability_service.dart';
import 'features/recommendations/today_dashboard_service.dart';
import 'features/agenda/unified_agenda_screen.dart';
import 'features/schedule/schedule_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  if (url.isEmpty || key.isEmpty) {
    runApp(const _StartupMessage('Falta la configuración de CampusFlow.'));
    return;
  }

  try {
    await Supabase.initialize(url: url, publishableKey: key);
    final client = Supabase.instance.client;
    final auth = SupabaseAuthRepository(client);
    final preferences = SupabaseStudyPreferencesRepository(client);
    final subjects = SupabaseSubjectRepository(client);
    final classes = SupabaseScheduleRepository(client);
    final personalBlocks = SupabasePersonalBlockRepository(client);
    final availability = AvailabilityService(
      preferences: preferences,
      classes: classes,
      personalBlocks: personalBlocks,
    );
    runApp(
      StudentPlannerApp(
        repository: auth,
        taskRepositoryFactory: (_) => SupabaseTaskRepository(client),
        recommendationServiceFactory: (_, tasks, __) => TodayDashboardService(
          tasks: tasks,
          availability: availability,
          subjects: subjects,
        ),
        recommendationDecisionRepositoryFactory: (_) =>
            SupabaseRecommendationDecisionRepository(client),
        studySessionRepositoryFactory: (_) =>
            SupabaseStudySessionRepository(client),
        recommendationFeedbackRepositoryFactory: (_) =>
            SupabaseRecommendationFeedbackRepository(client),
        subjectRepositoryFactory: (_, __) => subjects,
        studyPreferencesRepositoryFactory: (_) => preferences,
        agendaSources: AgendaSources(
          availability: availability,
          manualClasses: SupabaseManualClassRepository(client),
          buildImport: (_, onConfirmed, isSessionCurrent) => ScheduleScreen(
            repository: classes,
            importOnly: true,
            onScheduleChanged: onConfirmed,
            isSessionCurrent: isSessionCurrent,
          ),
        ),
      ),
    );
  } catch (e) {
    runApp(
      const _StartupMessage(
        'No se pudo iniciar CampusFlow. Recarga la página para reintentar.',
      ),
    );
  }
}

class _StartupMessage extends StatelessWidget {
  final String message;
  const _StartupMessage(this.message);

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'CampusFlow',
        theme: CampusTheme.light,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(message),
            ),
          ),
        ),
      );
}
