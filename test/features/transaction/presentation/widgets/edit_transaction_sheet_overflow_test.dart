import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/edit_transaction_sheet.dart';

import '../../../split/presentation/split_test_app.dart';

class _Update extends Mock implements UpdateTransactionUseCase {}

final _tx = TransactionEntity(
  id: 'tx-1',
  amount: 30000,
  category: 'food',
  type: TransactionType.expense,
  date: DateTime(2026, 9, 24, 12),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
);

void main() {
  late AppLocalizations l10n;

  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
  });

  /// Sheet edit dengan bloc sungguhan; numpad otomatis terbuka (post-frame)
  /// bila tak dikunci. Dibuka lewat showModalBottomSheet seperti di aplikasi.
  Future<EditTransactionBloc> pasang(
    WidgetTester tester, {
    required double lebar,
    required double tinggi,
    required double skala,
    String? splitLockTitle,
  }) async {
    layarSempit(tester, lebar: lebar, tinggi: tinggi);
    tester.platformDispatcher.textScaleFactorTestValue = skala;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final bloc = EditTransactionBloc(
      updateTransaction: _Update(),
      initial: _tx,
    );
    addTearDown(bloc.close);
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: Scaffold(
          body: BlocProvider<EditTransactionBloc>.value(
            value: bloc,
            child: EditTransactionSheet(splitLockTitle: splitLockTitle),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return bloc;
  }

  const layar = <(double, double)>[(320, 568), (800, 600)];

  for (final (w, h) in layar) {
    for (final skala in [1.0, 2.0]) {
      testWidgets('numpad edit $w x $h skala $skala: tanpa overflow', (
        tester,
      ) async {
        await pasang(tester, lebar: w, tinggi: h, skala: skala);
        // Numpad terbuka otomatis.
        expect(find.text(l10n.txDoneBtn), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Tombol Selesai tetap terjangkau (tidak terpotong di luar layar).
        final tombol = tester.getRect(find.text(l10n.txDoneBtn));
        expect(tombol.bottom, lessThanOrEqualTo(h));
      });
    }
  }

  testWidgets(
    'layar tinggi 400x1000: numpad tetap setinggi isinya (tak berubah)',
    (tester) async {
      await pasang(tester, lebar: 400, tinggi: 1000, skala: 1.0);
      expect(tester.takeException(), isNull);
      final numpad = find.ancestor(
        of: find.text(l10n.txDoneBtn),
        matching: find.byType(Container),
      );
      final tinggiNumpad = tester.getSize(numpad.last).height;
      // Isi alami ±360dp: jauh di bawah batas 9/16 layar (562) → tidak diregangkan.
      expect(tinggiNumpad, lessThan(420));
      expect(tinggiNumpad, greaterThan(300));
    },
  );

  for (final (w, h) in layar) {
    for (final skala in [1.0, 2.0]) {
      testWidgets('sheet edit terkunci $w x $h skala $skala: tanpa overflow', (
        tester,
      ) async {
        await pasang(
          tester,
          lebar: w,
          tinggi: h,
          skala: skala,
          splitLockTitle: 'Makan malam',
        );
        expect(find.text(l10n.txDoneBtn), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // #300 — label dua kata sempat terpotong jadi "PENGELUARAN …".
  for (final (w, h) in const [(427.0, 952.0), (320.0, 568.0)]) {
    for (final skala in [1.0, 2.0]) {
      testWidgets(
        'label kategori terpanjang $w x $h skala $skala: utuh, kata tak patah, '
        'di dalam kotaknya',
        (tester) async {
          await pasang(
            tester,
            lebar: w,
            tinggi: h,
            skala: skala,
            splitLockTitle: 'Makan malam',
          );
          final label = l10n.categoryFixed.toUpperCase();
          final teks = find.text(label);
          final paragraf = tester.renderObject<RenderParagraph>(teks);
          expect(paragraf.didExceedMaxLines, isFalse, reason: 'terpotong');

          var awal = 0;
          for (final kata in label.split(' ')) {
            final kotak = paragraf.getBoxesForSelection(
              TextSelection(baseOffset: awal, extentOffset: awal + kata.length),
            );
            expect(kotak, hasLength(1), reason: '"$kata" patah baris');
            awal += kata.length + 1;
          }

          final sel = tester.getRect(
            find
                .ancestor(of: teks, matching: find.byType(AnimatedContainer))
                .first,
          );
          final rect = tester.getRect(teks);
          expect(rect.left, greaterThanOrEqualTo(sel.left));
          expect(rect.right, lessThanOrEqualTo(sel.right));
          expect(rect.bottom, lessThanOrEqualTo(sel.bottom));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
