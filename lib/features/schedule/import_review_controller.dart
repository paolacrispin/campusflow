import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'import_review_models.dart';
import 'upsa_pdf_parser.dart';

/// HU-03 · Estado de la revisión. Solo memoria: NO recibe repositorios
/// ni importa nada de `lib/data/`, así que no puede persistir antes de
/// la confirmación explícita (eso pertenece a HU-04).
class ImportReviewController extends ChangeNotifier {
  ImportReviewController({
    required List<EditableSubject> subjects,
    required List<EditableBlock> blocks,
    List<ReviewIssue> parserIssues = const [],
  })  : _subjects = List.of(subjects),
        _blocks = List.of(blocks),
        parserIssues = List.unmodifiable(parserIssues) {
    final uids = [
      ...subjects.map((s) => s.uid),
      ...blocks.map((b) => b.uid),
    ];
    _nextUid = uids.isEmpty ? 0 : uids.reduce(math.max) + 1;
  }

  /// Adaptador desde `UpsaPdfParser.parsePdfBytes(bytes)`.
  /// Usa los campos que el parser expone:
  ///   subjects: courseCode, groupCode, name, instructor
  ///   blocks:   courseCode, groupCode, weekday, startMinute, endMinute, room
  ///   issues:   errores de formato y advertencias del lector de PDF
  /// `parserIssues` reemplaza a `result.issues` si se pasa.
  factory ImportReviewController.fromParserResult(
    UpsaScheduleResult result, {
    List<ReviewIssue>? parserIssues,
  }) {
    var uid = 0;
    final subjects = <EditableSubject>[];
    for (final s in result.subjects) {
      subjects.add(EditableSubject(
        uid: uid++,
        courseCode: s.courseCode,
        groupCode: s.groupCode,
        name: s.name,
        instructor: s.instructor ?? '',
      ),);
    }
    final blocks = <EditableBlock>[];
    for (final b in result.blocks) {
      blocks.add(EditableBlock(
        uid: uid++,
        courseCode: b.courseCode,
        groupCode: b.groupCode,
        weekday: b.weekday,
        startText: formatHhMm(b.startMinute),
        endText: formatHhMm(b.endMinute),
        room: b.room,
      ),);
    }
    return ImportReviewController(
      subjects: subjects,
      blocks: blocks,
      parserIssues: parserIssues ??
          [
            for (final i in result.issues)
              ReviewIssue(
                i.isError ? IssueSeverity.error : IssueSeverity.warning,
                i.toString(),
              ),
          ],
    );
  }

  final List<EditableSubject> _subjects;
  final List<EditableBlock> _blocks;

  /// Avisos que vienen del lector de PDF. Se muestran, pero no bloquean
  /// la confirmación: lo que bloquea es la validación local de lo editado.
  final List<ReviewIssue> parserIssues;

  late int _nextUid;
  bool _dirty = false;

  List<EditableSubject> get subjects => List.unmodifiable(_subjects);
  List<EditableBlock> get blocks => List.unmodifiable(_blocks);
  bool get isDirty => _dirty;

  List<ReviewIssue> get validationIssues => validateReview(_subjects, _blocks);
  bool get hasErrors => validationIssues.any((i) => i.isError);

  List<EditableBlock> blocksOf(EditableSubject s) =>
      _blocks.where((b) => b.subjectKey == s.key).toList();

  /// Bloques cuyo código-grupo no coincide con ninguna materia.
  List<EditableBlock> get orphanBlocks {
    final keys = _subjects.map((s) => s.key).toSet();
    return _blocks.where((b) => !keys.contains(b.subjectKey)).toList();
  }

  /// Aplica un cambio simple (nombre, aula, día, horas…).
  void edit(void Function() change) {
    change();
    _dirty = true;
    notifyListeners();
  }

  /// Cambia código o grupo de una materia y arrastra sus bloques.
  void renameSubject(EditableSubject s, {String? courseCode, String? groupCode}) {
    final oldKey = s.key;
    final related = _blocks.where((b) => b.subjectKey == oldKey).toList();
    if (courseCode != null) s.courseCode = courseCode;
    if (groupCode != null) s.groupCode = groupCode;
    for (final b in related) {
      b.courseCode = s.courseCode;
      b.groupCode = s.groupCode;
    }
    _dirty = true;
    notifyListeners();
  }

  /// Crea una materia vacía (sin nombre) con el código-grupo de un bloque
  /// huérfano, para cuando el lector de PDF no detectó la materia.
  /// El nombre queda como error hasta que el usuario lo escriba.
  void createSubjectFor(EditableBlock b) {
    if (_subjects.any((s) => s.key == b.subjectKey)) return;
    _subjects.add(EditableSubject(
      uid: _nextUid++,
      courseCode: b.courseCode.trim(),
      groupCode: b.groupCode.trim(),
      name: '',
    ),);
    _dirty = true;
    notifyListeners();
  }

  void addBlock(EditableSubject s) {
    _blocks.add(EditableBlock(
      uid: _nextUid++,
      courseCode: s.courseCode,
      groupCode: s.groupCode,
      weekday: 1,
      startText: '',
      endText: '',
    ),);
    _dirty = true;
    notifyListeners();
  }

  void removeBlock(EditableBlock b) {
    _blocks.remove(b);
    _dirty = true;
    notifyListeners();
  }

  /// Quita la materia y sus bloques.
  void removeSubject(EditableSubject s) {
    final key = s.key;
    _subjects.remove(s);
    _blocks.removeWhere((b) => b.subjectKey == key);
    _dirty = true;
    notifyListeners();
  }

  /// Solo se llama tras la confirmación explícita del usuario.
  ImportReviewResult buildResult() {
    if (hasErrors) {
      throw StateError('No se puede confirmar un horario con errores.');
    }
    return ImportReviewResult(
      subjects: [
        for (final s in _subjects)
          ConfirmedSubject(
            courseCode: s.courseCode.trim(),
            groupCode: s.groupCode.trim(),
            name: s.name.trim(),
            instructor: s.instructor.trim(),
          ),
      ],
      blocks: [
        for (final b in _blocks)
          ConfirmedBlock(
            courseCode: b.courseCode.trim(),
            groupCode: b.groupCode.trim(),
            weekday: b.weekday,
            startMinute: b.startMinute!,
            endMinute: b.endMinute!,
            room: b.room.trim(),
          ),
      ],
    );
  }
}