import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:penyintas_app/features/auth/presentation/pages/account_deletion_pending_page.dart';

import '../../../../helpers/penanda_hapus_akun_tiruan.dart';
import '../../../../helpers/penentu_hapus_akun_tiruan.dart';
import '../../../split/presentation/split_test_app.dart';

class _Repo extends Mock implements AuthRepository {}

void main() {
  late AppLocalizations id;
  late AppLocalizations en;
  late PenentuHapusAkunTiruan penentu;
  var diulang = 0;

  setUpAll(() async {
    id = await muatL10n();
    en = await muatL10n('en');
  });
  setUp(() {
    diulang = 0;
    penentu = PenentuHapusAkunTiruan(DeletionWait.checking);
  });

  Future<void> pasang(
    WidgetTester t, {
    DeletionWait? wait,
    AccountDeletionResolver? asli,
    AppLocalizations? l10n,
    bool dark = false,
  }) async {
    if (wait != null) penentu.wait = wait;
    await t.pumpWidget(
      splitTestApp(
        l10n: l10n ?? id,
        dark: dark,
        home: AccountDeletionPendingPage(
          resolver: asli ?? penentu,
          onRetryDelete: (_) async => diulang++,
        ),
      ),
    );
    await t.pump();
  }

  const cobaLagi = Key('deletion_pending_retry');
  const ulangi = Key('deletion_pending_redo');
  const kembali = Key('deletion_pending_release');

  Future<void> ketukKembali(WidgetTester t, String jawaban) async {
    await t.tap(find.byKey(kembali));
    await t.pumpAndSettle();
    expect(find.text(id.deletionPendingReleaseBody), findsOneWidget);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, jawaban),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('checking: indikator, tombol mati', (t) async {
    await pasang(t);
    expect(find.text('Memastikan akunmu terhapus…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.tap(find.byKey(cobaLagi), warnIfMissed: false);
    await t.pump();
    expect(penentu.diperiksa, 0);
  });

  testWidgets('unknown: "Coba lagi" memanggil check; tombol lain tidak '
      'ada', (t) async {
    await pasang(t, wait: DeletionWait.unknown);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await t.tap(find.byKey(cobaLagi));
    await t.pump();
    expect(penentu.diperiksa, 1);
    expect(find.byKey(ulangi), findsNothing);
    expect(find.byKey(kembali), findsNothing);
  });

  testWidgets('incomplete: "Ulangi hapus akun" membuka sheet', (t) async {
    await pasang(t, wait: DeletionWait.incomplete);
    expect(find.byKey(cobaLagi), findsNothing);
    await t.tap(find.byKey(ulangi));
    await t.pump();
    expect(diulang, 1);
  });

  testWidgets('incomplete: "Kembali ke app" → batal di dialog → release '
      'tidak dipanggil', (t) async {
    await pasang(t, wait: DeletionWait.incomplete);
    await ketukKembali(t, id.btnCancel);
    expect(penentu.dilepas, 0);
  });

  testWidgets('incomplete: "Kembali ke app" → setuju → release sekali', (
    t,
  ) async {
    await pasang(t, wait: DeletionWait.incomplete);
    await ketukKembali(t, id.deletionPendingRelease);
    expect(penentu.dilepas, 1);
    expect(find.text(id.deletionPendingReleaseFailed), findsNothing);
  });

  testWidgets('incomplete: release mengembalikan false → pesan tampil, '
      'halaman tetap', (t) async {
    penentu.hasilLepas = false;
    await pasang(t, wait: DeletionWait.incomplete);
    await ketukKembali(t, id.deletionPendingRelease);
    expect(
      find.text('Belum bisa kembali ke app. Coba lagi ya.'),
      findsOneWidget,
    );
    expect(find.byKey(kembali), findsOneWidget);
  });

  testWidgets('status berubah → tampilan mengikuti dan diumumkan', (t) async {
    final pegangan = t.ensureSemantics();
    await pasang(t);
    penentu.wait = DeletionWait.incomplete;
    await t.pump();
    final judul = find.semantics
        .byLabel(id.deletionPendingIncompleteTitle)
        .evaluate()
        .single;
    expect(judul, isSemantics(isLiveRegion: true, isHeader: true));
    pegangan.dispose();
  });

  testWidgets('pemeriksaan otomatis → tampilan tidak kembali ke '
      'indikator', (t) async {
    final repo = _Repo();
    final penanda = PenandaHapusAkunTiruan();
    await penanda.mark('a', DeletionStage.requested);
    when(repo.accountStatus).thenAnswer((_) async => AccountStatus.unknown);
    final asli = AccountDeletionResolver(
      marker: penanda,
      repository: repo,
      currentUid: () => 'a',
      uidChanges: const Stream.empty(),
      connectivityChanges: const Stream.empty(),
      protectLocalData: () async {},
      onReleased: (_) {},
    )..start();
    await pasang(t, asli: asli);
    await t.pump();
    expect(find.text(id.deletionPendingUnknownTitle), findsOneWidget);

    final tahan = Completer<AccountStatus>();
    when(repo.accountStatus).thenAnswer((_) => tahan.future);
    asli.onResumed();
    await t.pump();
    verify(repo.accountStatus).called(2);
    expect(find.text(id.deletionPendingUnknownTitle), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    tahan.complete(AccountStatus.unknown);
    await t.pump();
    await t.pumpWidget(const SizedBox());
    asli.dispose();
  });

  testWidgets('Back → halaman tetap', (t) async {
    await pasang(t, wait: DeletionWait.unknown);
    // `true` = ditangani; `false` berarti app ditutup.
    expect(await t.binding.handlePopRoute(), isTrue);
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(cobaLagi), findsOneWidget);
  });

  for (final bahasa in ['id', 'en']) {
    for (final wait in [
      DeletionWait.checking,
      DeletionWait.unknown,
      DeletionWait.incomplete,
    ]) {
      testWidgets('$bahasa ${wait.name}: teks 200% pada 320x568 tidak '
          'overflow', (t) async {
        layarSempit(t, tinggi: 568);
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await pasang(
          t,
          wait: wait,
          l10n: bahasa == 'id' ? id : en,
          dark: bahasa == 'en',
        );
        expect(t.takeException(), isNull);
        // Kunci yang hilang tampil sebagai nama kuncinya.
        expect(find.textContaining('deletion_pending'), findsNothing);
      });
    }
  }
}
