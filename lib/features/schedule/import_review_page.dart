import 'package:flutter/material.dart';

import '../../design_system/campus_form_editor.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_tokens.dart';

import 'import_review_controller.dart';
import 'import_review_models.dart';

/// HU-03 · Vista previa editable del horario extraído del PDF.
///
/// - Muestra materias, grupos y bloques editables.
/// - Muestra errores (bloquean) y advertencias (informativas).
/// - Cancelar no guarda nada.
/// - Confirmar pide confirmación explícita y recién entonces llama
///   `onConfirm`. Guardar en Supabase es trabajo de HU-04 (#5).
class ImportReviewPage extends StatefulWidget {
  const ImportReviewPage({
    super.key,
    required this.controller,
    required this.onConfirm,
    this.onCancel,
    this.isSessionCurrent,
  });

  final ImportReviewController controller;
  final ValueChanged<ImportReviewResult> onConfirm;

  /// Si es null, cancelar hace `Navigator.maybePop`.
  final VoidCallback? onCancel;
  final bool Function()? isSessionCurrent;

  @override
  State<ImportReviewPage> createState() => _ImportReviewPageState();
}

class _ImportReviewPageState extends State<ImportReviewPage> {
  ImportReviewController get c => widget.controller;
  final _dialogs = CampusDialogHost();
  bool _isCurrent() => mounted && widget.isSessionCurrent?.call() != false;

  @override
  void dispose() {
    _dialogs.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (c.isDirty) {
      final discard = await _dialogs.show<bool>(
        context,
        (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('¿Descartar cambios?'),
          content: const Text(
            'Se perderán tus correcciones. No se guardó ningún horario.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Seguir revisando'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Descartar'),
            ),
          ],
        ),
      );
      if (discard != true || !_isCurrent()) return;
    }
    if (!_isCurrent()) return;
    if (widget.onCancel != null) {
      widget.onCancel!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _confirm() async {
    if (c.hasErrors || !_isCurrent()) return;
    final warnings = c.validationIssues.length;
    final ok = await _dialogs.show<bool>(
      context,
      (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('¿Importar este horario?'),
        content: Text(
          'Se importarán ${c.subjects.length} materias y '
          '${c.blocks.length} bloques horarios.'
          '${warnings > 0 ? '\nQuedan $warnings advertencias sin resolver.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Revisar de nuevo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, importar'),
          ),
        ],
      ),
    );
    if (ok == true && _isCurrent()) widget.onConfirm(c.buildResult());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final orphans = c.orphanBlocks;
        const title = 'Revisar horario importado';
        final titleStyle = Theme.of(context).textTheme.titleLarge!;
        final titlePainter = TextPainter(
          text: TextSpan(text: title, style: titleStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final fitsToolbar =
            titlePainter.width <= MediaQuery.sizeOf(context).width - 80;
        titlePainter.dispose();
        return Scaffold(
          appBar: AppBar(title: fitsToolbar ? const Text(title) : null),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!fitsToolbar)
                Padding(
                  padding: const EdgeInsets.only(bottom: CampusSpace.md),
                  child: Semantics(
                    header: true,
                    child: Text(title, style: titleStyle),
                  ),
                ),
              _IssuesPanel(
                title: 'Avisos del lector de PDF',
                issues: c.parserIssues,
              ),
              _IssuesPanel(
                title: 'Revisa antes de confirmar',
                issues: c.validationIssues,
              ),
              for (final s in c.subjects)
                _SubjectCard(key: ValueKey('subject-${s.uid}'), c: c, s: s),
              if (orphans.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Bloques sin materia',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final b in {
                      for (final o in orphans) o.subjectKey: o,
                    }.values)
                      OutlinedButton.icon(
                        key: ValueKey('create-subject-${b.subjectKey}'),
                        onPressed: () => c.createSubjectFor(b),
                        icon: const Icon(Icons.add),
                        label: Text('Crear materia ${b.subjectKey}'),
                      ),
                  ],
                ),
                for (final b in orphans)
                  _BlockRow(
                    key: ValueKey('block-${b.uid}'),
                    c: c,
                    b: b,
                    showSubject: true,
                  ),
              ],
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(
                    key: const ValueKey('cancel-button'),
                    onPressed: _cancel,
                    child: const Text('Cancelar'),
                  ),
                  FilledButton(
                    key: const ValueKey('confirm-button'),
                    onPressed: c.hasErrors ? null : _confirm,
                    child: const Text('Confirmar importación'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _IssuesPanel extends StatelessWidget {
  const _IssuesPanel({required this.title, required this.issues});

  final String title;
  final List<ReviewIssue> issues;

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(title, style: Theme.of(context).textTheme.titleSmall),
            ),
            for (final i in issues)
              ListTile(
                dense: true,
                leading: Icon(
                  i.isError ? Icons.error_outline : Icons.warning_amber,
                  color: i.isError ? scheme.error : Colors.amber.shade800,
                ),
                title: Text(i.message),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _field({
  required Key key,
  required String label,
  required String value,
  required double width,
  required ValueChanged<String> onChanged,
}) {
  return _ReviewField(
    label: label,
    width: width,
    child: TextFormField(
      key: key,
      initialValue: value,
      onChanged: onChanged,
    ),
  );
}

class _ReviewField extends StatelessWidget {
  const _ReviewField({
    required this.label,
    required this.width,
    required this.child,
  });

  final String label;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final compact = constraints.maxWidth < 350;
          return SizedBox(
            width: compact ? constraints.maxWidth : width * scale,
            child: CampusFormField(label: label, child: child),
          );
        },
      );
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({super.key, required this.c, required this.s});

  final ImportReviewController c;
  final EditableSubject s;

  @override
  Widget build(BuildContext context) {
    final blocks = c.blocksOf(s);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: CampusSpace.md,
                    children: [
                      _field(
                        key: ValueKey('subject-code-${s.uid}'),
                        label: 'Código',
                        value: s.courseCode,
                        width: 120,
                        onChanged: (v) => c.renameSubject(s, courseCode: v),
                      ),
                      _field(
                        key: ValueKey('subject-group-${s.uid}'),
                        label: 'Grupo',
                        value: s.groupCode,
                        width: 80,
                        onChanged: (v) => c.renameSubject(s, groupCode: v),
                      ),
                      _field(
                        key: ValueKey('subject-name-${s.uid}'),
                        label: 'Materia',
                        value: s.name,
                        width: 260,
                        onChanged: (v) => c.edit(() => s.name = v),
                      ),
                      _field(
                        key: ValueKey('subject-instructor-${s.uid}'),
                        label: 'Docente',
                        value: s.instructor,
                        width: 220,
                        onChanged: (v) => c.edit(() => s.instructor = v),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('delete-subject-${s.uid}'),
                  tooltip: 'Quitar materia',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => c.removeSubject(s),
                ),
              ],
            ),
            const SizedBox(height: CampusSpace.md),
            for (final b in blocks)
              _BlockRow(key: ValueKey('block-${b.uid}'), c: c, b: b),
            TextButton.icon(
              key: ValueKey('add-block-${s.uid}'),
              onPressed: () => c.addBlock(s),
              icon: const Icon(Icons.add),
              label: const Text('Agregar bloque'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({
    super.key,
    required this.c,
    required this.b,
    this.showSubject = false,
  });

  final ImportReviewController c;
  final EditableBlock b;
  final bool showSubject;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: CampusSpace.md),
      child: Wrap(
        spacing: 8,
        runSpacing: CampusSpace.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showSubject) ...[
            _field(
              key: ValueKey('block-code-${b.uid}'),
              label: 'Código',
              value: b.courseCode,
              width: 120,
              onChanged: (v) => c.edit(() => b.courseCode = v),
            ),
            _field(
              key: ValueKey('block-group-${b.uid}'),
              label: 'Grupo',
              value: b.groupCode,
              width: 80,
              onChanged: (v) => c.edit(() => b.groupCode = v),
            ),
          ],
          _ReviewField(
            label: 'Día',
            width: 160,
            child: DropdownButtonFormField<int>(
              key: ValueKey('block-day-${b.uid}'),
              initialValue: b.weekday >= 1 && b.weekday <= 7 ? b.weekday : null,
              isExpanded: true,
              items: [
                for (var d = 1; d <= 7; d++)
                  DropdownMenuItem(
                    value: d,
                    child: Text(kDayNames[d], overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) c.edit(() => b.weekday = v);
              },
            ),
          ),
          _field(
            key: ValueKey('block-start-${b.uid}'),
            label: 'Inicio (HH:MM)',
            value: b.startText,
            width: 142,
            onChanged: (v) => c.edit(() => b.startText = v),
          ),
          _field(
            key: ValueKey('block-end-${b.uid}'),
            label: 'Fin (HH:MM)',
            value: b.endText,
            width: 142,
            onChanged: (v) => c.edit(() => b.endText = v),
          ),
          _field(
            key: ValueKey('block-room-${b.uid}'),
            label: 'Aula',
            value: b.room,
            width: 110,
            onChanged: (v) => c.edit(() => b.room = v),
          ),
          IconButton(
            key: ValueKey('delete-block-${b.uid}'),
            tooltip: 'Quitar bloque',
            icon: const Icon(Icons.close),
            onPressed: () => c.removeBlock(b),
          ),
        ],
      ),
    );
  }
}
