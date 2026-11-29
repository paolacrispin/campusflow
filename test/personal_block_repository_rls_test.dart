import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_personal_block_repository.dart';
import '../lib/domain/repositories/personal_block_repository.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-07 / #8 · Repositorio de bloqueos contra Supabase real, con datos
/// sintéticos. Se salta si no hay variables de entorno. Dos modos:
///
/// - **Local** (`localhost`/`127.0.0.1`): Supabase desechable; la prueba crea
///   sus propios usuarios con `signUp`.
/// - **Desarrollo** (`*.supabase.co`): requiere `CAMPUSFLOW_TEST_ALLOW_REMOTE=1`
///   y dos usuarios de prueba **ya creados y confirmados**
///   (`CAMPUSFLOW_TEST_USER_{A,B}_{EMAIL,PASSWORD}`). No crea usuarios, así
///   que no deja cuentas residuales.
///
/// En ambos modos: si un usuario ya tiene bloqueos, la prueba falla antes de
/// crear nada (no toca datos que no son suyos), y al terminar borra solo los
/// bloqueos que creó, aunque falle a mitad.
void main() {
  final env = Platform.environment;
  final url = env['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey = env['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');

  final fixedUsers = [
    'CAMPUSFLOW_TEST_USER_A_EMAIL',
    'CAMPUSFLOW_TEST_USER_A_PASSWORD',
    'CAMPUSFLOW_TEST_USER_B_EMAIL',
    'CAMPUSFLOW_TEST_USER_B_PASSWORD',
  ].every((name) => (env[name] ?? '').isNotEmpty);
  final remote = uri != null &&
      uri.scheme == 'https' &&
      uri.host.endsWith('.supabase.co') &&
      env['CAMPUSFLOW_TEST_ALLOW_REMOTE'] == '1' &&
      fixedUsers;

  test(
    'CRUD, persistencia entre sesiones y aislamiento entre usuarios',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final generated = 'Synthetic-${suffix}x!';
      final emailA = remote
          ? env['CAMPUSFLOW_TEST_USER_A_EMAIL']!
          : 'personal-a-$suffix@example.test';
      final passwordA =
          remote ? env['CAMPUSFLOW_TEST_USER_A_PASSWORD']! : generated;
      final emailB = remote
          ? env['CAMPUSFLOW_TEST_USER_B_EMAIL']!
          : 'personal-b-$suffix@example.test';
      final passwordB =
          remote ? env['CAMPUSFLOW_TEST_USER_B_PASSWORD']! : generated;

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

      if (!remote) {
        await clientA.auth.signUp(email: emailA, password: passwordA);
        await clientB.auth.signUp(email: emailB, password: passwordB);
      }
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: passwordA))
          .user!;
      await clientB.auth.signInWithPassword(email: emailB, password: passwordB);
      final repoA = SupabasePersonalBlockRepository(clientA);
      final repoB = SupabasePersonalBlockRepository(clientB);

      // Limpieza controlada: solo los ids creados aquí.
      final createdA = <String>{};
      final createdB = <String>{};
      Future<void> cleanUp(
        SupabaseClient client,
        SupabasePersonalBlockRepository repo,
        String email,
        String password,
        Set<String> ids,
      ) async {
        if (ids.isEmpty) return;
        if (client.auth.currentSession == null) {
          await client.auth
              .signInWithPassword(email: email, password: password);
        }
        for (final id in ids.toList()) {
          try {
            await repo.deletePersonalBlock(id);
          } on PersonalBlockAccessDenied {
            // Ya se había borrado durante la prueba.
          }
          ids.remove(id);
        }
      }

      addTearDown(() => cleanUp(clientA, repoA, emailA, passwordA, createdA));
      addTearDown(() => cleanUp(clientB, repoB, emailB, passwordB, createdB));

      // Precondición: no tocar datos previos de los usuarios de prueba.
      expect(
        await repoA.getPersonalBlocks(),
        isEmpty,
        reason: 'El usuario de prueba A debe empezar sin bloqueos.',
      );
      expect(
        await repoB.getPersonalBlocks(),
        isEmpty,
        reason: 'El usuario de prueba B debe empezar sin bloqueos.',
      );

      final denied = throwsA(isA<PersonalBlockAccessDenied>());
      PersonalBlock block({int weekday = 1, int start = 450, int end = 540}) =>
          PersonalBlock(
            title: 'Bloqueo sintético HU-07',
            weekday: weekday,
            startMinute: start,
            endMinute: end,
            validFrom: DateTime(2030, 2, 1),
            validUntil: DateTime(2030, 6, 30),
          );
      Future<PersonalBlock> createA(PersonalBlock b) async {
        final saved = await repoA.createPersonalBlock(b);
        createdA.add(saved.id);
        return saved;
      }

      // Crear, listar en orden y permitir cruces.
      final tuesday = await createA(block(weekday: 2));
      final created = await createA(block());
      final overlap = await createA(block(start: 500, end: 600));
      expect(
        (await repoA.getPersonalBlocks()).map((b) => b.id),
        [created.id, overlap.id, tuesday.id],
      );

      // Aislamiento en ambas direcciones.
      final ofB = await repoB.createPersonalBlock(block(weekday: 5));
      createdB.add(ofB.id);
      expect((await repoB.getPersonalBlocks()).map((b) => b.id), [ofB.id]);
      for (final (repo, client, foreign) in [
        (repoB, clientB, created),
        (repoA, clientA, ofB),
      ]) {
        await expectLater(
          repo.updatePersonalBlock(foreign.copyWith(title: 'Ajeno')),
          denied,
        );
        await expectLater(repo.deletePersonalBlock(foreign.id), denied);
        // API directa, sin los filtros del repositorio.
        final table = client.from('personal_blocks');
        expect(await table.select('id').eq('id', foreign.id), isEmpty);
        expect(
          await table
              .update({'title': 'Ajeno'})
              .eq('id', foreign.id)
              .select('id'),
          isEmpty,
        );
        expect(await table.delete().eq('id', foreign.id).select('id'), isEmpty);
      }
      await expectLater(
        clientB.from('personal_blocks').insert({
          ...personalBlockToRow(block()),
          'user_id': userA.id,
        }),
        throwsA(isA<PostgrestException>()),
      );

      // Editar y comprobar que persiste tras cerrar sesión.
      await repoA.updatePersonalBlock(created.copyWith(title: 'Editado'));
      await clientA.auth.signOut();
      await expectLater(repoA.getPersonalBlocks(), denied);
      await clientA.auth
          .signInWithPassword(email: emailA, password: passwordA);
      final persisted = await repoA.getPersonalBlocks();
      expect(persisted, hasLength(3));
      expect(persisted.first.title, 'Editado');

      // Eliminar desde el repositorio (también es parte de lo probado).
      for (final b in persisted) {
        await repoA.deletePersonalBlock(b.id);
        createdA.remove(b.id);
      }
      expect(await repoA.getPersonalBlocks(), isEmpty);
      await repoB.deletePersonalBlock(ofB.id);
      createdB.remove(ofB.id);
      expect(await repoB.getPersonalBlocks(), isEmpty);
    },
    skip: anonKey.isEmpty || !(local || remote)
        ? 'Requiere Supabase local, o el de desarrollo con '
            'CAMPUSFLOW_TEST_ALLOW_REMOTE=1 y usuarios de prueba fijos.'
        : false,
  );
}
