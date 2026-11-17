import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_schedule_repository.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';
import 'support/supabase_test_env.dart';

const _pdfPath = 'fixtures/horario_test.pdf';

Object _skip() {
  final env = SupabaseTestEnv.skipUnless(
    [...SupabaseTestEnv.base, ...SupabaseTestEnv.userA],
  );
  if (env != false) return env;
  return File(_pdfPath).existsSync() ? false : 'PDF local no disponible';
}

void main() {
  test('Probar guardado de horario en Supabase', () async {
    final client = SupabaseClient(
      SupabaseTestEnv.url,
      SupabaseTestEnv.publishableKey,
    );

    // Cuenta de prueba (desde variables de entorno, nunca en el código)
    final authResponse = await client.auth.signInWithPassword(
      email: SupabaseTestEnv.emailA,
      password: SupabaseTestEnv.passwordA,
    );
    expect(authResponse.user, isNotNull);

    // Parsear el PDF
    final bytes = File(_pdfPath).readAsBytesSync();
    final result = UpsaPdfParser.parsePdfBytes(bytes);

    // Guardar en Supabase
    final repo = SupabaseScheduleRepository(client);
    await repo.saveScheduleResult(result);

    // Verificar que se guardaron
    final subjects = await repo.getSubjects();
    final blocks = await repo.getScheduleBlocks();

    print('\n✓ Materias guardadas en Supabase: ${subjects.length}');
    print('✓ Bloques guardados en Supabase: ${blocks.length}');

    expect(subjects.isNotEmpty, isTrue);
    expect(blocks.isNotEmpty, isTrue);
  }, skip: _skip(),);
}
