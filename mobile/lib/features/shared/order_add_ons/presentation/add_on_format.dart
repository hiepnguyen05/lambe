import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/utils/date_formatters.dart';

final _time = AppDateFormats.hmDotDmy;
String addOnMoney(int value, String currency) =>
    '${CurrencyUtils.vndDecimal.format(value)} ${currency == 'VND' ? 'đ' : currency}';
String addOnTime(DateTime value) =>
    _time.format(value.toUtc().add(const Duration(hours: 7)));
