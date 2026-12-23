import 'package:flutter/material.dart';

/// Garis putus horizontal 1px — pemisah blok struk (detail & gambar P1).
class SplitDashedDivider extends StatelessWidget {
  const SplitDashedDivider({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    width: double.infinity,
    child: CustomPaint(painter: _GarisPutus(color)),
  );
}

class _GarisPutus extends CustomPainter {
  const _GarisPutus(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    const garis = 5.0, jeda = 4.0; // sama dengan DashedBorderPainter
    for (var x = 0.0; x < size.width; x += garis + jeda) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset((x + garis).clamp(0, size.width), 0.5),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_GarisPutus old) => old.color != color;
}
