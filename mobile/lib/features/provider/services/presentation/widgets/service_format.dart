import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/utils/date_formatters.dart';

String serviceMoney(int value) => '${CurrencyUtils.vndDecimal.format(value)} đ';
String serviceTime(DateTime value) =>
    '${AppDateFormats.hmSpaceDmy.format(value.toUtc().add(const Duration(hours: 7)))} (giờ Việt Nam)';
