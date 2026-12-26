import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Basis data lama yang pulih dari backup atau pindah HP membawa antrean basi
/// yang bisa menimpa cloud (#294).
void main() {
  const res = 'android/app/src/main/res/xml';
  const domain = [
    'root',
    'file',
    'database',
    'sharedpref',
    'external',
    'device_root',
    'device_file',
    'device_database',
    'device_sharedpref',
  ];

  String baca(String path) => File(path).readAsStringSync();

  test('manifest memasang ketiga atribut backup', () {
    final aplikasi = RegExp(
      '<application[^>]*>',
    ).firstMatch(baca('android/app/src/main/AndroidManifest.xml'))![0]!;
    for (final atribut in [
      'android:allowBackup="false"',
      'android:dataExtractionRules="@xml/data_extraction_rules"',
      'android:fullBackupContent="@xml/backup_rules"',
    ]) {
      expect(aplikasi, contains(atribut));
    }
  });

  for (final (berkas, bagian) in [
    ('data_extraction_rules', 'cloud-backup'),
    ('data_extraction_rules', 'device-transfer'),
    ('backup_rules', 'full-backup-content'),
  ]) {
    test('$bagian mengecualikan semua domain', () {
      final isi = RegExp(
        '<$bagian>(.*?)</$bagian>',
        dotAll: true,
      ).firstMatch(baca('$res/$berkas.xml'))![1]!;
      expect(isi, isNot(contains('<include')));
      for (final d in domain) {
        expect(isi, contains('<exclude domain="$d" path="."/>'));
      }
    });
  }
}
