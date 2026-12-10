import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_manual_class_repository.dart';
import '../lib/data/supabase_schedule_repository.dart';
import '../lib/data/supabase_subject_repository.dart';
import '../lib/domain/models/subject.dart';
import '../lib/domain/repositories/manual_class_repository.dart';
import '../lib/domain/schedule_import.dart';
import 'support/in_memory_auth_storage.dart';

Future<void> _expectDirectManualIsolation({
  required SupabaseClient owner,
  required SupabaseClient other,
  required String blockId,
  required String subjectId,
}) async {
  final ownerId = owner.auth.currentUser!.id;
  final before = await owner
      .from('schedule_blocks')
      .select()
      .eq('id', blockId)
      .eq('source', 'manual')
      .single();

  expect(
    await other.from('schedule_blocks').select('id').eq('id', blockId),
    isEmpty,
  );
  expect(
    await other
        .from('schedule_blocks')
        .update({'room': 'Intento cruzado sintético'})
        .eq('id', blockId)
        .select('id'),
    isEmpty,
  );
  expect(
    await other.from('schedule_blocks').delete().eq('id', blockId).select('id'),
    isEmpty,
  );
  await expectLater(
    other.from('schedule_blocks').insert({
      'user_id': ownerId,
      'subject_id': subjectId,
      'weekday': 1,
      'start_minute': 600,
      'end_minute': 660,
      'valid_from': '2030-02-01',
      'valid_until': '2030-06-30',
      'source': 'manual',
    }),
    throwsA(
      isA<PostgrestException>().having((error) => error.code, 'code', '42501'),
    ),
  );
  expect(
    await owner.from('schedule_blocks').select().eq('id', blockId).single(),
    before,
  );
}

/// HU-15 / #30 · Solo contra un Supabase local desechable (datos sintéticos).
void main() {
  final url = Platform.environment['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey =
      Platform.environment['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');

  test(
    'CRUD de clases manuales, aislamiento entre usuarios y reimportación',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final password = 'Synthetic-${suffix}x!';
      SupabaseClient newClient() => SupabaseClient(
            url,
            anonKey,
            authOptions:
                AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
          );
      final clientA = newClient();
      final clientB = newClient();
      addTearDown(clientA.dispose);
      addTearDown(clientB.dispose);
      final emailA = 'manual-a-$suffix@example.test';
      final emailB = 'manual-b-$suffix@example.test';
      await clientA.auth.signUp(email: emailA, password: password);
      await clientB.auth.signUp(email: emailB, password: password);
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: password))
          .user!;
      final userB = (await clientB.auth
              .signInWithPassword(email: emailB, password: password))
          .user!;

      final subjectA = await SupabaseSubjectRepository(clientA).createSubject(
        Subject(
          id: '',
          userId: userA.id,
          courseCode: 'ZZM101',
          groupCode: 'A',
          name: 'Materia sintética',
        ),
      );
      final repoA = SupabaseManualClassRepository(clientA);
      final repoB = SupabaseManualClassRepository(clientB);
      ManualClassBlock klass({
        String id = '',
        int start = 450,
        int end = 540,
      }) =>
          ManualClassBlock(
            id: id,
            subjectId: subjectA.id,
            weekday: 1,
            startMinute: start,
            endMinute: end,
            validFrom: DateTime(2030, 2, 1),
            validUntil: DateTime(2030, 6, 30),
            room: 'Aula sintética',
          );

      // Crear y listar.
      final created = await repoA.createManualClass(klass());
      expect(created.id, isNotEmpty);
      expect((await repoA.getManualClasses()).map((b) => b.id), [created.id]);

      // Choques permitidos: misma franja.
      final overlap = await repoA.createManualClass(klass());
      expect(overlap.id, isNot(created.id));

      // Usuario B: no ve, no edita, no borra, no usa la materia de A.
      expect(await repoB.getManualClasses(), isEmpty);
      await expectLater(
        repoB.updateManualClass(klass(id: created.id, start: 600, end: 660)),
        throwsA(isA<ManualClassAccessDenied>()),
      );
      await expectLater(
        repoB.deleteManualClass(created.id),
        throwsA(isA<ManualClassAccessDenied>()),
      );
      await expectLater(
        repoB.createManualClass(klass()),
        throwsA(isA<ManualClassSubjectNotFound>()),
      );
      expect(userB.id, isNot(userA.id));
      final subjectsB = SupabaseSubjectRepository(clientB);
      final subjectB = await subjectsB.createSubject(
        Subject(
          id: '',
          userId: userB.id,
          courseCode: 'ZZM101',
          groupCode: 'B',
          name: 'Materia sintética B',
        ),
      );
      final blockB = await repoB.createManualClass(
        klass().copyWith(subjectId: subjectB.id),
      );
      await _expectDirectManualIsolation(
        owner: clientA,
        other: clientB,
        blockId: created.id,
        subjectId: subjectA.id,
      );
      await _expectDirectManualIsolation(
        owner: clientB,
        other: clientA,
        blockId: blockB.id,
        subjectId: subjectB.id,
      );
      expect((await repoB.getManualClasses()).map((b) => b.id), [blockB.id]);

      // Editar.
      final edited = await repoA.updateManualClass(
        created.copyWith(startMinute: 480, endMinute: 570),
      );
      expect(edited.startMinute, 480);

      // Bloque importado del PDF: el repositorio manual no lo ve ni lo toca.
      final pdfRow = await clientA
          .from('schedule_blocks')
          .insert({
            'user_id': userA.id,
            'subject_id': subjectA.id,
            'weekday': 3,
            'start_minute': 600,
            'end_minute': 690,
            'valid_from': '2030-02-01',
            'valid_until': '2030-06-30',
            'source': 'pdf_upsa',
          })
          .select('id')
          .single();
      final pdfId = pdfRow['id'] as String;
      expect(
        (await repoA.getManualClasses()).any((b) => b.id == pdfId),
        isFalse,
      );
      await expectLater(
        repoA.deleteManualClass(pdfId),
        throwsA(isA<ManualClassAccessDenied>()),
      );

      // Reimportar mediante el contrato HU-04 conserva las clases manuales.
      await SupabaseScheduleRepository(clientA).applyConfirmedImport(
        validFrom: DateTime(2030, 2, 1),
        validUntil: DateTime(2030, 6, 30),
        subjects: const [
          ImportedSubject(code: 'ZZM101', group: 'A', name: 'Materia sintética'),
        ],
        blocks: const [
          ImportedBlock(
            code: 'ZZM101',
            group: 'A',
            weekday: 2,
            startMinute: 600,
            endMinute: 690,
            room: 'Aula PDF',
          ),
        ],
      );
      final pdfAfterImport = await clientA
          .from('schedule_blocks')
          .select('id, weekday, start_minute, end_minute')
          .eq('user_id', userA.id)
          .eq('source', 'pdf_upsa');
      expect(pdfAfterImport, hasLength(1));
      expect(pdfAfterImport.single['id'], isNot(pdfId));
      expect(pdfAfterImport.single['weekday'], 2);
      final afterImport = await repoA.getManualClasses();
      expect(afterImport.map((b) => b.id).toSet(), {created.id, overlap.id});
      final keptEdited = afterImport.singleWhere((b) => b.id == created.id);
      expect(keptEdited.startMinute, 480);
      expect(keptEdited.endMinute, 570);
      expect(keptEdited.room, 'Aula sintética');

      // Eliminar y limpiar datos sintéticos.
      await repoB.deleteManualClass(blockB.id);
      await subjectsB.deleteSubject(subjectB.id);
      await repoA.deleteManualClass(created.id);
      await repoA.deleteManualClass(overlap.id);
      expect(await repoA.getManualClasses(), isEmpty);
      await clientA
          .from('schedule_blocks')
          .delete()
          .eq('user_id', userA.id)
          .eq('subject_id', subjectA.id);
      await SupabaseSubjectRepository(clientA).deleteSubject(subjectA.id);

      // Sin sesión no hay acceso.
      await clientA.auth.signOut();
      await expectLater(
        repoA.getManualClasses(),
        throwsA(isA<ManualClassAccessDenied>()),
      );
    },
    skip: !local || anonKey.isEmpty
        ? 'Requires disposable local Supabase URL and anon key in environment.'
        : false,
  );
}
