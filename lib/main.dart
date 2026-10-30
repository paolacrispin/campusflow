import 'package:flutter/material.dart';

void main() {
  runApp(const StudentPlannerApp());
}

class StudentPlannerApp extends StatelessWidget {
  const StudentPlannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DABE · Organizador universitario',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF2563EB)),
      home: const StarterHome(),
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Chip(label: Text('ESQUELETO · No es el MVP funcional')),
              const SizedBox(height: 12),
              Text(_labels[selectedIndex], style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 12),
              Text(_messages[selectedIndex]),
              const SizedBox(height: 20),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Estado inicial: UI mínima. Supabase, importador PDF, persistencia y recomendaciones aún no están conectados. Ver README y docs/05_HANDOFF.md.',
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
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: 'Horario'),
        ],
      ),
    );
  }
}
