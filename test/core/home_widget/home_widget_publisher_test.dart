import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/home_widget/home_widget_publisher.dart';

class _Klien extends HomeWidgetClient {
  final isi = <String, Object?>{};
  final tersimpan = <Object?>[];
  int diperbarui = 0;
  Object? galat;
  Completer<void>? tahan;

  @override
  Future<void> save(String key, Object? value) async {
    await tahan?.future;
    if (galat != null) throw galat!;
    isi[key] = value;
    tersimpan.add(value);
  }

  @override
  Future<void> update() async => diperbarui++;
}

void main() {
  const kosong = {
    'days_to_live': null,
    'budget_today_formatted': null,
    'budget_status': null,
  };
  const penuh = {
    'days_to_live': 12,
    'budget_today_formatted': 'Rp50.000',
    'budget_status': 'safe',
  };
  late _Klien klien;
  late HomeWidgetPublisher penerbit;
  var tersegel = false;

  setUp(() {
    tersegel = false;
    klien = _Klien();
    penerbit = HomeWidgetPublisher(isSealed: () => tersegel, client: klien);
  });

  Future<void> kirim() =>
      penerbit.publish(daysToLive: 12, budget: 'Rp50.000', status: 'safe');

  test('publish → ketiga kunci tersimpan, widget diperbarui', () async {
    await kirim();
    expect(klien.isi, penuh);
    expect(klien.diperbarui, 1);
  });

  test('clear → ketiga kunci null, widget diperbarui', () async {
    await kirim();
    await penerbit.clear();
    expect(klien.isi, kosong);
    expect(klien.diperbarui, 2);
  });

  test('publish X → clear → publish X → nilai dikirim lagi', () async {
    await kirim();
    await penerbit.clear();
    await kirim();
    expect(klien.isi, penuh);
  });

  test('publish nilai sama dua kali → dikirim sekali', () async {
    await kirim();
    await kirim();
    expect(klien.diperbarui, 1);
  });

  test('tersegel → publish tidak mengirim', () async {
    tersegel = true;
    await kirim();
    expect(klien.tersimpan, isEmpty);
    expect(klien.diperbarui, 0);
  });

  test('tersegel selagi menunggu giliran → publish tidak mengirim', () async {
    klien.tahan = Completer();
    final hapus = penerbit.clear();
    final terbit = kirim();
    tersegel = true;
    klien.tahan!.complete();
    await Future.wait([hapus, terbit]);
    expect(klien.isi, kosong);
  });

  test('clear selagi publish berjalan → keadaan akhir kosong', () async {
    final tahan = klien.tahan = Completer();
    final terbit = kirim();
    await pumpEventQueue();
    klien.tahan = null; // hanya kiriman pertama yang lambat
    final hapus = penerbit.clear();
    await pumpEventQueue();
    tahan.complete();
    await Future.wait([terbit, hapus]);
    expect(klien.isi, kosong);
  });

  test(
    'plugin melempar → tidak melempar, nilai tidak dianggap terkirim',
    () async {
      klien.galat = StateError('plugin');
      await kirim();
      await penerbit.clear();
      klien.galat = null;
      await kirim();
      expect(klien.isi, penuh);
    },
  );

  test('kiriman baru gagal di tengah → nilai lama dikirim lagi', () async {
    await kirim();
    klien.galat = StateError('plugin');
    await penerbit.publish(daysToLive: 1, budget: 'Rp1', status: 'danger');
    klien.galat = null;
    await kirim();
    expect(klien.diperbarui, 2);
  });

  test('plugin menggantung → giliran berikutnya tetap jalan', () async {
    penerbit = HomeWidgetPublisher(
      isSealed: () => false,
      client: klien,
      timeout: const Duration(milliseconds: 10),
    );
    klien.tahan = Completer();
    await kirim();
    klien.tahan = null;
    await penerbit.clear();
    expect(klien.isi, kosong);
  });
}
