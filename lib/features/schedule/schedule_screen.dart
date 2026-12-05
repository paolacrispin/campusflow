import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/supabase_schedule_repository.dart';
import '../../domain/schedule_import.dart';
import '../../domain/repositories/manual_class_repository.dart';
import '../../domain/repositories/personal_block_repository.dart';
import '../../domain/repositories/subject_repository.dart';
import '../personal_blocks/personal_blocks_section.dart';
import 'confirm_import_use_case.dart';
import 'import_review_controller.dart';
import 'import_review_models.dart';
import 'import_review_page.dart';
import 'pdf_selection.dart';
import 'schedule_visibility.dart';
import 'upsa_pdf_parser.dart';
import 'manual_classes_section.dart';

typedef ParsePdf = Future<UpsaScheduleResult> Function(Uint8List bytes);
Future<UpsaScheduleResult> _parsePdf(Uint8List bytes) async =>
    UpsaPdfParser.parsePdfBytes(bytes);

enum ImportStatus {
  empty,
  selected,
  reading,
  success,
  incompatible,
  formatError,
  unexpectedError,
}

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
    super.key,
    this.pickPdf = pickUpsaPdf,
    this.parsePdf = _parsePdf,
    this.repository,
    this.loadSavedBlocks,
    this.manualClassRepository,
    this.personalBlockRepository,
    this.subjectRepository,
  });

  final PickPdf pickPdf;
  final ParsePdf parsePdf;
  final ScheduleRepository? repository;
  final Future<List<dynamic>> Function()? loadSavedBlocks;
  final ManualClassRepository? manualClassRepository;
  final PersonalBlockRepository? personalBlockRepository;
  final SubjectRepository? subjectRepository;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  static const maxPdfBytes =
      5 * 1024 * 1024; // TODO(#29): medir límite en móvil.
  late final ScheduleRepository repository;
  ImportStatus status = ImportStatus.empty;
  bool busy = false;
  bool saving = false;
  String? message;
  UpsaScheduleResult? draft;
  List<dynamic> savedBlocks = [];
  bool _visible = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    repository = widget.repository ??
        SupabaseScheduleRepository(Supabase.instance.client);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasVisible = _visible;
    _visible = ScheduleVisibility.isVisibleOf(context);
    if (_visible && !wasVisible) loadSchedule();
  }

  Future<void> loadSchedule() async {
    final generation = ++_loadGeneration;
    try {
      final loader = widget.loadSavedBlocks;
      final blocks = loader != null
          ? await loader()
          : repository is SupabaseScheduleRepository
              ? await (repository as SupabaseScheduleRepository)
                  .getScheduleBlocks()
              : <dynamic>[];
      if (mounted && generation == _loadGeneration) {
        setState(() => savedBlocks = blocks);
      }
    } catch (_) {
      if (mounted && _visible && generation == _loadGeneration) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo cargar el horario. Intenta de nuevo.'),
          ),
        );
      }
    }
  }

  Future<void> selectPdf() async {
    if (busy || saving) return;
    setState(() => busy = true);
    try {
      final selection = await widget.pickPdf();
      if (!mounted || selection == null)
        return; // Conserva el borrador al cancelar.
      setState(() {
        draft = null;
        message = null;
        status = ImportStatus.selected;
      });
      if (!selection.name.toLowerCase().endsWith('.pdf') ||
          (selection.size != null && selection.size! > maxPdfBytes)) {
        setState(() {
          status = ImportStatus.incompatible;
          message = (selection.size != null && selection.size! > maxPdfBytes)
              ? 'El PDF supera 5 MB. Elige un archivo más pequeño.'
              : 'Selecciona un archivo PDF UPSA.';
        });
        return;
      }
      if (selection.size == 0) {
        setState(() {
          status = ImportStatus.formatError;
          message = 'El archivo está vacío.';
        });
        return;
      }
      setState(() => status = ImportStatus.reading);
      late Uint8List bytes;
      try {
        bytes = await selection.readBytes();
      } catch (_) {
        if (mounted)
          setState(() {
            status = ImportStatus.unexpectedError;
            message = 'No se pudo leer el archivo. Reintenta o elige otro PDF.';
          });
        return;
      }
      if (!mounted) return;
      if (bytes.isEmpty ||
          bytes.length > maxPdfBytes ||
          bytes.length < 5 ||
          bytes[0] != 37 ||
          bytes[1] != 80 ||
          bytes[2] != 68 ||
          bytes[3] != 70 ||
          bytes[4] != 45) {
        setState(() {
          status = ImportStatus.formatError;
          message = bytes.isEmpty
              ? 'El archivo está vacío.'
              : 'El archivo no es un PDF UPSA legible.';
        });
        return;
      }
      // Da al navegador un frame para mostrar la lectura antes del parser síncrono.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      try {
        final parsed = await widget.parsePdf(bytes);
        if (mounted)
          setState(() {
            draft = parsed;
            status = ImportStatus.success;
            message = parsed.subjects.isEmpty || parsed.blocks.isEmpty
                ? 'No se detectó un horario completo. Revisa los avisos o elige otro PDF.'
                : null;
          });
      } on UpsaPdfFormatException {
        if (mounted)
          setState(() {
            status = ImportStatus.formatError;
            message = 'El PDF está dañado o tiene un formato incompatible.';
          });
      } catch (_) {
        if (mounted)
          setState(() {
            status = ImportStatus.unexpectedError;
            message =
                'No se pudo procesar el PDF. Reintenta o elige otro archivo.';
          });
      }
    } catch (_) {
      if (mounted)
        setState(() {
          status = ImportStatus.unexpectedError;
          message = 'No se pudo abrir el selector. Reintenta.';
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void openReview() {
    if (draft == null || busy || saving) return;
    final controller = ImportReviewController.fromParserResult(draft!);
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (reviewContext) => ImportReviewPage(
              controller: controller,
              onCancel: () {
                Navigator.of(reviewContext).pop();
                if (mounted)
                  setState(() {
                    draft = null;
                    status = ImportStatus.empty;
                  });
              },
              onConfirm: (result) => confirmReviewed(result, reviewContext),
            ),
          ),
        )
        .then((_) => controller.dispose());
  }

  Future<void> confirmReviewed(
    ImportReviewResult result,
    BuildContext reviewContext,
  ) async {
    if (saving) return;
    final from = await showDatePicker(
      context: reviewContext,
      helpText: 'Inicio de vigencia del semestre',
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: DateTime.now(),
    );
    if (from == null || !reviewContext.mounted) return;
    final until = await showDatePicker(
      context: reviewContext,
      helpText: 'Fin de vigencia del semestre',
      firstDate: from,
      lastDate: DateTime(2100),
      initialDate: from,
    );
    if (until == null || !reviewContext.mounted) return;
    setState(() => saving = true);
    try {
      await ConfirmImportUseCase(repository)(
        confirmed: result,
        validFrom: from,
        validUntil: until,
      );
      if (!mounted || !reviewContext.mounted) return;
      Navigator.of(reviewContext).pop();
      setState(() {
        draft = null;
        status = ImportStatus.empty;
      });
      await loadSchedule();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Horario importado correctamente.')),
        );
    } catch (_) {
      if (reviewContext.mounted)
        ScaffoldMessenger.of(reviewContext).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el horario. Intenta de nuevo.'),
          ),
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Mi Horario Universitario',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('pick-pdf'),
              onPressed: busy || saving ? null : selectPdf,
              icon: const Icon(Icons.upload_file),
              label: Text(
                draft == null ? 'Seleccionar PDF UPSA' : 'Elegir otro PDF',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (status == ImportStatus.empty)
          const Text('Sin archivo seleccionado. Elige un PDF de horario UPSA.'),
        if (status == ImportStatus.selected)
          const Text('Archivo seleccionado.'),
        if (status == ImportStatus.reading) ...[
          const Text('Archivo seleccionado.'),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          const Text('Leyendo y procesando el PDF…'),
        ],
        if (status == ImportStatus.success) ...[
          Text(
            'Extracción terminada: ${draft!.subjects.length} materias y ${draft!.blocks.length} bloques detectados.',
          ),
          if (draft!.issues.isEmpty) const Text('Sin advertencias del lector.'),
          for (final issue in draft!.issues)
            ListTile(
              dense: true,
              leading: Icon(
                issue.isError
                    ? Icons.error_outline
                    : Icons.warning_amber_outlined,
              ),
              title: Text(issue.toString()),
            ),
          FilledButton(
            key: const ValueKey('review-pdf'),
            onPressed: busy || saving ? null : openReview,
            child: const Text('Revisar y corregir'),
          ),
          TextButton(
            key: const ValueKey('cancel-import'),
            onPressed: busy || saving
                ? null
                : () => setState(() {
                      draft = null;
                      status = ImportStatus.empty;
                    }),
            child: const Text('Cancelar importación'),
          ),
        ],
        if (message != null) Text(message!),
        if (status == ImportStatus.unexpectedError)
          TextButton(
            onPressed: busy ? null : selectPdf,
            child: const Text('Reintentar o elegir otro archivo'),
          ),
        const SizedBox(height: 24),
        if (widget.manualClassRepository != null &&
            widget.subjectRepository != null) ...[
          ManualClassesSection(
            repository: widget.manualClassRepository!,
            subjectRepository: widget.subjectRepository!,
          ),
          const SizedBox(height: 24),
        ],
        if (widget.personalBlockRepository != null) ...[
          PersonalBlocksSection(repository: widget.personalBlockRepository!),
          const SizedBox(height: 24),
        ],
        Text(
          'Horario importado',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (savedBlocks
            .where(
              (raw) => raw is Map<String, dynamic> && raw['source'] != 'manual',
            )
            .isEmpty)
          const Text('Aún no has importado tu horario.'),
        for (final raw in savedBlocks)
          if (raw is Map<String, dynamic> && raw['source'] != 'manual')
            _SavedBlockCard(raw),
      ],
    );
  }
}

class _SavedBlockCard extends StatelessWidget {
  const _SavedBlockCard(this.block);
  final Map<String, dynamic> block;

  @override
  Widget build(BuildContext context) {
    final subject = block['subjects'] as Map<String, dynamic>?;
    final weekday = block['weekday'] as int? ?? 1;
    final start = block['start_minute'] as int? ?? 0;
    final end = block['end_minute'] as int? ?? 0;
    const days = [
      '',
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    String time(int m) =>
        '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${subject?['name'] ?? 'Materia'}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              '${weekday >= 1 && weekday <= 7 ? days[weekday] : 'Día'} '
              '${time(start)}–${time(end)} · Aula ${block['room'] ?? 'sin especificar'}',
            ),
          ],
        ),
      ),
    );
  }
}
