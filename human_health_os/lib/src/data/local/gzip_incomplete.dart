/// A .gz file that ends before its last member does (U049): an
/// interrupted download, for example. Nothing read from it may be used.
class GzipIncompleteError implements Exception {
  const GzipIncompleteError();

  @override
  String toString() => 'GzipIncompleteError';
}
