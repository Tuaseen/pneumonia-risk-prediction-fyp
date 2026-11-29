import 'dart:typed_data';

class PickedLabFile {
  final String name;
  final String mimeType;
  final Uint8List bytes;

  const PickedLabFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });
}

Future<PickedLabFile?> pickLabReportFileImpl() async => null;
