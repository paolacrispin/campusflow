import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/supabase_auth_repository.dart';
import 'data/supabase_task_repository.dart';
import 'data/supabase_subject_repository.dart';
import 'data/supabase_manual_class_repository.dart';
import 'data/supabase_personal_block_repository.dart';
import 'data/supabase_schedule_repository.dart';
import 'data/supabase_study_preferences_repository.dart';
import 'app_shell.dart';
import 'features/agenda/weekly_agenda_screen.dart';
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
    runApp(
      StudentPlannerApp(
        repository: SupabaseAuthRepository(client),
        taskRepositoryFactory: (_) => SupabaseTaskRepository(client),
        subjectRepositoryFactory: (_, __) => SupabaseSubjectRepository(client),
        studyPreferencesRepositoryFactory: (_) =>
            SupabaseStudyPreferencesRepository(client),
        scheduleBuilder: (_) => ScheduleScreen(
          manualClassRepository: SupabaseManualClassRepository(client),
          personalBlockRepository: SupabasePersonalBlockRepository(client),
          subjectRepository: SupabaseSubjectRepository(client),
        ),
        agendaBuilder: (_) =>
            WeeklyAgendaScreen(repository: SupabaseScheduleRepository(client)),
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
