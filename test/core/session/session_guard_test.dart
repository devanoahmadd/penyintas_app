import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  late AppDatabase db;
  late _Auth auth;
  late _User user;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = _Auth();
    user = _User();
    when(() => user.uid).thenReturn('u1');
  });
  tearDown(() => db.close());

  test('T10.1 · capture: null saat belum login; uid + epoch saat login', () {
    when(() => auth.currentUser).thenReturn(null);
    expect(SessionGuard(db: db, auth: auth).capture(), isNull);
    when(() => auth.currentUser).thenReturn(user);
    expect(
      SessionGuard(db: db, auth: auth).capture(),
      const SessionToken('u1', 0),
    );
  });

  test('T10.2 · uid SAMA tapi epoch naik → bukan sesi yang sama (K4)', () {
    when(() => auth.currentUser).thenReturn(user);
    final g = SessionGuard(db: db, auth: auth);
    final t = g.capture()!;
    expect(g.isCurrent(t), isTrue);
    db.sessionEpoch++;
    expect(g.isCurrent(t), isFalse);
    expect(() => g.ensureCurrent(t), throwsA(isA<SessionChangedException>()));
  });

  test(
    'T10.3 · clearAllLocalData menaikkan epoch SINKRON, sebelum sapuan dimulai',
    () async {
      final sebelum = db.sessionEpoch;
      final sapuan = db.clearAllLocalData(); // belum di-await
      expect(db.sessionEpoch, sebelum + 1);
      await sapuan;
    },
  );

  test(
    'T14A.10 · segel: tertutup SINKRON di baris pertama sapuan; capture null sampai dibuka',
    () async {
      when(() => auth.currentUser).thenReturn(user);
      final g = SessionGuard(db: db, auth: auth);
      final lama = g.capture()!;
      final sapuan = db.clearAllLocalData(); // belum di-await
      expect(db.sessionSealed, isTrue);
      expect(g.capture(), isNull);
      await sapuan;
      expect(g.capture(), isNull);
      db.openSessionSeal();
      expect(g.capture(), SessionToken('u1', lama.epoch + 1));
      expect(g.isCurrent(lama), isFalse); // token lama tetap ditolak epoch
    },
  );
}
