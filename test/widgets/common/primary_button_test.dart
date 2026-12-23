import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/widgets/common/primary_button.dart';

Widget _app(Widget body, {double scale = 1.0}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: body),
);

void _layar(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _panjang = 'Catat bagianku sebagai pengeluaran bulan ini';

void main() {
  group('PrimaryButton', () {
    testWidgets('label pendek: tinggi tepat 48 di parent longgar (Center)', (
      tester,
    ) async {
      _layar(tester, 320, 568);
      await tester.pumpWidget(
        _app(
          Center(
            child: PrimaryButton(label: 'Simpan', onPressed: () {}),
          ),
        ),
      );
      expect(tester.getSize(find.byType(PrimaryButton)).height, 48);
      expect(tester.takeException(), isNull);
    });

    testWidgets('label pendek: tinggi tepat 48 di Column dalam Scaffold', (
      tester,
    ) async {
      _layar(tester, 320, 568);
      await tester.pumpWidget(
        _app(
          Column(
            children: [PrimaryButton(label: 'Simpan', onPressed: () {})],
          ),
        ),
      );
      expect(tester.getSize(find.byType(PrimaryButton)).height, 48);
    });

    testWidgets('label pendek: teks berada di tengah vertikal', (tester) async {
      _layar(tester, 320, 568);
      await tester.pumpWidget(
        _app(
          Center(
            child: PrimaryButton(label: 'Simpan', onPressed: () {}),
          ),
        ),
      );
      final tombol = tester.getCenter(find.byType(PrimaryButton));
      final teks = tester.getCenter(find.text('Simpan'));
      expect(teks.dy, closeTo(tombol.dy, 0.5));
    });

    for (final skala in [1.0, 2.0]) {
      testWidgets('label panjang skala $skala: tidak overflow, tinggi >= 48', (
        tester,
      ) async {
        _layar(tester, 320, 568);
        await tester.pumpWidget(
          _app(
            Center(
              child: PrimaryButton(label: _panjang, onPressed: () {}),
            ),
            scale: skala,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(PrimaryButton)).height,
          greaterThanOrEqualTo(48),
        );
      });
    }

    testWidgets('skala 2,0: tombol tumbuh melebihi 48 dan membungkus', (
      tester,
    ) async {
      _layar(tester, 320, 568);
      await tester.pumpWidget(
        _app(
          Center(
            child: PrimaryButton(label: _panjang, onPressed: () {}),
          ),
          scale: 2.0,
        ),
      );
      expect(
        tester.getSize(find.byType(PrimaryButton)).height,
        greaterThan(48),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('di dalam Row dengan Expanded tidak patah', (tester) async {
      _layar(tester, 320, 568);
      await tester.pumpWidget(
        _app(
          Row(
            children: [
              Expanded(
                child: PrimaryButton(label: _panjang, onPressed: () {}),
              ),
            ],
          ),
          scale: 2.0,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('width eksplisit + ikon + isLoading tetap berfungsi', (
      tester,
    ) async {
      _layar(tester, 320, 568);
      await tester.pumpWidget(
        _app(
          Center(
            child: PrimaryButton(
              label: 'Simpan',
              width: 200,
              icon: const Icon(Icons.add),
              isLoading: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getSize(find.byType(PrimaryButton)), const Size(200, 48));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });
}
