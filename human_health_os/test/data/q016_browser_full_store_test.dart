// Q016 independent review: the development web store against the real
// browser's localStorage, filled until the browser itself refuses (its own
// QuotaExceededError). Checks the two things Q016 relies on that a VM
// stand-in cannot show: the browser's error is caught as
// StorageWriteRefused VAULT_WRITE_FAILED, and a refused setItem keeps the
// old value whole. Browser only:
//   flutter test --platform chrome test/data/q016_browser_full_store_test.dart
// Synthetic data only; the filler keys are removed after each test.
@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/backup/data_files_web.dart';
import 'package:human_health_os/src/data/local/slot_log_sink.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

@JS('localStorage')
external BrowserStorage get _localStorage;

@JS('localStorage.clear')
external void _clear();

const key = 'q016-review.vault';

/// Fills the store with synthetic keys until 64 more characters are refused.
void fill(BrowserStorage s) {
  var n = 0;
  for (var size = 1 << 20; size >= 1;) {
    try {
      s.setItem('q016-fill-$n'.toJS, ('x' * size).toJS);
      n++;
    } catch (_) {
      size ~/= 2;
    }
  }
}

void main() {
  tearDown(() => _clear());

  test('a write the full browser store refuses is VAULT_WRITE_FAILED and '
      'keeps the stored value whole', () async {
    final storage = _localStorage;
    final sink = SlotLogSink(BrowserTextSlots(storage), key);
    await sink.create('{"header":"synthetic"}');
    await sink.appendLines(['{"line":1}']);
    final before = storage.getItem(key.toJS)!.toDart;
    fill(storage);
    for (var i = 0; i < 3; i++) {
      await expectLater(
        sink.appendLines(['{"line":"synthetic ${'y' * 200}"}']),
        throwsA(
          isA<StorageWriteRefused>().having(
            (e) => e.code,
            'code',
            'VAULT_WRITE_FAILED',
          ),
        ),
      );
      expect(storage.getItem(key.toJS)!.toDart, before);
    }
  });
}
