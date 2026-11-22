import '../domain/repositories/personal_block_repository.dart';

/// Adaptador temporal para desarrollar la UI de #24 sin Supabase.
class InMemoryPersonalBlockRepository implements PersonalBlockRepository {
  final Map<String, PersonalBlock> _blocks = {};
  int _nextId = 0;

  @override
  Future<List<PersonalBlock>> getPersonalBlocks() async {
    final result = _blocks.values.toList()
      ..sort((a, b) {
        final byDay = a.weekday.compareTo(b.weekday);
        return byDay != 0 ? byDay : a.startMinute.compareTo(b.startMinute);
      });
    return result;
  }

  @override
  Future<PersonalBlock> createPersonalBlock(PersonalBlock block) async {
    final saved = block.copyWith(id: 'personal-${++_nextId}');
    _blocks[saved.id] = saved;
    return saved;
  }

  @override
  Future<PersonalBlock> updatePersonalBlock(PersonalBlock block) async {
    if (!_blocks.containsKey(block.id)) throw const PersonalBlockAccessDenied();
    _blocks[block.id] = block;
    return block;
  }

  @override
  Future<void> deletePersonalBlock(String id) async {
    if (_blocks.remove(id) == null) throw const PersonalBlockAccessDenied();
  }
}
