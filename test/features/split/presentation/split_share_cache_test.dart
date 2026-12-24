import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_share_cache.dart';

void main() {
  test(
    'T29.11 · sapu: hapus share_plus/ & split_share_*.png; berkas lain tetap',
    () async {
      final tmp = await Directory.systemTemp.createTemp('sapu');
      addTearDown(() => tmp.delete(recursive: true));
      await Directory('${tmp.path}/share_plus').create();
      await File('${tmp.path}/share_plus/salinan.png').writeAsBytes([1]);
      await File('${tmp.path}/split_share_abc.png').writeAsBytes([1]);
      await File('${tmp.path}/lain.png').writeAsBytes([1]);
      await sweepSplitShareCache(tempDir: () async => tmp);
      expect(Directory('${tmp.path}/share_plus').existsSync(), isFalse);
      expect(File('${tmp.path}/split_share_abc.png').existsSync(), isFalse);
      expect(File('${tmp.path}/lain.png').existsSync(), isTrue);
    },
  );

  test('T29.12 · sapu tak pernah melempar (temp tak bisa dibaca)', () async {
    await expectLater(
      sweepSplitShareCache(
        tempDir: () async => throw const FileSystemException('x'),
      ),
      completes,
    );
  });

  test(
    'T29.13 · V1: _akhiriSesiLokal (logout DAN ganti pemilik) menyapu cache share',
    () {
      final src = File(
        'lib/core/di/injection_container.dart',
      ).readAsStringSync();
      final i = src.indexOf('Future<void> _akhiriSesiLokal()');
      expect(i, greaterThan(-1));
      expect(
        src.substring(i, src.indexOf('\n}', i)),
        contains('sweepSplitShareCache()'),
      );
      expect(src, contains('onSessionEnded: _akhiriSesiLokal'));
      expect(src, contains('onForeignDataCleared: _akhiriSesiLokal'));
    },
  );

  test(
    'T29.14 · V23 mode start: sapu PNG asli yatim, folder share_plus/ TETAP',
    () async {
      final tmp = await Directory.systemTemp.createTemp('sapu-start');
      addTearDown(() => tmp.delete(recursive: true));
      await Directory('${tmp.path}/share_plus').create();
      await File('${tmp.path}/share_plus/salinan.png').writeAsBytes([1]);
      await File('${tmp.path}/split_share_yatim.png').writeAsBytes([1]);
      await sweepSplitShareCache(
        tempDir: () async => tmp,
        includeSharePlusCache: false,
      );
      expect(File('${tmp.path}/share_plus/salinan.png').existsSync(), isTrue);
      expect(File('${tmp.path}/split_share_yatim.png').existsSync(), isFalse);
    },
  );

  test('T29.15 · V23: main.dart memanggil sapuan mode start', () {
    expect(
      File('lib/main.dart').readAsStringSync(),
      contains('sweepSplitShareCache(includeSharePlusCache: false)'),
    );
  });

  test(
    'U9 · sapu mengenali nama baru DAN nama lama; berkas mirip lain tetap',
    () async {
      final tmp = await Directory.systemTemp.createTemp('sapu-nama');
      addTearDown(() => tmp.delete(recursive: true));
      const hapus = [
        'penyintas-split-2026-12-23-065112.png',
        'split_share_abc.png',
      ];
      const tetap = ['penyintas-split.pdf', 'penyintas-laporan.png'];
      for (final n in [...hapus, ...tetap]) {
        await File('${tmp.path}/$n').writeAsBytes([1]);
      }
      await sweepSplitShareCache(tempDir: () async => tmp);
      for (final n in hapus) {
        expect(File('${tmp.path}/$n').existsSync(), isFalse, reason: n);
      }
      for (final n in tetap) {
        expect(File('${tmp.path}/$n').existsSync(), isTrue, reason: n);
      }
    },
  );
}
