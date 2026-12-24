import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_strings.dart';

/// Adapter P7: `AppLocalizations` → port domain `SplitShareStrings`.
class L10nSplitShareStrings implements SplitShareStrings {
  const L10nSplitShareStrings(this._l);
  final AppLocalizations _l;

  @override
  String get localeTag => _l.locale.languageCode;
  @override
  String get me => _l.splitMe;
  @override
  String get paidTag => _l.splitSharePaidTag;
  @override
  String total(String amount) => _l.splitShareTotal(amount);
  @override
  String equalHeader(String amount, int n) =>
      _l.splitShareEqualHeader(amount, n);
  @override
  String perPerson(String amount) => _l.splitSharePerPerson(amount);
  @override
  String feesIncluded(String parts) => _l.splitShareFeesIncluded(parts);
  @override
  String discountOnly(String amount) => _l.splitShareDiscountOnly(amount);
  @override
  String get overrideLine => _l.splitShareOverride;
  @override
  String paidBy(String name) => _l.splitSharePaidBy(name);
  @override
  String feeTax(String percent) => _l.splitShareFeeTax(percent);
  @override
  String feeService(String percent) => _l.splitShareFeeService(percent);
  @override
  String feeDiscount(String amount) => _l.splitShareFeeDiscount(amount);
  @override
  String defaultTitle(String date) => _l.splitDefaultTitle(date);
  @override
  String get listAnd => _l.splitListAnd;
  @override
  String get untitledTitle => _l.splitShareUntitled;
  @override
  String unnamedFriend(int number) => _l.splitShareFriend('$number');
}
