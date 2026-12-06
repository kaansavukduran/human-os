/// The development vault log kept as one text value in a key-value store
/// (the browser's `localStorage` in a development web build). Pure Dart, so
/// the VM tests run it against a stand-in store.
library;

import '../../domain/ports/health_repository.dart' show StorageWriteRefused;
import '../backup/data_files.dart' show TextSlots;
import 'log_repository.dart';

/// The log under [key] in [slots]. Every write replaces the whole value, so
/// a batch is written once (I002: an import of 10,000 lines used to copy
/// the growing text 10,000 times and could fill the store part way). A
/// write that the store refuses (full) changes nothing, and says so:
/// [StorageWriteRefused] `VAULT_WRITE_FAILED`, as the desktop file's batch
/// write does (I003). Before Q016 the browser's own error went on as it
/// was: the import page named its type ("Nothing was saved (JSObject)")
/// and the repository took the refused line for one cut short, so the next
/// write first added an empty line to the store.
class SlotLogSink implements LogSink, BatchLogSink {
  SlotLogSink(this.slots, this.key);

  final TextSlots slots;
  final String key;

  @override
  Future<String?> read() async => slots.get(key);

  @override
  Future<void> create(String text) async => _set('$text\n');

  @override
  Future<void> appendLine(String line) => appendLines([line]);

  @override
  Future<void> appendLines(List<String> lines) async {
    if (lines.isEmpty) return;
    final out = StringBuffer(slots.get(key) ?? '');
    for (final l in lines) {
      out
        ..write(l)
        ..write('\n');
    }
    _set(out.toString());
  }

  /// One write of the whole value. A key-value store writes a value whole
  /// or not at all (the browser's `localStorage.setItem` throws and keeps
  /// the old value when it is full), so any failure means nothing changed.
  void _set(String value) {
    try {
      slots.set(key, value);
    } catch (_) {
      throw const StorageWriteRefused('VAULT_WRITE_FAILED');
    }
  }
}
