import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Font yang DIBUNDEL untuk gambar share P1 (A3 §5.2). google_fonts memakai
/// aset ini untuk SETIAP pemanggil weight tersebut (C7) dan TIDAK memeriksa
/// hash aset — integritas dikunci `bundled_fonts_test.dart`.
const kBundledFontFiles = <String, ({String sha256, int bytes})>{
  'PlusJakartaSans-SemiBold.ttf': (
    sha256: '8590ab94f96850ab246d5795a9ba442e42f64036673bc329573dfe93efbc7c87',
    bytes: 63388,
  ),
  'PlusJakartaSans-Bold.ttf': (
    sha256: '5b6d946cf820c9851ff7b4776425ee43f5cf405c6f891a4a7fcb4a74d5e32d52',
    bytes: 63312,
  ),
  'InterTight-Regular.ttf': (
    sha256: 'b5870f2b8371ba9960dc77dfa37e120bad10ebc1df99c7c599a45cec88878030',
    bytes: 298236,
  ),
  'JetBrainsMono-Medium.ttf': (
    sha256: 'ba10286722bd7dc2274b817575046e39ee816d6ba1e2ace48e22bcd068576941',
    bytes: 112180,
  ),
  'JetBrainsMono-SemiBold.ttf': (
    sha256: 'f833596d98e0e021dd43d993254658d0f32318f82f08afee0fc2e41c16ce9571',
    bytes: 112136,
  ),
  'JetBrainsMono-Bold.ttf': (
    sha256: 'b43a7dfebfb8816fb3859f6a7932824f594e115538ccd3f1ebc0ffc231b0acab',
    bytes: 112068,
  ),
};

const _lisensi = <String, String>{
  'Plus Jakarta Sans': 'assets/google_fonts/PlusJakartaSans-OFL.txt',
  'Inter Tight': 'assets/google_fonts/InterTight-OFL.txt',
  'JetBrains Mono': 'assets/google_fonts/JetBrainsMono-OFL.txt',
};

/// OFL wajib ikut bersama font yang didistribusikan di dalam APK.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: keluarga, value: path) in _lisensi.entries) {
      yield LicenseEntryWithLineBreaks([
        keluarga,
      ], await rootBundle.loadString(path));
    }
  });
}
