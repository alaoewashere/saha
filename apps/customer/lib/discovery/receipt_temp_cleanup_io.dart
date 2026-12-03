import 'dart:io';

Future<void> discardPickerTemporaryFile(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } catch (_) {
    // Picker cache cleanup is best-effort; the selected bytes remain in memory.
  }
}
