import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Adaptador pequeño para poder probar el selector sin abrir el navegador.
class PdfSelection {
  const PdfSelection({
    required this.name,
    required this.size,
    required this.readBytes,
  });

  final String name;
  final int? size;
  final Future<Uint8List> Function() readBytes;
}

typedef PickPdf = Future<PdfSelection?> Function();

Future<PdfSelection?> pickUpsaPdf() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: ['pdf'],
  );
  if (file == null) return null;
  return PdfSelection(
    name: file.name,
    size: file.lengthSync(),
    readBytes: file.readAsBytes,
  );
}
