/// The development vault log kept as one text value in a key-value store
/// (the browser's `localStorage` in a development web build). Pure Dart, so
/// the VM tests run it against a stand-in store.
library;

import '../backup/data_files.dart' show TextSlots;
import 'log_repository.dart';

/// The log under [key] in [slots]. Every write replaces the whole value, so
/// a batch is written once (I002: an import of 10,000 lines used to copy
/// the growing text 10,000 times and could fill the store part way). A
/// write that the store refuses (full) changes nothing.
class SlotLogSink implements LogSink, BatchLogSink {
  SlotLogSink(this.slots, this.key);

  final TextSlots slots;
  final String key;

  @override
  Future<String?> read() async => slots.get(key);

  @override
  Future<void> create(String text) async => slots.set(key, '$text\n');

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
    slots.set(key, out.toString());
  }
}
