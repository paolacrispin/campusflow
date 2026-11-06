import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'data/supabase_auth_repository.dart';
import 'domain/auth_repository.dart';
import 'features/auth/auth_gate.dart';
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

class StudentPlannerApp extends StatelessWidget {
  final AuthRepository repository;
  const StudentPlannerApp({super.key, required this.repository});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DABE · Organizador universitario',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2563EB),
      ),
      home: AuthGate(
        repository: repository,
        signedInBuilder: (_) => const StarterHome(),
      ),
    );
  }
}

class StarterHome extends StatefulWidget {
  const StarterHome({super.key});

  @override
  State<StarterHome> createState() => _StarterHomeState();
}

class _StarterHomeState extends State<StarterHome> {
  int selectedIndex = 0;

  static const _labels = ['Hoy', 'Tareas', 'Horario'];
  static const _messages = [
    'Aquí se conectará la agenda, los espacios libres y la recomendación contextual.',
    'Aquí se implementará el CRUD de tareas con duración y fecha límite.',
    'Aquí se implementará la importación PDF UPSA y la vista previa editable.',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('DABE · Student Planner')),
      body: selectedIndex == 2
          ? const ScheduleScreen()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Chip(label: Text('ESQUELETO · No es el MVP funcional')),
                    const SizedBox(height: 12),
                    Text(
                      _labels[selectedIndex],
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(_messages[selectedIndex]),
                    const SizedBox(height: 20),
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Tu sesión está activa. Puedes gestionar tus asignaturas e importar tu horario en la pestaña Horario.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => setState(() => selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), label: 'Hoy'),
          NavigationDestination(icon: Icon(Icons.checklist), label: 'Tareas'),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: 'Horario',
          ),
        ],
      ),
    );
  }
}