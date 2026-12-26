import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';

void main() {
  late int epoch;
  late SentPaths s;
  setUp(() {
    epoch = 0;
    s = SentPaths(sessionEpoch: () => epoch);
  });

  test('since: hanya yang tercatat sesudah mark', () {
    s.record('users/u1/goals/a');
    final m = s.mark;
    s.record('users/u1/goals/b');
    expect(s.since(m), {'users/u1/goals/b'});
  });

  test('path yang sama terkirim lagi sesudah mark → ikut', () {
    s.record('users/u1/goals/a');
    final m = s.mark;
    s.record('users/u1/goals/a');
    expect(s.since(m), {'users/u1/goals/a'});
  });

  test('epoch berganti → catatan lama hilang', () {
    s.record('users/u1/goals/a');
    epoch++;
    expect(s.since(0), isEmpty);
  });

  test('mark diambil sebelum epoch berganti → path akun baru tetap '
      'tercatat', () {
    s.record('users/u1/goals/a');
    final m = s.mark;
    epoch++;
    s.record('users/u2/goals/b');
    expect(s.since(m), {'users/u2/goals/b'});
    expect(s.since(0), {'users/u2/goals/b'});
  });
}
