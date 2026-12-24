import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_theme.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_image_capture.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_image_preview_sheet.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_receipt_image.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_share_sheet.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';
import 'package:share_plus/share_plus.dart';

import '../split_test_fixtures.dart';
import 'split_test_app.dart';

const _sukses = ShareResult('uji', ShareResultStatus.success);
final _jamKirim = DateTime(2026, 12, 24, 6, 5, 12);
final _png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

/// Per item: N orang, satu item per orang, 10.000 masing-masing; Aku (Devano) bayar.
SplitRecord _perItem(int orang, {String judul = 'Warung'}) {
  final peserta = [
    const SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true),
    for (var i = 1; i < orang; i++)
      SplitParticipant(id: 'p$i', name: 'Teman $i', isMe: false, sharing: true),
  ];
  final total = 10000 * orang;
  return SplitRecord(
    header: SplitHeader(
      id: 's1',
      title: judul,
      dayKey: 20260924,
      mode: SplitMode.itemized,
      total: total,
      myShare: 10000,
      paidByMe: true,
      payloadState: SplitPayloadState.ok,
      isRecorded: false,
      createdAt: DateTime(2026, 9, 24),
      updatedAt: DateTime(2026, 9, 24),
    ),
    payload: SplitPayload(
      draft: SplitDraft(
        mode: SplitMode.itemized,
        participants: peserta,
        payerId: 'p0',
        items: [
          for (var i = 0; i < orang; i++)
            SplitItem(
              id: 'i$i',
              name: 'nasi goreng',
              amount: 10000,
              assignees: ['p$i'],
            ),
        ],
      ),
      result: SplitSnapshot(
        cv: 1,
        grandTotal: total,
        shares: {for (final p in peserta) p.id: 10000},
        meName: 'Devano',
      ),
    ),
  );
}

SplitRecord _rata2() {
  final m = splitRata(teman: const ['Raka']);
  return SplitRecord(
    header: m.toHeader(isRecorded: false),
    payload: (m.decodePayload() as SplitDecodeOk).payload,
  );
}

class Rekam {
  final dibagikan = <String>[];
  final adaSaatShare = <bool>[];
  var tangkapan = 0;
  late Directory tmp;
}

/// Rantai future dari zona fake (tap tombol) ikut maju: real event loop jalan sebentar, lalu microtask fake di-flush.
Future<void> tuntaskan(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

Future<Rekam> bukaPratinjau(
  WidgetTester tester,
  AppLocalizations l10n,
  SplitRecord r, {
  Future<void> Function()? prepare,
  Future<Uint8List> Function(GlobalKey key)? capture,
  Future<ShareResult> Function(XFile f, Rect? origin)? share,
  void Function()? onShared,
  bool dark = false,
}) async {
  final rekam = Rekam();
  await tester.runAsync(
    () async =>
        rekam.tmp = await Directory.systemTemp.createTemp('split_share_test'),
  );
  addTearDown(() => rekam.tmp.deleteSync(recursive: true));
  final deps = SplitImageDeps(
    prepare: prepare ?? prepareSplitImageAssets,
    capture: (k) {
      rekam.tangkapan++;
      return (capture ?? captureSplitReceipt)(k);
    },
    tempDir: () async => rekam.tmp,
    now: () => _jamKirim,
    share:
        share ??
        (f, _) async {
          rekam.dibagikan.add(f.path);
          rekam.adaSaatShare.add(File(f.path).existsSync());
          return _sukses;
        },
  );
  await tester.pumpWidget(
    const SizedBox(),
  ); // buang app + rute modal sebelumnya
  await tester.pumpWidget(
    splitTestApp(
      l10n: l10n,
      dark: dark,
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showSplitImagePreview(
              c,
              record: r,
              deps: deps,
              onShared: onShared,
            ),
            child: const Text('pratinjau'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('pratinjau'));
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  ); // prepare: font + SVG
  await tester.pumpAndSettle();
  return rekam;
}

GlobalKey _kunciBoundary(WidgetTester t) =>
    t
            .widget<RepaintBoundary>(
              find
                  .ancestor(
                    of: find.byType(SplitReceiptImage),
                    matching: find.byType(RepaintBoundary),
                  )
                  .first,
            )
            .key!
        as GlobalKey;

/// PNG lewat fungsi capture PRODUKSI, lalu dekode ke RGBA.
Future<(ui.Image, ByteData)> tangkap(WidgetTester tester) async {
  late ui.Image img;
  late ByteData rgba;
  final kunci = _kunciBoundary(tester);
  await tester.runAsync(() async {
    final png = await captureSplitReceipt(kunci);
    img = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
    rgba = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  });
  return (img, rgba);
}

/// AppTheme memanggil weight google_fonts NON-bundel (PJS 800, Inter Tight
/// 600); di test unduhannya gagal (HTTP 400) sebagai galat async TAK tertangani
/// (`loadingFuture.then` tanpa penanganan di google_fonts) begitu loop nyata
/// berjalan (runAsync) — persis skenario P19. Badan test dijalankan di zona
/// yang HANYA membuang galat unduh itu; galat lain diteruskan ke binding.
bool _galatFont(Object e) {
  final t = e.toString();
  return t.contains('fonts.gstatic.com') || t.contains('allowRuntimeFetching');
}

void ujiW(String nama, Future<void> Function(WidgetTester) badan) {
  testWidgets(nama, (tester) async {
    await runZoned(
      () => badan(tester),
      zoneSpecification: ZoneSpecification(
        handleUncaughtError: (self, parent, zone, error, stack) {
          if (!_galatFont(error)) {
            parent.handleUncaughtError(zone, error, stack);
          }
        },
      ),
    );
  });
}

class _HitungPopup extends NavigatorObserver {
  int popup = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) popup++;
  }
}

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
  });

  ujiW(
    'T29.1b · prepare mengisi cache SVG logo (precache: tanpa ini logo belum siap saat capture)',
    (tester) async {
      svg.cache.clear();
      await tester.runAsync(prepareSplitImageAssets);
      var sudahAda = true;
      svg.cache.putIfAbsent(
        const SvgAssetLoader('assets/images/logo-m7.svg').cacheKey(null),
        () {
          sudahAda = false;
          return Future.value(ByteData(0));
        },
      );
      expect(sudahAda, isTrue);
    },
  );

  ujiW(
    'T29.1 · logo NON-KOSONG di PNG: piksel hijau dominan di kotak logo > 40',
    (tester) async {
      await bukaPratinjau(tester, l10n, _perItem(3));
      final (img, rgba) = await tangkap(tester);
      final struk = tester.getRect(find.byType(SplitReceiptImage));
      final logo = tester.getRect(find.byType(SvgPicture));
      final skala = img.width / struk.width;
      var hijau = 0;
      for (
        var y = ((logo.top - struk.top) * skala).floor();
        y < ((logo.bottom - struk.top) * skala).ceil();
        y++
      ) {
        for (
          var x = ((logo.left - struk.left) * skala).floor();
          x < ((logo.right - struk.left) * skala).ceil();
          x++
        ) {
          final i = (y * img.width + x) * 4;
          final r = rgba.getUint8(i),
              g = rgba.getUint8(i + 1),
              b = rgba.getUint8(i + 2);
          if (g > r + 40 && g > b + 20) hijau++;
        }
      }
      expect(
        hijau,
        greaterThan(40),
        reason: 'logo M7 #0F7A3E harus tergambar di PNG',
      );
    },
  );

  ujiW(
    'T29.2 · prepare gagal → "Gambar belum bisa dibuat. Coba kirim teks."; Kirim nonaktif; share tak dipanggil',
    (tester) async {
      final rekam = await bukaPratinjau(
        tester,
        l10n,
        _perItem(3),
        prepare: () async => throw Exception('aset'),
      );
      expect(find.text(l10n.splitImageFailed), findsOneWidget);
      expect(
        find.byType(SplitReceiptImage),
        findsNothing,
      ); // tak pernah menggambar struk berfont cadangan
      expect(
        tester.widget<PrimaryButton>(find.byType(PrimaryButton)).isEnabled,
        isFalse,
      );
      await tester.tap(find.byType(PrimaryButton), warnIfMissed: false);
      await tuntaskan(tester);
      expect([rekam.tangkapan, rekam.dibagikan.length], [0, 0]);
    },
  );

  ujiW(
    'T29.3 · struk HANYA memakai enam keluarga font bundel (tak ada weight yang butuh jaringan)',
    (tester) async {
      await bukaPratinjau(tester, l10n, _perItem(3));
      final bundel = {
        GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600).fontFamily,
        GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700).fontFamily,
        GoogleFonts.interTight(fontWeight: FontWeight.w400).fontFamily,
        GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w500).fontFamily,
        GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600).fontFamily,
        GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700).fontFamily,
      };
      final teks = tester.widgetList<Text>(
        find.descendant(
          of: find.byType(SplitReceiptImage),
          matching: find.byType(Text),
        ),
      );
      expect(teks, isNotEmpty);
      for (final t in teks) {
        expect(
          bundel,
          contains(t.style?.fontFamily),
          reason: '"${t.data}" memakai ${t.style?.fontFamily}',
        );
      }
    },
  );

  ujiW('T29.4 · layar 320dp (FittedBox mengecil) → lebar PNG tetap 1080', (
    tester,
  ) async {
    layarSempit(tester, lebar: 320);
    await bukaPratinjau(tester, l10n, _perItem(3));
    // `getSize` = ukuran layout (selalu 360); lebar TERLIHAT lewat transform FittedBox.
    final f = find.byType(SplitReceiptImage);
    expect(
      tester.getBottomRight(f).dx - tester.getTopLeft(f).dx,
      lessThan(360),
    ); // tampilan memang mengecil
    final (img, _) = await tangkap(tester);
    expect(img.width, 1080);
  });

  ujiW(
    'T29.5 · konten lebih tinggi dari layar (di-scroll) → PNG memuat SELURUH tinggi',
    (tester) async {
      layarSempit(tester, lebar: 360, tinggi: 480);
      await bukaPratinjau(tester, l10n, _perItem(20));
      final struk = tester.getRect(find.byType(SplitReceiptImage));
      expect(struk.height, greaterThan(480)); // memang lebih tinggi dari layar
      final (img, _) = await tangkap(tester);
      expect(img.width, 1080);
      expect(img.height / img.width, closeTo(struk.height / struk.width, 0.01));
    },
  );

  ujiW('T29.6 · textScaler 2.0 di app → ukuran PNG identik dengan 1.0', (
    tester,
  ) async {
    await bukaPratinjau(tester, l10n, _perItem(3));
    final (a, _) = await tangkap(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await bukaPratinjau(tester, l10n, _perItem(3));
    final (b, _) = await tangkap(tester);
    expect((b.width, b.height), (a.width, a.height));
  });

  ujiW(
    'T29.7 · berkas penyintas-split-{tanggal split}-{jam kirim}.png di temp, tanpa judul; ada saat share, terhapus sesudahnya',
    (tester) async {
      final rekam = await bukaPratinjau(
        tester,
        l10n,
        _perItem(3, judul: 'Raka Sinta'),
        capture: (_) async => _png,
      );
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tuntaskan(tester);
      final path = rekam.dibagikan.single;
      expect(path, '${rekam.tmp.path}/penyintas-split-2026-09-24-060512.png');
      expect(path, isNot(contains('Raka')));
      expect(rekam.adaSaatShare.single, isTrue);
      expect(File(path).existsSync(), isFalse);
    },
  );

  ujiW('T29.7b · share melempar → berkas tetap terhapus, tanpa SnackBar', (
    tester,
  ) async {
    late String path;
    final rekam = await bukaPratinjau(
      tester,
      l10n,
      _perItem(3),
      capture: (_) async => _png,
      share: (f, _) async {
        path = f.path;
        throw Exception('batal');
      },
    );
    await tester.tap(find.text(l10n.splitPreviewSend));
    await tuntaskan(tester);
    expect(File(path).existsSync(), isFalse);
    expect(find.byType(SnackBar), findsNothing);
    expect(rekam.tmp.listSync(), isEmpty);
  });

  for (final status in ShareResultStatus.values) {
    final batal = status == ShareResultStatus.dismissed;
    ujiW(
      'M11 · share gambar ${status.name} → ${batal ? "onShared tidak, pratinjau tetap terbuka" : "onShared sekali, pratinjau tertutup"}; berkas terhapus',
      (tester) async {
        var dicatat = 0;
        final rekam = await bukaPratinjau(
          tester,
          l10n,
          _perItem(3),
          capture: (_) async => _png,
          share: (_, _) async => ShareResult('uji', status),
          onShared: () => dicatat++,
        );
        await tester.tap(find.text(l10n.splitPreviewSend));
        await tuntaskan(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(dicatat, batal ? 0 : 1);
        expect(
          find.text(l10n.splitPreviewTitle),
          batal ? findsOneWidget : findsNothing,
        );
        expect(rekam.tmp.listSync(), isEmpty);
        if (!batal) return;
        // Tombol pulih, tanpa pesan gagal.
        final tombol = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
        expect([tombol.isEnabled, tombol.isLoading], [true, false]);
        expect(find.text(l10n.splitImageFailed), findsNothing);
      },
    );
  }

  ujiW(
    'T29.8 · tap ganda Kirim → SATU capture & SATU share (penanda sending)',
    (tester) async {
      final tahan = Completer<ShareResult>();
      // Capture DITAHAN: ketukan kedua jatuh saat capture masih berjalan —
      // penanda yang baru dipasang sesudah await capture tak akan menahannya.
      final tahanCapture = Completer<Uint8List>();
      var share = 0;
      final rekam = await bukaPratinjau(
        tester,
        l10n,
        _perItem(3),
        capture: (_) => tahanCapture.future,
        share: (_, _) {
          share++;
          return tahan.future;
        },
      );
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tester.tap(
        find.text(l10n.splitPreviewSend),
        warnIfMissed: false,
      ); // sebelum rebuild apa pun
      await tuntaskan(tester);
      tahanCapture.complete(_png);
      await tuntaskan(tester);
      tahan.complete(_sukses);
      await tuntaskan(tester);
      expect([rekam.tangkapan, share], [1, 1]);
    },
  );

  ujiW(
    'T29.9 · tingkat compact/minimal → keterangan "Rincian menu lengkap ada di teks."; full → tidak',
    (tester) async {
      await bukaPratinjau(tester, l10n, _perItem(9));
      expect(find.text(l10n.splitPreviewCompactNote), findsOneWidget);
      await bukaPratinjau(tester, l10n, _perItem(3));
      expect(find.text(l10n.splitPreviewCompactNote), findsNothing);
      await bukaPratinjau(tester, l10n, _rata2());
      expect(find.text(l10n.splitPreviewCompactNote), findsOneWidget);
    },
  );

  ujiW(
    'T29.10 · sheet Bagikan: "Kirim gambar" membuka pratinjau; sukses → onShared(image)',
    (tester) async {
      final catat = <SplitShareFormat>[];
      late Directory tmp;
      await tester.runAsync(
        () async =>
            tmp = await Directory.systemTemp.createTemp('split_share_test'),
      );
      addTearDown(() => tmp.deleteSync(recursive: true));
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showSplitShareSheet(
                  c,
                  record: _perItem(3),
                  onShared: catat.add,
                  imageDeps: SplitImageDeps(
                    prepare: () async {},
                    capture: (_) async => _png,
                    tempDir: () async => tmp,
                    share: (_, _) async => _sukses,
                    now: () => _jamKirim,
                  ),
                ),
                child: const Text('bagikan'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('bagikan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.splitShareSendImage));
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitPreviewTitle), findsOneWidget);
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tuntaskan(tester);
      expect(catat, [SplitShareFormat.image]);
      await tester.pumpAndSettle(); // animasi tutup sheet
      expect(
        find.text(l10n.splitPreviewTitle),
        findsNothing,
      ); // sheet tertutup setelah sukses
    },
  );

  ujiW(
    'T29.16 · dua ketukan "Kirim gambar" tanpa pump → SATU pratinjau (prepare sekali)',
    (tester) async {
      var prepare = 0;
      late Directory tmp;
      await tester.runAsync(
        () async =>
            tmp = await Directory.systemTemp.createTemp('split_share_test'),
      );
      addTearDown(() => tmp.deleteSync(recursive: true));
      final pengamat = _HitungPopup();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: l10n.locale,
          supportedLocales: const [Locale('id'), Locale('en')],
          localizationsDelegates: [
            SplitTestL10n(l10n),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          navigatorObservers: [pengamat],
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showSplitShareSheet(
                  c,
                  record: _perItem(3),
                  imageDeps: SplitImageDeps(
                    prepare: () async => prepare++,
                    capture: (_) async => _png,
                    tempDir: () async => tmp,
                    share: (_, _) async => _sukses,
                    now: () => _jamKirim,
                  ),
                ),
                child: const Text('bagikan'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('bagikan'));
      await tester.pumpAndSettle();
      final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, l10n.splitShareSendImage),
      );
      tile.onTap!();
      tile.onTap!(); // ModalRoute menolak pointer saat menutup — panggil langsung
      await tester.pumpAndSettle();
      expect(prepare, 1);
      // Sheet Bagikan + TEPAT SATU pratinjau didorong (tanpa penjaga: dua).
      expect(pengamat.popup, 2);
      expect(find.text(l10n.splitPreviewTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  ujiW(
    'T29.17 · sheet ditutup di tengah pengiriman → berkas tetap dihapus, tanpa galat, rute lain utuh',
    (tester) async {
      final tahan = Completer<ShareResult>();
      final rekam = await bukaPratinjau(
        tester,
        l10n,
        _perItem(3),
        capture: (_) async => _png,
        share: (f, _) {
          return tahan.future;
        },
      );
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tuntaskan(tester);
      expect(
        rekam.tmp.listSync(),
        hasLength(1),
      ); // berkas ada selama share berjalan
      await tester.tapAt(const Offset(5, 5)); // barrier → sheet ditutup
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(l10n.splitPreviewTitle), findsNothing);
      tahan.complete(_sukses);
      await tuntaskan(tester);
      expect(rekam.tmp.listSync(), isEmpty);
      expect(tester.takeException(), isNull);
      expect(
        find.text('pratinjau'),
        findsOneWidget,
      ); // halaman di bawah tidak ikut ter-pop
    },
  );

  ujiW(
    'T29.19 · galat capture → pesan DI DALAM sheet (bukan SnackBar), tombol & pratinjau tetap; percobaan sukses menghapusnya',
    (tester) async {
      var panggilan = 0;
      final rekam = await bukaPratinjau(
        tester,
        l10n,
        _perItem(3),
        capture: (_) async {
          if (++panggilan == 1) throw StateError('gagal');
          return _png;
        },
      );
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tuntaskan(tester);
      final pesan = find.descendant(
        of: find.byType(SplitImagePreviewSheet),
        matching: find.text(l10n.splitImageFailed),
      );
      expect(pesan, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(SplitReceiptImage), findsOneWidget);
      expect(
        tester.widget<PrimaryButton>(find.byType(PrimaryButton)).isEnabled,
        isTrue,
      );
      // tepat di atas tombol Kirim
      expect(
        tester.getBottomLeft(pesan).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(PrimaryButton)).dy),
      );
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tester.pump();
      expect(pesan, findsNothing); // hilang begitu Kirim ditekan lagi
      await tuntaskan(tester);
      expect(rekam.dibagikan, hasLength(1));
    },
  );

  ujiW(
    'T29.20 · sheet ditutup, share selesai saat animasi tutup masih jalan → halaman di bawahnya TIDAK ikut tertutup',
    (tester) async {
      final tahan = Completer<ShareResult>();
      late Directory tmp;
      await tester.runAsync(
        () async =>
            tmp = await Directory.systemTemp.createTemp('split_share_test'),
      );
      addTearDown(() => tmp.deleteSync(recursive: true));
      final deps = SplitImageDeps(
        prepare: () async {},
        capture: (_) async => _png,
        tempDir: () async => tmp,
        share: (_, _) => tahan.future,
        now: () => _jamKirim,
      );
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.of(c).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: Builder(
                      builder: (c2) => TextButton(
                        onPressed: () => showSplitImagePreview(
                          c2,
                          record: _perItem(3),
                          deps: deps,
                        ),
                        child: const Text('detail'),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('beranda'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('beranda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('detail'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.splitPreviewSend));
      await tuntaskan(tester);
      await tester.tapAt(const Offset(5, 5)); // tutup sheet
      await tester.pump(
        const Duration(milliseconds: 50),
      ); // animasi masih jalan
      tahan.complete(_sukses);
      await tuntaskan(tester);
      await tester.pumpAndSettle();
      expect(find.text('detail'), findsOneWidget);
      expect(
        find.text('beranda'),
        findsNothing,
      ); // halaman detail utuh di atas beranda
      expect(tmp.listSync(), isEmpty);
    },
  );

  for (final gelap in [false, true]) {
    ujiW(
      'T29.18 · 320x568 skala 2,0 (${gelap ? 'gelap' : 'terang'}): tak meluber, Kirim terjangkau, kontras ≥ 4,5',
      (tester) async {
        layarSempit(tester, lebar: 320, tinggi: 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final bg = gelap ? AppColors.bgDark : AppColors.bgLight;
        final rekam = await bukaPratinjau(
          tester,
          l10n,
          _perItem(9),
          capture: (_) async => _png,
          dark: gelap,
        );
        expect(tester.takeException(), isNull);
        final kontras = <String, Color?>{
          l10n.splitPreviewTitle: tester
              .widget<Text>(find.text(l10n.splitPreviewTitle))
              .style
              ?.color,
          l10n.splitPreviewCompactNote: tester
              .widget<Text>(find.text(l10n.splitPreviewCompactNote))
              .style
              ?.color,
        };
        kontras.forEach((teks, warna) {
          expect(warna, isNotNull, reason: teks);
          expect(
            rasioKontras(warna!, bg),
            greaterThanOrEqualTo(4.5),
            reason: teks,
          );
        });
        final tombol = tester.getRect(find.byType(PrimaryButton));
        expect(tombol.top, greaterThanOrEqualTo(0));
        expect(tombol.bottom, lessThanOrEqualTo(568));
        await tester.tap(find.text(l10n.splitPreviewSend));
        await tuntaskan(tester);
        expect(rekam.dibagikan, hasLength(1));
      },
    );

    ujiW(
      'T29.18b · pesan gagal (${gelap ? 'gelap' : 'terang'}): kontras ≥ 4,5 dan tak meluber di 320x568 skala 2,0',
      (tester) async {
        layarSempit(tester, lebar: 320, tinggi: 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final bg = gelap ? AppColors.bgDark : AppColors.bgLight;
        await bukaPratinjau(
          tester,
          l10n,
          _perItem(3),
          prepare: () async => throw Exception('aset'),
          dark: gelap,
        );
        expect(tester.takeException(), isNull);
        final warna = tester
            .widget<Text>(find.text(l10n.splitImageFailed))
            .style
            ?.color;
        expect(warna, isNotNull);
        expect(rasioKontras(warna!, bg), greaterThanOrEqualTo(4.5));
      },
    );
  }

  ujiW('U6 · pratinjau: latar bgLight, gambar bergaris tepi DI LUAR boundary', (
    tester,
  ) async {
    await bukaPratinjau(tester, l10n, _perItem(3));
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
      AppColors.bgLight,
    );
    final bingkai = find.byKey(const ValueKey('split-preview-frame'));
    final hias =
        tester.widget<DecoratedBox>(bingkai).decoration as BoxDecoration;
    expect(hias.border, isNotNull);
    expect(
      find.descendant(of: bingkai, matching: find.byType(SplitReceiptImage)),
      findsOneWidget,
    );
    // Garis tak ikut terkirim: bingkai bukan keturunan struk/boundary capture.
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.byType(SplitReceiptImage),
              matching: find.byType(RepaintBoundary),
            )
            .first,
        matching: bingkai,
      ),
      findsNothing,
    );
  });
}
