/// Status payload baris split (kolom LOKAL `payloadState`, R1). Riwayat,
/// badge, dan ringkasan membaca ini TANPA decode payload.
enum SplitPayloadState {
  ok(0),
  newerVersion(1),
  corrupt(2);

  const SplitPayloadState(this.code);
  final int code;

  /// Kode asing (mis. ditulis build lain) = rusak — tak pernah melempar.
  static SplitPayloadState fromCode(int c) => switch (c) {
    0 => SplitPayloadState.ok,
    1 => SplitPayloadState.newerVersion,
    _ => SplitPayloadState.corrupt,
  };
}
