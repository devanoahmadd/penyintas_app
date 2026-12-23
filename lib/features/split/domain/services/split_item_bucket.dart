/// §8.2 — bucket, bukan jumlah persis.
String splitItemCountBucket(int n) => switch (n) {
  <= 0 => '0',
  <= 5 => '1-5',
  <= 15 => '6-15',
  _ => '16+',
};
