import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

import 'split_di_harness.dart';

void main() {
  test(
    'T17.3 · N1: SplitListBloc registerFactory (dua resolve = dua instance); repository tetap satu',
    () {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final g = siapkanGetIt(db);
      expect(identical(g<SplitListBloc>(), g<SplitListBloc>()), isFalse);
      expect(identical(g<SplitRepository>(), g<SplitRepository>()), isTrue);
    },
  );

  test('T18.16 · N1: SplitEditorBloc registerFactory', () {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final g = siapkanGetIt(db);
    expect(identical(g<SplitEditorBloc>(), g<SplitEditorBloc>()), isFalse);
  });

  test('T22.9 · N1: SplitDetailBloc registerFactory', () {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final g = siapkanGetIt(db);
    expect(identical(g<SplitDetailBloc>(), g<SplitDetailBloc>()), isFalse);
  });
}
