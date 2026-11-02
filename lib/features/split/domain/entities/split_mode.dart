/// Mode split (§3). [wire] = nilai di kolom Drift `mode` dan Firestore.
enum SplitMode {
  equal('equal'),
  itemized('itemized');

  const SplitMode(this.wire);
  final String wire;

  /// Nilai asing → null (tak pernah melempar): pemanggil yang memutuskan
  /// apakah itu "kolom bertipe salah" (restore K5e) atau "rusak" (codec).
  static SplitMode? fromWire(Object? v) => switch (v) {
    'equal' => SplitMode.equal,
    'itemized' => SplitMode.itemized,
    _ => null,
  };
}
