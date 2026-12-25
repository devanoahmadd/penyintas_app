import 'dart:async';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/di/injection_container.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/home_widget/home_widget_publisher.dart';
import 'package:penyintas_app/features/dashboard/domain/repositories/dashboard_repository.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';

class _Notif extends Fake implements NotificationRepository {
  int dipanggil = 0;
  Future<Either<Failure, void>> Function() perilaku = () async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> cancelAllScheduled() {
    dipanggil++;
    return perilaku();
  }
}

class _Dashboard extends Fake implements DashboardRepository {
  int dipanggil = 0;
  void Function() perilaku = () {};

  @override
  void invalidateSettingsCache() {
    dipanggil++;
    perilaku();
  }
}

class _Widget extends HomeWidgetClient {
  int dikosongkan = 0;
  bool gagal = false;

  @override
  Future<void> save(String key, Object? value) async {
    if (gagal) throw StateError('widget');
    if (value == null) dikosongkan++;
  }

  @override
  Future<void> update() async {}
}

void main() {
  late _Notif notif;
  late _Dashboard dashboard;
  late _Widget widget;

  setUp(() {
    notif = _Notif();
    dashboard = _Dashboard();
    sl.registerSingleton<NotificationRepository>(notif);
    sl.registerSingleton<DashboardRepository>(dashboard);
    widget = _Widget();
    sl.registerSingleton(
      HomeWidgetPublisher(isSealed: () => true, client: widget),
    );
  });
  tearDown(() => sl.reset());

  test(
    'T14A.37 · jalur normal: pengingat dibatalkan & cache dilepas',
    () async {
      await akhiriSesiLokalUntukTest();
      expect(notif.dipanggil, 1);
      expect(dashboard.dipanggil, 1);
    },
  );

  test(
    'T14A.38 · invalidate melempar sinkron: cancel tetap jalan & DITUNGGU, lalu Future gagal dengan galat itu',
    () async {
      final galat = StateError('invalidate gagal');
      final gerbang = Completer<Either<Failure, void>>();
      notif.perilaku = () => gerbang.future;
      dashboard.perilaku = () => throw galat;

      var selesai = false;
      final hasil = expectLater(
        akhiriSesiLokalUntukTest().whenComplete(() => selesai = true),
        throwsA(same(galat)),
      );
      await pumpEventQueue();
      expect(notif.dipanggil, 1);
      expect(selesai, isFalse, reason: 'cancel belum selesai');

      gerbang.complete(const Right(null));
      await hasil;
      expect(dashboard.dipanggil, 1);
    },
  );

  test(
    'T14A.39 · cancel melempar sinkron: invalidate tetap jalan, Future gagal dengan galat itu',
    () async {
      final galat = StateError('cancel gagal');
      notif.perilaku = () => throw galat;
      await expectLater(akhiriSesiLokalUntukTest(), throwsA(same(galat)));
      expect(dashboard.dipanggil, 1);
      expect(notif.dipanggil, 1);
    },
  );

  test('akhir sesi lokal mengosongkan widget layar utama; gagal → langkah '
      'lain tetap jalan', () async {
    await akhiriSesiLokalUntukTest();
    expect(widget.dikosongkan, 3);
    widget.gagal = true;
    await akhiriSesiLokalUntukTest();
    expect(notif.dipanggil, 2);
    expect(dashboard.dipanggil, 2);
  });

  // Kunci TEKS, bukan perilaku: `_initAuth`/`_registerCore` privat dan butuh
  // seluruh DI. Preseden: test/core/l10n/split_share_l10n_test.dart.
  test('T14A.40 · wiring: dua pemanggil memakai fungsi yang sama', () {
    final sumber = File(
      'lib/core/di/injection_container.dart',
    ).readAsStringSync();
    int hitung(String pola) => RegExp(pola).allMatches(sumber).length;
    expect(hitung(r'onSessionEnded:\s*_akhiriSesiLokal\b'), 1);
    expect(hitung(r'onForeignDataCleared:\s*_akhiriSesiLokal\b'), 1);
    expect(hitung(r'dataOwner:\s*sl\(\)'), 1);
  });
}
