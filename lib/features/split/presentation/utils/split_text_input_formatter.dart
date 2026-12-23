import 'package:flutter/services.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';

/// V7 — karakter terlarang (kontrol, pengendali arah, lebar-nol) dibuang saat
/// diketik/ditempel: pesan "Terlalu panjang" akan menyesatkan untuk kasus ini.
/// `fitsTextLimit`, writer, dan codec tetap MENOLAKNYA (pertahanan berlapis).
class SplitTextInputFormatter extends TextInputFormatter {
  const SplitTextInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!hasForbiddenChars(newValue.text)) return newValue;
    final bersih = stripForbiddenChars(newValue.text);
    return TextEditingValue(
      text: bersih,
      selection: TextSelection.collapsed(offset: bersih.length),
    );
  }
}
