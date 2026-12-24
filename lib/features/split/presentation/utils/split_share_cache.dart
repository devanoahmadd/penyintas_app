import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Nama berkas gambar yang dibagikan: `penyintas-split-2026-12-23-065112.png`
/// (tanggal split + jam kirim). Satu nama untuk semua bahasa, tanpa judul
/// maupun nama orang (S-E3); jam kirim membuatnya unik antarpengiriman.
String splitShareFileName({required int dayKey, required DateTime sentAt}) {
  String dua(int n) => n.toString().padLeft(2, '0');
  final tanggal =
      '${dayKey ~/ 10000}-${dua(dayKey ~/ 100 % 100)}-${dua(dayKey % 100)}';
  final jam = '${dua(sentAt.hour)}${dua(sentAt.minute)}${dua(sentAt.second)}';
  return 'penyintas-split-$tanggal-$jam.png';
}

/// Nama baru dan nama lama (`split_share_{uuid}.png`, versi sebelumnya).
final _polaSplit = RegExp(r'^(penyintas-split-|split_share_).+\.png$');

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
