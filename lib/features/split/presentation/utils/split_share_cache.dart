import 'dart:io';

import 'package:path_provider/path_provider.dart';

final _polaSplit = RegExp(r'^split_share_.+\.png$');

/// §5.2 S-E3 — salinan PNG berisi nama teman tertinggal di
/// `cacheDir/share_plus/` sampai share BERIKUTNYA (termasuk melewati logout).
/// Dipanggil lewat `_akhiriSesiLokal` (logout, hapus akun, ganti pemilik —
/// V1) dan, dengan [includeSharePlusCache] `false`, saat app start (V23: hanya
/// berkas asli yatim; `share_plus/` mungkin masih dibaca aplikasi penerima).
/// Best-effort: tak pernah melempar.
Future<void> sweepSplitShareCache({
  Future<Directory> Function() tempDir = getTemporaryDirectory,
  bool includeSharePlusCache = true,
}) async {
  try {
    final dir = await tempDir();
    // Tiap penghapusan berdiri sendiri: satu gagal tak membatalkan sisanya.
    if (includeSharePlusCache) {
      try {
        final salinan = Directory('${dir.path}/share_plus');
        if (await salinan.exists()) await salinan.delete(recursive: true);
      } catch (_) {}
    }
    await for (final e in dir.list(followLinks: false)) {
      if (e is File && _polaSplit.hasMatch(e.uri.pathSegments.last)) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  } catch (_) {}
}
