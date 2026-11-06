// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/supabase_schedule_repository.dart';
import 'upsa_pdf_parser.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late final SupabaseScheduleRepository _repo;
  bool _isLoading = false;
  UpsaScheduleResult? _draftResult;
  List<dynamic> _savedBlocks = [];

  @override
  void initState() {
    super.initState();
    _repo = SupabaseScheduleRepository(Supabase.instance.client);
    _loadCurrentSchedule();
  }

  Future<void> _loadCurrentSchedule() async {
    setState(() => _isLoading = true);
    try {
      final blocks = await _repo.getScheduleBlocks();
      setState(() => _savedBlocks = blocks);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar horario: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _pickAndParsePdf() {
    final uploadInput = html.FileUploadInputElement()..accept = '.pdf';
    uploadInput.click();

    uploadInput.onChange.listen((e) {
      final files = uploadInput.files;
      if (files == null || files.isEmpty) return;

      final reader = html.FileReader();
      reader.readAsArrayBuffer(files[0]);

      reader.onLoadEnd.listen((e) {
        final bytes = Uint8List.fromList(reader.result as List<int>);
        try {
          final parsed = UpsaPdfParser.parsePdfBytes(bytes);
          setState(() {
            _draftResult = parsed;
          });
        } catch (err) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Error al procesar el PDF: $err')),
            );
          }
        }
      });
    });
  }

  Future<void> _confirmSave() async {
    if (_draftResult == null) return;
    setState(() => _isLoading = true);
    try {
      await _repo.saveScheduleResult(_draftResult!);
      setState(() => _draftResult = null);
      await _loadCurrentSchedule();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Horario guardado en Supabase exitosamente')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_draftResult != null) {
      return Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Vista previa del Horario UPSA',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Materias detectadas: ${_draftResult!.subjects.length}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: _draftResult!.subjects.length,
                separatorBuilder: (context, index) => const Divider(),
                itemBuilder: (context, index) {
                  final s = _draftResult!.subjects[index];
                  return ListTile(
                    leading: CircleAvatar(child: Text(s.groupCode)),
                    title: Text('${s.courseCode} · ${s.name}'),
                    subtitle: Text(s.instructor ?? 'Docente no especificado'),
                  );
                },
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _draftResult = null),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _confirmSave,
                    icon: const Icon(Icons.check),
                    label: const Text('Confirmar y Guardar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Mi Horario Universitario',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              FilledButton.tonalIcon(
                onPressed: _pickAndParsePdf,
                icon: const Icon(Icons.upload_file),
                label: const Text('Importar PDF'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _savedBlocks.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 48,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 12),
                        const Text('Aún no has importado tu horario.'),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _pickAndParsePdf,
                          child: const Text('Subir PDF UPSA'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _savedBlocks.length,
                    itemBuilder: (context, index) {
                      final block = _savedBlocks[index] as Map<String, dynamic>;
                      final subject = block['subjects'] as Map<String, dynamic>?;
                      const dayNames = [
                        '',
                        'Lunes',
                        'Martes',
                        'Miércoles',
                        'Jueves',
                        'Viernes',
                        'Sábado',
                      ];
                      final weekday = block['weekday'] as int? ?? 1;
                      final startMin = block['start_minute'] as int? ?? 0;
                      final endMin = block['end_minute'] as int? ?? 0;
                      final startTime =
                          '${(startMin ~/ 60).toString().padLeft(2, '0')}:${(startMin % 60).toString().padLeft(2, '0')}';
                      final endTime =
                          '${(endMin ~/ 60).toString().padLeft(2, '0')}:${(endMin % 60).toString().padLeft(2, '0')}';

                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        child: ListTile(
                          leading: Chip(label: Text(dayNames[weekday])),
                          title: Text(subject?['name'] ?? 'Materia'),
                          subtitle: Text(
                            'Aula: ${block['room']} | $startTime - $endTime',
                          ),
                          trailing: Text(
                            '${subject?['course_code']} ${subject?['group_code']}',
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}