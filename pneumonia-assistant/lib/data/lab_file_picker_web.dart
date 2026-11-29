// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

import 'lab_file_picker_stub.dart';

Future<PickedLabFile?> pickLabReportFileImpl() {
  final completer = Completer<PickedLabFile?>();
  final input = html.FileUploadInputElement()..accept = 'image/*,.pdf';
  input.onChange.listen((_) {
    final file = input.files?.isNotEmpty == true ? input.files!.first : null;
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final reader = html.FileReader();
    reader.onLoadEnd.listen((_) {
      final result = reader.result;
      if (result is ByteBuffer) {
        completer.complete(PickedLabFile(
          name: file.name,
          mimeType: file.type,
          bytes: Uint8List.view(result),
        ));
      } else if (result is Uint8List) {
        completer.complete(PickedLabFile(
          name: file.name,
          mimeType: file.type,
          bytes: result,
        ));
      } else {
        completer.complete(null);
      }
    });
    reader.onError.listen((_) {
      if (!completer.isCompleted) completer.complete(null);
    });
    reader.readAsArrayBuffer(file);
  });
  input.click();
  return completer.future;
}
