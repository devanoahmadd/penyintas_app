import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

const _keluarga = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';

/// Kasus batas (C2, P15). Tiap kasus DISIMPAN lewat writer sungguhan — dokumen
/// kontrak = isi item antrean yang benar-benar akan dikirim ke Firestore.
List<(String nama, SplitSaveRequest req)> _kasus() {
  final teman = [
    for (var i = 1; i <= 19; i++)
      SplitParticipant(
        id: 'p$i',
        name: 'Teman${i.toString().padLeft(2, '0')}${'x' * 23}',
        isMe: false,
        sharing: true,
      ),
  ];
  const aku = SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true);
  final semua = [aku, ...teman];
  return [
    (
      'maksimum Per item: 20 orang, 100 item, total 10⁹, judul ASCII 60, meName 80',
      SplitSaveRequest(
        id: 'kontrak-1',
        title: 'J' * 60,
        dayKey: 20260924,
        displayName: 'M' * 80,
        draft: SplitDraft(
          mode: SplitMode.itemized,
          participants: semua,
          payerId: 'p0',
          items: [
            for (var i = 0; i < 100; i++)
              SplitItem(
                id: 'i$i',
                name: 'Item${i.toString().padLeft(3, '0')}${'y' * 33}',
                amount: 10000000,
                assignees: [semua[i % 20].id],
              ),
          ],
        ),
      ),
    ),
    (
      'judul emoji ZWJ tepat 240 byte',
      SplitSaveRequest(
        id: 'kontrak-2',
        title: _keluarga * 9 + 'a' * 15,
        dayKey: 20260924,
        displayName: 'Devano',
        draft: const SplitDraft(
          mode: SplitMode.equal,
          participants: [
            aku,
            SplitParticipant(
              id: 'p1',
              name: 'Raka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p0',
          equalTotal: 50000,
        ),
      ),
    ),
    (
      'judul zalgo tepat 240 byte',
      SplitSaveRequest(
        id: 'kontrak-3',
        title: 'a${'\u0301' * 119}b',
        dayKey: 20260924,
        displayName: 'Devano',
        draft: const SplitDraft(
          mode: SplitMode.equal,
          participants: [
            aku,
            SplitParticipant(
              id: 'p1',
              name: 'Raka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p0',
          equalTotal: 50000,
        ),
      ),
    ),
    (
      'Rata 20 orang, Aku menalangi, total 10⁹, meName null',
      SplitSaveRequest(
        id: 'kontrak-4',
        title: '',
        dayKey:
            20260924, // V20: writer menolak tanggal masa depan (plan: 21001231)
        displayName: null,
        draft: SplitDraft(
          mode: SplitMode.equal,
          participants: [aku.copyWith(sharing: false), ...teman],
          payerId: 'p0',
          equalTotal: 1000000000,
        ),
      ),
    ),
    (
      'Per item pajak + service + diskon',
      SplitSaveRequest(
        id: 'kontrak-5',
        title: 'Warung Bu Tini',
        dayKey: 20200101,
        displayName: 'Devano',
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [
            aku,
            SplitParticipant(
              id: 'p1',
              name: 'Raka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p0',
          items: [
            SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p0']),
            SplitItem(id: 'i2', name: 'mie', amount: 20000, assignees: ['p1']),
          ],
          taxBp: 1150,
          serviceBp: 500,
          discount: 10000,
        ),
      ),
    ),
    (
      'override aktif + persen di luar rentang (P13 → 0)',
      SplitSaveRequest(
        id: 'kontrak-6',
        title: 'Struk',
        dayKey: 20260924,
        displayName: 'Devano',
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [
            aku,
            SplitParticipant(
              id: 'p1',
              name: 'Raka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p0',
          items: [
            SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p0']),
            SplitItem(id: 'i2', name: 'mie', amount: 20000, assignees: ['p1']),
          ],
          taxBp: 9000,
          totalOverride: 61000,
        ),
      ),
    ),
  ];
}

void main() {
  test(
    'T15.1 · fixture kontrak klien ⊆ rules (C2): dihasilkan writer, diterima codec, cocok dengan berkas',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final auth = _Auth();
      final user = _User();
      when(() => user.uid).thenReturn('u1');
      when(() => auth.currentUser).thenReturn(user);
      final w = SplitLedgerWriter(
        db: db,
        session: SessionGuard(db: db, auth: auth),
        // UTC → epoch ms sama di mesin mana pun (golden stabil).
        clock: FixedClock(DateTime.utc(2026, 9, 24, 12, 30)),
        requestFlush: () async {},
      );
      final fixtures = <Map<String, Object?>>[];
      for (final (nama, req) in _kasus()) {
        final r = await w.commitSave(req);
        expect(
          r.isRight(),
          isTrue,
          reason: '$nama ${r.fold((l) => l.toString(), (_) => '')}',
        );
        final item =
            await (db.select(db.syncQueue)..where(
                  (q) => q.collectionPath.equals('users/u1/splits/${req.id}'),
                ))
                .getSingle();
        final data = jsonDecode(item.data) as Map<String, dynamic>;
        expect(
          SplitModel.fromFirestore(req.id, data)!.payloadState,
          SplitPayloadState.ok,
          reason: nama,
        );
        fixtures.add({'nama': nama, 'docId': req.id, 'data': data});
      }
      final json = '${const JsonEncoder.withIndent('  ').convert(fixtures)}\n';
      final berkas = File('firestore-tests/split_contract_fixtures.json');
      if (Platform.environment['UPDATE_SPLIT_FIXTURES'] == '1') {
        berkas.writeAsStringSync(json);
      }
      expect(
        berkas.readAsStringSync(),
        json,
        reason:
            'Fixture basi — jalankan: UPDATE_SPLIT_FIXTURES=1 flutter test <berkas ini>, lalu commit JSON-nya',
      );
    },
  );
}
