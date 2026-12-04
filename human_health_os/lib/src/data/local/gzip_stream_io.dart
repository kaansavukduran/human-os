import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'gzip_incomplete.dart';

/// Decompresses a .gz byte stream as it is read (no whole file in memory)
/// and refuses one that was cut short (U049).
///
/// The platform decoder checks each member's CRC32 and length (ISIZE) when
/// that member ends, but says nothing when the input stops inside a
/// member: it hands over what it decoded so far. So after the file's last
/// byte one small, complete member of known text ([_endText]) is added.
/// When the file was whole, the decoder is between members and decodes
/// that member, so the output ends with exactly that text, which is then
/// removed. When the file was cut, its unfinished member swallows the
/// added bytes: the decoder fails (a header, length or CRC that does not
/// match) or the output does not end with the text. Either way
/// [GzipIncompleteError] is thrown, and nothing read from the file may be
/// used. A file of several members is still read whole. A file cut exactly
/// between two members is itself a whole, valid gzip file and cannot be
/// told apart from one.
///
/// A file that is damaged (not gzip, or a member whose CRC or length
/// fails, the last member's included) throws the decoder's
/// [FormatException], as before.
Stream<List<int>> gunzipStream(Stream<List<int>> bytes) async* {
  final out = _Collected();
  final input = gzip.decoder.startChunkedConversion(out);
  final end = _EndCheck(_endText.length);
  var held = const <int>[];
  await for (final chunk in bytes) {
    held = _feed(input, held, chunk);
    for (final piece in end.pass(out.take())) {
      yield piece;
    }
  }
  // The kept-back bytes are the file's own: a length (ISIZE) that fails
  // there is damage, "could not be read", like a CRC or length that fails
  // earlier (U050, U049 review R-3). Only the added member's failure says
  // "cut".
  if (held.isNotEmpty) input.add(held);
  try {
    input.add(_endMember);
    input.close();
  } on FormatException {
    throw const GzipIncompleteError();
  }
  for (final piece in end.pass(out.take())) {
    yield piece;
  }
  if (!end.keptEquals(_endText)) throw const GzipIncompleteError();
}

const bool canGunzip = true;

/// The text of the member added after the file's last byte; any fixed text
/// works, a longer one makes a chance match on a cut file less likely.
final List<int> _endText = utf8.encode(
  'Human OS U049: the gzip input ended between members.\n',
);
final List<int> _endMember = gzip.encode(_endText);

/// Adds [chunk] so that every possible member start (the bytes 1f 8b 08)
/// begins a new add. The platform decoder drops whatever follows a
/// member's end in the same add when finishing that member gave no new
/// output (an empty member, or a chunk that ended inside a member's
/// trailer), so a file of several members could lose a member without an
/// error, or fail. Bytes at the end of [chunk] that may begin a member
/// start split over two chunks are returned, to be added first next time.
List<int> _feed(ByteConversionSink input, List<int> held, List<int> chunk) {
  if (held.isNotEmpty) input.add(held);
  var end = chunk.length;
  var next = const <int>[];
  if (end >= 2 && chunk[end - 2] == 0x1f && chunk[end - 1] == 0x8b) {
    next = const [0x1f, 0x8b];
    end -= 2;
  } else if (end >= 1 && chunk[end - 1] == 0x1f) {
    next = const [0x1f];
    end -= 1;
  }
  var start = 0;
  var p = end > 3 ? chunk.indexOf(0x1f, 1) : -1;
  while (p >= 0 && p + 2 < end) {
    if (chunk[p + 1] == 0x8b && chunk[p + 2] == 0x08) {
      input.addSlice(chunk, start, p, false);
      start = p;
    }
    p = chunk.indexOf(0x1f, p + 1);
  }
  if (start < end) input.addSlice(chunk, start, end, false);
  return next;
}

/// What the decoder produced since the last [take].
class _Collected implements Sink<List<int>> {
  final _chunks = <List<int>>[];

  @override
  void add(List<int> chunk) => _chunks.add(chunk);

  @override
  void close() {}

  List<List<int>> take() {
    final all = List<List<int>>.of(_chunks);
    _chunks.clear();
    return all;
  }
}

/// Holds back the last [n] decoded bytes, so the added member's text is
/// never passed on.
class _EndCheck {
  _EndCheck(this.n);

  final int n;
  List<int> _kept = const [];

  Iterable<List<int>> pass(List<List<int>> chunks) sync* {
    for (final c in chunks) {
      if (c.length >= n) {
        if (_kept.isNotEmpty) yield _kept;
        if (c.length > n) {
          yield c is Uint8List
              ? Uint8List.sublistView(c, 0, c.length - n)
              : c.sublist(0, c.length - n);
        }
        _kept = c.sublist(c.length - n);
      } else {
        final all = [..._kept, ...c];
        if (all.length > n) {
          yield all.sublist(0, all.length - n);
          _kept = all.sublist(all.length - n);
        } else {
          _kept = all;
        }
      }
    }
  }

  bool keptEquals(List<int> expected) {
    if (_kept.length != expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (_kept[i] != expected[i]) return false;
    }
    return true;
  }
}
