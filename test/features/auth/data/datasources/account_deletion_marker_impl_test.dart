import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/auth/data/datasources/account_deletion_marker_impl.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../helpers/prefs_tiruan.dart';

void main() {
  final waktu = DateTime.utc(2026, 12, 25, 10);
  late PrefsTiruan prefs;

  AccountDeletionMarkerImpl buat([DateTime? jam]) => AccountDeletionMarkerImpl(
    SharedPreferencesAsync(),
    clock: () => jam ?? waktu,
  );

  setUp(() {
    prefs = PrefsTiruan();
    SharedPreferencesAsyncPlatform.instance = prefs;
  });

  test('mark → load dari objek baru mengembalikan uid, tahap, dan waktu; '
      'clear → null', () async {
    final m = buat();
    expect(await m.mark('a', DeletionStage.requested), isTrue);

    final baru = buat();
    expect(baru.current, isNull);
    await baru.load();
    expect(baru.current!.uid, 'a');
    expect(baru.current!.stage, DeletionStage.requested);
    expect(baru.current!.requestedAt.isAtSameMomentAs(waktu), isTrue);
    expect(baru.isHeld('a'), isTrue);
    expect(baru.isHeld('b'), isFalse);

    await baru.clear();
    expect(baru.current, isNull);
    final lain = buat();
    await lain.load();
    expect(lain.current, isNull);
  });

  test('confirmed mempertahankan waktu permintaan; requested ulang '
      'memperbaruinya', () async {
    await buat().mark('a', DeletionStage.requested);
    final nanti = waktu.add(const Duration(minutes: 5));
    final m = buat(nanti);
    await m.load();
    await m.mark('a', DeletionStage.confirmed);
    expect(m.current!.stage, DeletionStage.confirmed);
    expect(m.current!.requestedAt.isAtSameMomentAs(waktu), isTrue);

    await m.mark('a', DeletionStage.requested);
    expect(m.current!.requestedAt.isAtSameMomentAs(nanti), isTrue);
  });

  test('salinan di memori terisi sebelum penyimpanan selesai', () {
    final m = buat();
    m.mark('a', DeletionStage.requested).ignore();
    expect(m.isHeld('a'), isTrue);
  });

  test('gagal sekali → dicoba lagi, true', () async {
    prefs.gagalTulis = 1;
    expect(await buat().mark('a', DeletionStage.requested), isTrue);
  });

  test(
    'penyimpanan gagal → tidak melempar, mark mengembalikan false',
    () async {
      prefs.gagalTulis = 99;
      final m = buat();
      expect(await m.mark('a', DeletionStage.requested), isFalse);
      expect(m.current, isNull, reason: 'server belum dipanggil');
      prefs.gagalBaca = true;
      await expectLater(m.load(), completes);
      await expectLater(m.clear(), completes);
    },
  );

  // Server sudah menjawab: kenyataannya tidak berubah karena disk gagal.
  test('confirmed gagal disimpan → tetap confirmed di memori', () async {
    final m = buat();
    await m.mark('a', DeletionStage.requested);
    prefs.gagalTulis = 99;
    expect(await m.mark('a', DeletionStage.confirmed), isFalse);
    expect(m.current!.stage, DeletionStage.confirmed);
  });

  for (final isi in ['bukan json', '{}', '{"uid":"a","stage":"zz"}', '[]']) {
    test('isi rusak ($isi) → current null, tidak melempar', () async {
      await SharedPreferencesAsync().setString('account_deletion_pending', isi);
      final m = buat();
      await m.load();
      expect(m.current, isNull);
    });
  }

  test(
    'pembacaan pertama gagal → dicoba sekali lagi, penanda terbaca',
    () async {
      await buat().mark('a', DeletionStage.requested);
      prefs.gagalBacaKali = 1;
      final m = buat();
      await m.load();
      expect(m.isHeld('a'), isTrue);
    },
  );
}
