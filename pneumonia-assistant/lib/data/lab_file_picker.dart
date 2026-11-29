import 'lab_file_picker_stub.dart'
    if (dart.library.html) 'lab_file_picker_web.dart' as platform_picker;
import 'lab_file_picker_stub.dart' show PickedLabFile;

export 'lab_file_picker_stub.dart' show PickedLabFile;

Future<PickedLabFile?> pickLabReportFile() => platform_picker.pickLabReportFileImpl();
