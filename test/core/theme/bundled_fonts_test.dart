import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:penyintas_app/core/theme/font_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dir = 'assets/google_fonts';

  test('T26.1 · tepat enam .ttf — tak ada weight lain ikut dibundel', () {
    final ada = Directory(dir)
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.ttf'))
        .toSet();
    expect(ada, kBundledFontFiles.keys.toSet());
  });

  test(
    'T26.2 · C7: SHA-256 & ukuran tiap berkas cocok (google_fonts tak memeriksa hash aset)',
    () {
      for (final MapEntry(key: nama, value: info)
          in kBundledFontFiles.entries) {
        final bytes = File('$dir/$nama').readAsBytesSync();
        expect(bytes.length, info.bytes, reason: nama);
        expect(sha256.convert(bytes).toString(), info.sha256, reason: nama);
      }
    },
  );

  test(
    'T26.3 · C7: setiap berkas dimuat FontLoader dari asset bundle',
    () async {
      for (final nama in kBundledFontFiles.keys) {
        final loader = FontLoader('c7_$nama')
          ..addFont(rootBundle.load('$dir/$nama'));
        await expectLater(loader.load(), completes, reason: nama);
      }
    },
  );

  test(
    'T26.4 · pubspec mendaftarkan folder & manifest memuat keenamnya',
    () async {
      expect(
        File('pubspec.yaml').readAsStringSync(),
        contains('- assets/google_fonts/'),
      );
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      for (final nama in kBundledFontFiles.keys) {
        expect(manifest.listAssets(), contains('$dir/$nama'));
      }
    },
  );

  test(
    'T26.5 · fetching runtime MATI → enam weight P1 tetap termuat via google_fonts (nama berkas cocok)',
    () async {
      GoogleFonts.config.allowRuntimeFetching = false;
      addTearDown(() => GoogleFonts.config.allowRuntimeFetching = true);
      GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600);
      GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700);
      GoogleFonts.interTight(fontWeight: FontWeight.w400);
      GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w500);
      GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600);
      GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700);
      await expectLater(GoogleFonts.pendingFonts(), completes);
    },
  );

  test(
    'T26.6 · lisensi OFL ketiga keluarga terdaftar di LicenseRegistry',
    () async {
      addTearDown(LicenseRegistry.reset);
      registerFontLicenses();
      final paket = <String>{};
      await for (final l in LicenseRegistry.licenses) {
        final teks = l.paragraphs.map((p) => p.text).join(' ');
        if (teks.contains('SIL OPEN FONT LICENSE')) paket.addAll(l.packages);
      }
      expect(
        paket,
        containsAll(['Plus Jakarta Sans', 'Inter Tight', 'JetBrains Mono']),
      );
    },
  );
}
