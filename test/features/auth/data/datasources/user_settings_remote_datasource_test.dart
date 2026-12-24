import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/auth/data/datasources/user_settings_remote_datasource.dart';

import '../../../../helpers/firestore_doc_mock.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  test('fetchUserSettings membaca dari server, bukan cache', () async {
    final auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    final m = dokumenTunggal(cuplikan({'onboardingCompleted': true}));

    final hasil = await UserSettingsRemoteDatasourceImpl(
      auth: auth,
      firestore: m.firestore,
    ).fetchUserSettings();

    expect(hasil!.onboardingCompleted, isTrue);
    final opsi =
        verify(() => m.doc.get(captureAny())).captured.single as GetOptions?;
    expect(opsi?.source, Source.server);
  });
}
