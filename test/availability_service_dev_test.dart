import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_manual_class_repository.dart';
import '../lib/data/supabase_personal_block_repository.dart';
import '../lib/data/supabase_schedule_repository.dart';
import '../lib/data/supabase_study_preferences_repository.dart';
import '../lib/data/supabase_subject_repository.dart';
import '../lib/domain/availability_service.dart';
import '../lib/domain/models/subject.dart';
import '../lib/domain/repositories/manual_class_repository.dart';
import '../lib/domain/repositories/personal_block_repository.dart';
import '../lib/domain/repositories/study_preferences_repository.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-08 / #9 · Validación controlada de [AvailabilityService] con datos
/// persistidos en Supabase real (sintéticos). Se salta salvo que se active:
///
/// - Local (`localhost`/`127.0.0.1`), o desarrollo (`*.supabase.co`) con
///   `CAMPUSFLOW_TEST_ALLOW_REMOTE=1`.
/// - Siempre con dos usuarios de prueba **ya creados y confirmados**
///   (`CAMPUSFLOW_TEST_USER_{A,B}_{EMAIL,PASSWORD}`); no crea cuentas.
///
/// Si el usuario A ya tiene preferencias, materias, clases o bloqueos, o B
/// tiene bloqueos, falla antes de crear nada. Al terminar borra solo lo que
/// creó, aunque falle a mitad.
void main() {
  final env = Platform.environment;
  final url = env['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey = env['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');
  final remote = uri != null &&
      uri.scheme == 'https' &&
      uri.host.endsWith('.supabase.co') &&
      env['CAMPUSFLOW_TEST_ALLOW_REMOTE'] == '1';
  final fixedUsers = [
    'CAMPUSFLOW_TEST_USER_A_EMAIL',
    'CAMPUSFLOW_TEST_USER_A_PASSWORD',
    'CAMPUSFLOW_TEST_USER_B_EMAIL',
    'CAMPUSFLOW_TEST_USER_B_PASSWORD',
  ].every((name) => (env[name] ?? '').isNotEmpty);

  test(
    'calcula huecos con preferencias, clases y bloqueos guardados',
    () async {
      final emailA = env['CAMPUSFLOW_TEST_USER_A_EMAIL']!;
      final passwordA = env['CAMPUSFLOW_TEST_USER_A_PASSWORD']!;
      final emailB = env['CAMPUSFLOW_TEST_USER_B_EMAIL']!;
      final passwordB = env['CAMPUSFLOW_TEST_USER_B_PASSWORD']!;
      SupabaseClient newClient() => SupabaseClient(
            url,
            anonKey,
            authOptions:
                AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
          );
      final clientA = newClient();
      final clientB = newClient();
      // Los tearDown corren en orden inverso: la limpieza va antes de dispose.
      addTearDown(clientA.dispose);
      addTearDown(clientB.dispose);
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: passwordA))
          .user!;
      await clientB.auth.signInWithPassword(email: emailB, password: passwordB);

      final preferencesA = SupabaseStudyPreferencesRepository(clientA);
      final subjectsA = SupabaseSubjectRepository(clientA);
      final manualA = SupabaseManualClassRepository(clientA);
      final blocksA = SupabasePersonalBlockRepository(clientA);
      final blocksB = SupabasePersonalBlockRepository(clientB);
      final service = AvailabilityService(
        preferences: preferencesA,
        classes: SupabaseScheduleRepository(clientA),
        personalBlocks: blocksA,
      );

      // Limpieza controlada: solo lo creado aquí, en orden por las FK.
      var createdPreferences = false;
      final createdClasses = <String>[];
      final createdSubjects = <String>[];
      final createdBlocksA = <String>[];
      final createdBlocksB = <String>[];
      addTearDown(() async {
        // Cada borrado se intenta aunque falle otro; al final se informa.
        final failures = <Object>[];
        Future<void> attempt(Future<void> Function() delete) async {
          try {
            await delete();
          } catch (error) {
            failures.add(error);
          }
        }

        for (final id in createdClasses) {
          await attempt(() => manualA.deleteManualClass(id));
        }
        for (final id in createdSubjects) {
          await attempt(() => subjectsA.deleteSubject(id));
        }
        for (final id in createdBlocksA) {
          await attempt(() => blocksA.deletePersonalBlock(id));
        }
        for (final id in createdBlocksB) {
          await attempt(() => blocksB.deletePersonalBlock(id));
        }
        if (createdPreferences) {
          await attempt(
            () => clientA
                .from('user_preferences')
                .delete()
                .eq('user_id', userA.id),
          );
        }
        expect(failures, isEmpty, reason: 'Limpieza incompleta: $failures');
      });

      // Precondición: no tocar datos previos de los usuarios de prueba.
      Future<void> startsEmpty(Future<Object?> load, String what) async {
        final value = await load;
        expect(
          value == null || (value is List && value.isEmpty),
          isTrue,
          reason: 'El usuario de prueba debe empezar sin $what.',
        );
      }

      await startsEmpty(preferencesA.getStudyPreferences(), 'preferencias');
      await startsEmpty(subjectsA.getSubjects(), 'materias (A)');
      await startsEmpty(manualA.getManualClasses(), 'clases manuales (A)');
      await startsEmpty(blocksA.getPersonalBlocks(), 'bloqueos (A)');
      await startsEmpty(blocksB.getPersonalBlocks(), 'bloqueos (B)');

      // Lunes de un semestre sintético; se consulta desde el domingo previo.
      final monday = DateTime(2030, 3, 4);
      final now = DateTime(2030, 3, 3, 12);
      final from = DateTime(2030, 2, 1);
      final until = DateTime(2030, 6, 30);

      // Sin preferencias guardadas: configuración pendiente.
      expect(
        await service.freeSlotsForDay(day: monday, now: now),
        isA<AvailabilityNeedsPreferences>(),
      );

      createdPreferences = true;
      await preferencesA.saveStudyPreferences(
        const StudyPreferences(
          startMinute: 480,
          endMinute: 780,
          minSessionMinutes: 20,
          bufferMinutes: 5,
        ),
      );
      final subject = await subjectsA.createSubject(
        Subject(
          id: '',
          userId: userA.id,
          courseCode: 'SYN-HU08',
          groupCode: 'G1',
          name: 'Materia sintética HU-08',
        ),
      );
      createdSubjects.add(subject.id);
      final manualClass = await manualA.createManualClass(
        ManualClassBlock(
          subjectId: subject.id,
          weekday: DateTime.monday,
          startMinute: 540,
          endMinute: 600,
          validFrom: from,
          validUntil: until,
        ),
      );
      createdClasses.add(manualClass.id);
      final blockA = await blocksA.createPersonalBlock(
        PersonalBlock(
          title: 'Bloqueo sintético HU-08',
          weekday: DateTime.monday,
          startMinute: 660,
          endMinute: 720,
          validFrom: from,
          validUntil: until,
        ),
      );
      createdBlocksA.add(blockA.id);
      // Bloqueo de otro usuario que ocupa toda la mañana: no debe afectar a A.
      final blockB = await blocksB.createPersonalBlock(
        PersonalBlock(
          title: 'Bloqueo sintético HU-08 B',
          weekday: DateTime.monday,
          startMinute: 480,
          endMinute: 780,
          validFrom: from,
          validUntil: until,
        ),
      );
      createdBlocksB.add(blockB.id);

      final result = await service.freeSlotsForDay(day: monday, now: now);
      expect(result, isA<AvailabilityReady>());
      expect(
        [
          for (final s in (result as AvailabilityReady).slots)
            (s.startMinute, s.endMinute),
        ],
        [(480, 535), (605, 655), (725, 780)],
      );

      // Fuera de la vigencia guardada, la clase y el bloqueo no cuentan.
      final later = await service.freeSlotsForDay(
        day: DateTime(2030, 7, 1),
        now: now,
      );
      expect(
        [
          for (final s in (later as AvailabilityReady).slots)
            (s.startMinute, s.endMinute),
        ],
        [(480, 780)],
      );
    },
    skip: anonKey.isEmpty || !fixedUsers || !(local || remote)
        ? 'Requiere Supabase local o de desarrollo '
            '(CAMPUSFLOW_TEST_ALLOW_REMOTE=1) y usuarios de prueba fijos.'
        : false,
  );
}
