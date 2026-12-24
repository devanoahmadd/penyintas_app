import 'package:flutter/material.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';

/// Hiasan isian split (keputusan pemilik 2026-12-24): kotak SEWARNA latar
/// layar + garis tepi, supaya tetap flat. Karena isi kotak tak berbeda dari
/// latar, garis tepi satu-satunya penanda isian → `muted*` (4,77 / 4,82:1),
/// bukan `border*` bawaan tema (1,31 / 1,28:1; batas komponen UI 3:1).
InputDecoration splitFieldDecoration(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return InputDecoration(
    filled: true,
    fillColor: isDark ? AppColors.bgDark : AppColors.bgLight,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(
        color: isDark ? AppColors.mutedDark : AppColors.mutedLight,
      ),
    ),
  );
}

/// Isian yang diketuk (membuka keypad / pilihan), tampil sama dengan
/// `TextField` ber-[splitFieldDecoration]. Ikon kanan memberi tahu apa yang
/// terbuka saat diketuk.
class SplitTapField extends StatelessWidget {
  const SplitTapField({
    super.key,
    required this.icon,
    required this.onTap,
    this.label,
    this.value,
    this.valueStyle,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? label;

  /// null = belum diisi: label turun ke dalam kotak, seperti TextField kosong.
  final String? value;

  /// Bawaan [AppTextStyles.body].
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teks = isDark ? AppColors.textDark : AppColors.textLight;
    final soft = isDark ? AppColors.textSoftDark : AppColors.textSoftLight;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: InputDecorator(
          isEmpty: value == null,
          // Tanpa isi: latar layar tembus, dan riak InkWell tetap terlihat.
          decoration: splitFieldDecoration(context).copyWith(
            filled: false,
            labelText: label,
            suffixIcon: Icon(icon, color: soft),
          ),
          child: value == null
              ? null
              : Text(
                  value!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (valueStyle ?? AppTextStyles.body).copyWith(
                    color: teks,
                  ),
                ),
        ),
      ),
    );
  }
}
