import 'package:flutter/widgets.dart';

/// V24 — kotak widget pemicu dalam koordinat global; `share_plus` di iPad
/// mewajibkannya. Null bila belum di-layout. Hitung SEBELUM `pop`/`await`.
Rect? splitShareOrigin(BuildContext context) {
  final kotak = context.findRenderObject();
  if (kotak is! RenderBox || !kotak.hasSize) return null;
  return kotak.localToGlobal(Offset.zero) & kotak.size;
}
