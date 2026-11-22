import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_personal_block_repository.dart';
import '../lib/domain/repositories/personal_block_repository.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-07 / #8 · Solo contra un Supabase local desechable (datos sintéticos).
void main() {
  final url = Platform.environment['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey =
      Platform.environment['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');

  test(
    'CRUD, persistencia entre sesiones y aislamiento entre usuarios',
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
      final emailA = 'personal-a-$suffix@example.test';
      final emailB = 'personal-b-$suffix@example.test';
      await clientA.auth.signUp(email: emailA, password: password);
      await clientB.auth.signUp(email: emailB, password: password);
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: password))
          .user!;
      await clientB.auth.signInWithPassword(email: emailB, password: password);
      final repoA = SupabasePersonalBlockRepository(clientA);
      final repoB = SupabasePersonalBlockRepository(clientB);
      final denied = throwsA(isA<PersonalBlockAccessDenied>());
      PersonalBlock block({int weekday = 1, int start = 450, int end = 540}) =>
          PersonalBlock(
            title: 'Bloqueo sintético',
            weekday: weekday,
            startMinute: start,
            endMinute: end,
            validFrom: DateTime(2030, 2, 1),
            validUntil: DateTime(2030, 6, 30),
          );

      // Crear, listar en orden y permitir cruces.
      final tuesday = await repoA.createPersonalBlock(block(weekday: 2));
      final created = await repoA.createPersonalBlock(block());
      final overlap =
          await repoA.createPersonalBlock(block(start: 500, end: 600));
      expect(
        (await repoA.getPersonalBlocks()).map((b) => b.id),
        [created.id, overlap.id, tuesday.id],
      );

      // Aislamiento en ambas direcciones.
      final ofB = await repoB.createPersonalBlock(block(weekday: 5));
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
      await clientA.auth.signInWithPassword(email: emailA, password: password);
      final persisted = await repoA.getPersonalBlocks();
      expect(persisted, hasLength(3));
      expect(persisted.first.title, 'Editado');

      // Eliminar y limpiar datos sintéticos.
      for (final b in persisted) {
        await repoA.deletePersonalBlock(b.id);
      }
      expect(await repoA.getPersonalBlocks(), isEmpty);
      await repoB.deletePersonalBlock(ofB.id);
    },
    skip: !local || anonKey.isEmpty
        ? 'Requires disposable local Supabase URL and anon key in environment.'
        : false,
  );
}
