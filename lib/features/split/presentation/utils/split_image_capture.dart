import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

const _logo = 'assets/images/logo-m7.svg';

/// P19 — penjaga eksplisit: enam font P1 dimuat lewat FontLoader dengan NAMA
/// KELUARGA milik google_fonts (memuat ulang keluarga yang sama aman), lalu
/// SVG logo di-precache. `pendingFonts()` global TIDAK dipakai: future gagal
/// font lain (mis. weight non-bundel saat offline) menetap di sana selamanya.
Future<void> prepareSplitImageAssets() async {
  final pasangan = <(TextStyle, String)>[
    (
      GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
      'PlusJakartaSans-SemiBold.ttf',
    ),
    (
      GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
      'PlusJakartaSans-Bold.ttf',
    ),
    (
      GoogleFonts.interTight(fontWeight: FontWeight.w400),
      'InterTight-Regular.ttf',
    ),
    (
      GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w500),
      'JetBrainsMono-Medium.ttf',
    ),
    (
      GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600),
      'JetBrainsMono-SemiBold.ttf',
    ),
    (
      GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700),
      'JetBrainsMono-Bold.ttf',
    ),
  ];
  for (final (gaya, berkas) in pasangan) {
    final loader = FontLoader(gaya.fontFamily!)
      ..addFont(rootBundle.load('assets/google_fonts/$berkas'));
    await loader.load();
  }
  // `loadBytes` = `svg.cache.putIfAbsent(cacheKey, _load)`; kunci tanpa konteks
  // = tema default + rootBundle — sama dengan kunci SvgPicture.asset di app.
  await const SvgAssetLoader(_logo).loadBytes(null);
}

/// Pola `report_page.dart` — boundary sendiri, bukan overlay tersembunyi (S-E4).
Future<Uint8List> captureSplitReceipt(
  GlobalKey key, {
  double pixelRatio = 3,
}) async {
  final obj = key.currentContext?.findRenderObject();
  if (obj is! RenderRepaintBoundary) {
    throw StateError('boundary struk belum terpasang');
  }
  final image = await obj.toImage(pixelRatio: pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('encode PNG gagal');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// V24 — iPad melempar bila `sharePositionOrigin` kosong.
Future<ShareResult> _shareDefault(XFile f, Rect? origin) => SharePlus.instance
    .share(ShareParams(files: [f], sharePositionOrigin: origin));
String _uuidV4() => const Uuid().v4();

/// Seam test — default = produksi.
class SplitImageDeps {
  const SplitImageDeps({
    this.prepare = prepareSplitImageAssets,
    this.capture = captureSplitReceipt,
    this.tempDir = getTemporaryDirectory,
    this.share = _shareDefault,
    this.newId = _uuidV4,
  });

  final Future<void> Function() prepare;
  final Future<Uint8List> Function(GlobalKey key) capture;
  final Future<Directory> Function() tempDir;
  final Future<ShareResult> Function(XFile file, Rect? origin) share;
  final String Function() newId;
}
