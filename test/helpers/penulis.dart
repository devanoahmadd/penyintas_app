import 'package:firebase_auth/firebase_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';

class AuthTiruan extends Mock implements FirebaseAuth {}

class UserTiruan extends Mock implements User {}

/// `FirebaseAuth` dengan [uid] sedang login; `null` = tidak login.
AuthTiruan authDengan(String? uid) {
  final auth = AuthTiruan();
  if (uid == null) {
    when(() => auth.currentUser).thenReturn(null);
    return auth;
  }
  final user = UserTiruan();
  when(() => user.uid).thenReturn(uid);
  when(() => auth.currentUser).thenReturn(user);
  return auth;
}

/// [OutboxWriter] di atas Drift sungguhan. Galatnya tidak dikirim ke mana pun
/// kecuali [recordError] diisi.
OutboxWriter penulis(
  AppDatabase db,
  FirebaseAuth auth, {
  Future<void> Function()? requestFlush,
  void Function(Object, StackTrace)? recordError,
}) => OutboxWriter(
  db: db,
  session: SessionGuard(db: db, auth: auth),
  requestFlush: requestFlush ?? () async {},
  recordError: recordError ?? (_, _) {},
);
