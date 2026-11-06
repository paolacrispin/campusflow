import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_schedule_repository.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

void main() {
  test('Probar guardado de horario en Supabase', () async {
    // Inicializar Supabase cliente
    final client = SupabaseClient(
      'https://vwtomopwiwgfbpoufhtg.supabase.co',
      'PEGA_AQUI_TU_PUBLISHABLE_O_ANON_KEY',
    );

    // Iniciar sesión con la cuenta de prueba que registraste en la app
    final authResponse = await client.auth.signInWithPassword(
      email: 'TU_CORREO_DE_PRUEBA',
      password: 'TU_PASSWORD_DE_PRUEBA',
    );
    expect(authResponse.user, isNotNull);

    // Parsear el PDF
    final file = File('fixtures/horario_test.pdf');
    final bytes = file.readAsBytesSync();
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
  });
}