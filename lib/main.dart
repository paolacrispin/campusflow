import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'data/supabase_auth_repository.dart';
import 'app_shell.dart';
import 'features/schedule/schedule_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const url = 'https://vwtomopwiwgfbpoufhtg.supabase.co';
  const key = 'sb_publishable_MgrX8nrbXiNYelp1GLZQ4Q_PpHCIkNn';

  try {
    await Supabase.initialize(
      url: url,
      publishableKey: key,
    );
    runApp(
      StudentPlannerApp(
        repository: SupabaseAuthRepository(Supabase.instance.client),
        scheduleBuilder: (_) => const ScheduleScreen(),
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
