import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/domain/entities/account_status.dart';

class PenentuHapusAkunTiruan extends Fake
    with ChangeNotifier
    implements AccountDeletionResolver {
  PenentuHapusAkunTiruan([this._wait = DeletionWait.none]);

  DeletionWait _wait;
  int diperiksa = 0;
  int dilepas = 0;
  bool hasilLepas = true;

  @override
  DeletionWait get wait => _wait;
  set wait(DeletionWait baru) {
    _wait = baru;
    notifyListeners();
  }

  @override
  bool get isWaiting => _wait != DeletionWait.none;

  @override
  Future<AccountStatus> check() async {
    diperiksa++;
    return AccountStatus.unknown;
  }

  @override
  Future<bool> release() async {
    dilepas++;
    return hasilLepas;
  }
}
