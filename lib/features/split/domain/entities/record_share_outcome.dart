/// Hasil "Catat bagianku" (N4, S-A1). Bukan galat: `alreadyRecorded` =
/// idempoten (tap ganda / dua perangkat), `nothingToRecord` = penolakan
/// defensif (`myShare == 0` atau `payloadState ≠ ok`).
enum RecordShareOutcome { recorded, alreadyRecorded, nothingToRecord }
