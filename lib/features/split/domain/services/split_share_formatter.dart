import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_strings.dart';

/// Satu baris orang di teks/PNG.
class SplitShareLine extends Equatable {
  const SplitShareLine({
    required this.name,
    required this.amount,
    required this.isPayer,
    this.items,
  });

  final String name;

  /// Sudah diformat `formatRupiah` (S-F3).
  final String amount;
  final bool isPayer;

  /// Per item saja: "ayam bakar, es teh (1/3)".
  final String? items;

  @override
  List<Object?> get props => [name, amount, isPayer, items];
}

/// Isi share terstruktur (R6). Teks (§5.1) DAN gambar P1 (§5.2) merender
/// objek yang SAMA — aturan isi keduanya identik secara konstruksi.
class SplitShareContent extends Equatable {
  const SplitShareContent({
    required this.title,
    required this.date,
    required this.mode,
    required this.people,
    required this.totalLine,
    required this.sharerCount,
    this.perPersonLine,
    this.namesLine,
    this.feesLine,
    this.paidByLine,
  });

  final String title;
  final String date;
  final SplitMode mode;

  /// Per item: semua penanggung (non-pembayar urut input, pembayar terakhir).
  /// Rata: HANYA penanggung yang nilainya ≠ mayoritas (L2).
  final List<SplitShareLine> people;

  /// Per item: "Total {nominal}". Rata: "Total {nominal} dibagi n orang".
  final String totalLine;

  /// Jumlah penanggung — penentu tingkat tata letak PNG (S-E2).
  final int sharerCount;
  final String? perPersonLine;
  final String? namesLine;
  final String? feesLine;
  final String? paidByLine;

  @override
  List<Object?> get props => [
    title,
    date,
    mode,
    people,
    totalLine,
    sharerCount,
    perPersonLine,
    namesLine,
    feesLine,
    paidByLine,
  ];
}

/// §5.1 — murni. SEMUA angka dari snapshot `result` (S-B6), tak pernah hitung
/// ulang. Nama "Aku" dari `result.meName` (fallback `splitMe`).
abstract final class SplitShareFormatter {
  static final _formatWa = RegExp(r'[*_~`]');
  static final _kutipanAwal = RegExp(r'^(?:\s*>)+\s*');

  /// Karakter format WhatsApp dihapus (bukan di-escape zero-width), dan `>`
  /// di AWAL dibuang — termasuk yang berulang atau dipisah spasi (`> > x`) —
  /// penanda kutipan WA bila jatuh di awal baris (V7).
  static String clean(String s) =>
      s.replaceAll(_formatWa, '').replaceFirst(_kutipanAwal, '');

  /// V18 — pola per locale: EN bulan-tanggal ("Thursday, Sep 24, 2026"),
  /// selaras dengan judul default EN "Split Sep 24"; ID "Kamis, 24 Sep 2026".
  static String dateLine(int dayKey, String localeTag) => DateFormat(
    localeTag == 'en' ? 'EEEE, MMM d, y' : 'EEEE, d MMM y',
    localeTag,
  ).format(localMidnightOf(dayKey));

  /// N5 — maks 2 desimal, nol belakang dibuang, pemisah menurut locale.
  static String percent(int bp, String localeTag) {
    final utuh = bp ~/ 100;
    final pecahan = bp % 100;
    if (pecahan == 0) return '$utuh';
    var f = pecahan.toString().padLeft(2, '0');
    if (f.endsWith('0')) f = f.substring(0, 1);
    return '$utuh${localeTag == 'id' ? ',' : '.'}$f';
  }

  static SplitShareContent content({
    required SplitRecord split,
    required SplitShareStrings s,
  }) {
    final h = split.header;
    final d = split.payload.draft;
    final r = split.payload.result;
    String nama(SplitParticipant p) {
      if (!p.isMe) {
        final bersih = clean(p.name);
        if (bersih.trim().isNotEmpty) return bersih;
        // #304 — data lama/hasil restore; nama mentah akan merusak format WA.
        final teman = d.participants.where((x) => !x.isMe).toList();
        return s.unnamedFriend(teman.indexWhere((x) => x.id == p.id) + 1);
      }
      // meName yang hanya berisi karakter format WA ("*_*") kosong sesudah
      // clean(): jatuh ke s.me, jangan sampai baris orang tanpa nama.
      final aku = clean(r.meName ?? s.me);
      return aku.trim().isEmpty ? s.me : aku;
    }

    final pembayar = d.participants.firstWhere((p) => p.id == d.payerId);
    final urut = [
      for (final p in d.participants)
        if (p.id != d.payerId) p,
      pembayar,
    ];
    final penanggung = [
      for (final p in urut)
        if (r.shares.containsKey(p.id)) p,
    ];
    final paidByLine = r.shares.containsKey(pembayar.id)
        ? null
        : s.paidBy(nama(pembayar));
    // V18 — judul kosong → "Patungan"/"Split", BUKAN judul default bertanggal:
    // tanggal sudah ada di baris yang sama. Riwayat/detail tetap memakai
    // splitDisplayTitle (S-D3).
    // Kosong dinilai SESUDAH clean(): judul "***" atau "~ _" juga jatuh ke default.
    final judulBersih = clean(h.title.trim()).trim();
    final judul = judulBersih.isEmpty ? s.untitledTitle : judulBersih;
    final tanggal = dateLine(h.dayKey, s.localeTag);

    if (d.mode == SplitMode.itemized) {
      return SplitShareContent(
        title: judul,
        date: tanggal,
        mode: d.mode,
        sharerCount: penanggung.length,
        people: [
          for (final p in penanggung)
            SplitShareLine(
              name: nama(p),
              amount: formatRupiah(r.shares[p.id]!),
              isPayer: p.id == pembayar.id,
              items: _itemsOf(d, p.id),
            ),
        ],
        totalLine: s.total(formatRupiah(r.grandTotal)),
        feesLine: _fees(d, s),
        paidByLine: paidByLine,
      );
    }

    final mayoritas = _majority([for (final p in penanggung) r.shares[p.id]!]);
    return SplitShareContent(
      title: judul,
      date: tanggal,
      mode: d.mode,
      sharerCount: penanggung.length,
      people: [
        for (final p in penanggung)
          if (r.shares[p.id] != mayoritas)
            SplitShareLine(
              name: nama(p),
              amount: formatRupiah(r.shares[p.id]!),
              isPayer: p.id == pembayar.id,
            ),
      ],
      totalLine: s.equalHeader(formatRupiah(r.grandTotal), penanggung.length),
      perPersonLine: s.perPerson(formatRupiah(mayoritas)),
      namesLine: [
        for (final p in penanggung)
          p.id == pembayar.id ? '${nama(p)} ${s.paidTag}' : nama(p),
      ].join(', '),
      paidByLine: paidByLine,
    );
  }

  static String format({
    required SplitRecord split,
    required SplitShareStrings s,
  }) {
    final c = content(split: split, s: s);
    String orang(SplitShareLine l) =>
        '${l.name}: ${l.amount}${l.isPayer ? ' ${s.paidTag}' : ''}';
    final out = <String>['${c.title} · ${c.date}', ''];
    if (c.mode == SplitMode.itemized) {
      for (final l in c.people) {
        out
          ..add(orang(l))
          ..add(l.items!)
          ..add('');
      }
      out.add(c.totalLine);
      if (c.feesLine != null) out.add(c.feesLine!);
    } else {
      out
        ..add(c.totalLine)
        ..add(c.perPersonLine!);
      for (final l in c.people) {
        out.add(orang(l));
      }
      out.add(c.namesLine!);
    }
    if (c.paidByLine != null) out.add(c.paidByLine!);
    return out.join('\n');
  }

  static String _itemsOf(SplitDraft d, String id) => [
    for (final it in d.items)
      if (it.assignees.contains(id))
        it.assignees.length > 1
            ? '${clean(it.name)} (1/${it.assignees.length})'
            : clean(it.name),
  ].join(', ');

  /// Override aktif → kalimat umum TANPA persen. Selain itu disusun dari
  /// komponen yang ada (list-join l10n); tanpa komponen → null.
  static String? _fees(SplitDraft d, SplitShareStrings s) {
    if (d.totalOverride != null) return s.overrideLine;
    final bagian = <String>[
      if (d.taxBp > 0) s.feeTax(percent(d.taxBp, s.localeTag)),
      if (d.serviceBp > 0) s.feeService(percent(d.serviceBp, s.localeTag)),
    ];
    if (bagian.isEmpty) {
      return d.discount > 0 ? s.discountOnly(formatRupiah(d.discount)) : null;
    }
    if (d.discount > 0) bagian.add(s.feeDiscount(formatRupiah(d.discount)));
    return s.feesIncluded(_joinList(bagian, s.listAnd));
  }

  static String _joinList(List<String> p, String dan) => switch (p.length) {
    1 => p.single,
    2 => '${p[0]} $dan ${p[1]}',
    _ => '${p.sublist(0, p.length - 1).join(', ')}, $dan ${p.last}',
  };

  /// L2 — nilai yang dimiliki paling banyak penanggung; seri → lebih kecil.
  static int _majority(List<int> nilai) {
    final hitung = <int, int>{};
    for (final x in nilai) {
      hitung[x] = (hitung[x] ?? 0) + 1;
    }
    var terbaik = nilai.first;
    for (final e in hitung.entries) {
      final cur = hitung[terbaik]!;
      if (e.value > cur || (e.value == cur && e.key < terbaik)) terbaik = e.key;
    }
    return terbaik;
  }
}
