import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:penyintas_app/core/routing/app_router.dart';

void main() {
  test(
    'T21.1 · splitIdGuard: UUID v4 sah → null; selain itu → /split (E13 lapis 1)',
    () {
      expect(splitIdGuard('6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b'), isNull);
      expect(splitIdGuard('abc'), '/split');
      expect(splitIdGuard('new'), '/split');
      expect(splitIdGuard(null), '/split');
    },
  );

  test(
    'T21.2 · rute: new & :id/edit terpasang; :id/edit memakai splitIdRedirect (identitas)',
    () {
      final r = buildSplitRoute();
      final anak = r.routes.whereType<GoRoute>().toList();
      expect(anak.map((g) => g.path), containsAll(['new', ':id/edit']));
      expect(
        anak.indexWhere((g) => g.path == 'new'),
        lessThan(anak.indexWhere((g) => g.path.startsWith(':id'))),
      );
      expect(
        anak.firstWhere((g) => g.path == ':id/edit').redirect,
        same(splitIdRedirect),
      );
    },
  );

  test(
    'T23.11 · rute :id terpasang SETELAH :id/edit dan memakai splitIdRedirect',
    () {
      final anak = buildSplitRoute().routes.whereType<GoRoute>().toList();
      final iDetail = anak.indexWhere((g) => g.path == ':id');
      expect(
        iDetail,
        greaterThan(anak.indexWhere((g) => g.path == ':id/edit')),
      );
      expect(anak[iDetail].redirect, same(splitIdRedirect));
    },
  );
}
