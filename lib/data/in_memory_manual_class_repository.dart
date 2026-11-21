import '../domain/repositories/manual_class_repository.dart';

/// Adaptador temporal para desarrollar la UI de #16 sin Supabase.
/// [subjectExists] reproduce la FK hacia `subjects` del usuario.
class InMemoryManualClassRepository implements ManualClassRepository {
  final bool Function(String subjectId) subjectExists;
  final Map<String, ManualClassBlock> _blocks = {};
  int _nextId = 0;

  InMemoryManualClassRepository({
    bool Function(String subjectId)? subjectExists,
  }) : subjectExists = subjectExists ?? ((_) => true);

  @override
  Future<List<ManualClassBlock>> getManualClasses() async {
    final result = _blocks.values.toList()
      ..sort((a, b) {
        final byDay = a.weekday.compareTo(b.weekday);
        return byDay != 0 ? byDay : a.startMinute.compareTo(b.startMinute);
      });
    return result;
  }

  @override
  Future<ManualClassBlock> createManualClass(ManualClassBlock block) async {
    if (!subjectExists(block.subjectId)) {
      throw const ManualClassSubjectNotFound();
    }
    final saved = block.copyWith(id: 'manual-${++_nextId}');
    _blocks[saved.id] = saved;
    return saved;
  }

  @override
  Future<ManualClassBlock> updateManualClass(ManualClassBlock block) async {
    if (!_blocks.containsKey(block.id)) throw const ManualClassAccessDenied();
    if (!subjectExists(block.subjectId)) {
      throw const ManualClassSubjectNotFound();
    }
    _blocks[block.id] = block;
    return block;
  }

  @override
  Future<void> deleteManualClass(String id) async {
    if (_blocks.remove(id) == null) throw const ManualClassAccessDenied();
  }
}
