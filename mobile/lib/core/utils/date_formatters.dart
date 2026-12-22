import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/date_symbols.dart';
import 'package:intl/intl.dart';

const Map<String, String> _viDatePatterns = {
  'd': 'd',
  'E': 'EEE',
  'EEEE': 'EEEE',
  'LLL': 'LLL',
  'LLLL': 'LLLL',
  'M': 'M',
  'Md': 'd/M',
  'MEd': 'EEE, d/M',
  'MMM': 'LLL',
  'MMMd': 'd MMM',
  'MMMEd': 'EEE, d MMM',
  'MMMM': 'LLLL',
  'MMMMd': 'd MMMM',
  'MMMMEEEEd': 'EEEE, d MMMM',
  'QQQ': 'QQQ',
  'QQQQ': 'QQQQ',
  'y': 'y',
  'yM': 'M/y',
  'yMd': 'd/M/y',
  'yMEd': 'EEE, d/M/y',
  'yMMM': 'MMM y',
  'yMMMd': 'd MMM, y',
  'yMMMEd': 'EEE, d MMM, y',
  'yMMMM': 'MMMM \'năm\' y',
  'yMMMMd': 'd MMMM, y',
  'yMMMMEEEEd': 'EEEE, d MMMM, y',
  'yQQQ': 'QQQ y',
  'yQQQQ': 'QQQQ \'năm\' y',
  'H': 'HH \'giờ\'',
  'Hm': 'H:mm',
  'Hms': 'HH:mm:ss',
  'j': 'HH \'giờ\'',
  'jm': 'H:mm',
  'jms': 'HH:mm:ss',
  'jmv': 'HH:mm v',
  'jmz': 'HH:mm z',
  'jz': 'HH \'giờ\' z',
  'm': 'm',
  'ms': 'mm:ss',
  's': 's',
  'v': 'v',
  'z': 'z',
  'zzzz': 'zzzz',
  'ZZZZ': 'ZZZZ',
};

DateSymbols _viDateSymbols(String locale) => DateSymbols(
  NAME: locale,
  ERAS: const ['TCN', 'SCN'],
  ERANAMES: const ['Trước Chúa Giáng Sinh', 'Sau Công Nguyên'],
  NARROWMONTHS: const ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12'],
  STANDALONENARROWMONTHS: const ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12'],
  MONTHS: const [
    'tháng 1', 'tháng 2', 'tháng 3', 'tháng 4', 'tháng 5', 'tháng 6',
    'tháng 7', 'tháng 8', 'tháng 9', 'tháng 10', 'tháng 11', 'tháng 12',
  ],
  STANDALONEMONTHS: const [
    'Tháng 1', 'Tháng 2', 'Tháng 3', 'Tháng 4', 'Tháng 5', 'Tháng 6',
    'Tháng 7', 'Tháng 8', 'Tháng 9', 'Tháng 10', 'Tháng 11', 'Tháng 12',
  ],
  SHORTMONTHS: const [
    'thg 1', 'thg 2', 'thg 3', 'thg 4', 'thg 5', 'thg 6',
    'thg 7', 'thg 8', 'thg 9', 'thg 10', 'thg 11', 'thg 12',
  ],
  STANDALONESHORTMONTHS: const [
    'Tháng 1', 'Tháng 2', 'Tháng 3', 'Tháng 4', 'Tháng 5', 'Tháng 6',
    'Tháng 7', 'Tháng 8', 'Tháng 9', 'Tháng 10', 'Tháng 11', 'Tháng 12',
  ],
  WEEKDAYS: const [
    'Chủ Nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy',
  ],
  STANDALONEWEEKDAYS: const [
    'Chủ Nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy',
  ],
  SHORTWEEKDAYS: const ['CN', 'Th 2', 'Th 3', 'Th 4', 'Th 5', 'Th 6', 'Th 7'],
  STANDALONESHORTWEEKDAYS: const ['CN', 'Th 2', 'Th 3', 'Th 4', 'Th 5', 'Th 6', 'Th 7'],
  NARROWWEEKDAYS: const ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'],
  STANDALONENARROWWEEKDAYS: const ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'],
  SHORTQUARTERS: const ['Q1', 'Q2', 'Q3', 'Q4'],
  QUARTERS: const ['Quý 1', 'Quý 2', 'Quý 3', 'Quý 4'],
  AMPMS: const ['SA', 'CH'],
  DATEFORMATS: const ['EEEE, d MMMM, y', 'd MMMM, y', 'd MMM, y', 'd/M/yy'],
  TIMEFORMATS: const ['HH:mm:ss zzzz', 'HH:mm:ss z', 'HH:mm:ss', 'HH:mm'],
  DATETIMEFORMATS: const ['{0} {1}', '{0} {1}', '{0} {1}', '{0} {1}'],
  FIRSTDAYOFWEEK: 0,
  WEEKENDRANGE: const [5, 6],
  FIRSTWEEKCUTOFFDAY: 6,
);

bool _viLocaleInitialized = false;

/// Initializes Vietnamese date symbols while preserving `en_US` and `fallback`
/// so default `DateFormat(...)` calls work without bundling all CLDR locales.
void initVietnameseDateFormatting() {
  if (_viLocaleInitialized) return;
  _viLocaleInitialized = true;
  initializeDateFormattingCustom(
    locale: 'en_US',
    symbols: en_USSymbols,
    patterns: en_USPatterns,
  );
  for (final locale in const ['vi', 'vi_VN', 'fallback']) {
    initializeDateFormattingCustom(
      locale: locale,
      symbols: _viDateSymbols(locale),
      patterns: _viDatePatterns,
    );
  }
}

/// Shared date/number formatters to prevent per-build allocations.
class AppDateFormats {
  AppDateFormats._();

  static DateFormat _df(String pattern, [String? locale]) {
    initVietnameseDateFormatting();
    return DateFormat(pattern, locale);
  }

  static final DateFormat hm = _df('HH:mm');
  static final DateFormat dm = _df('dd/MM');
  static final DateFormat dmy = _df('dd/MM/yyyy');
  static final DateFormat hmSpaceDm = _df('HH:mm dd/MM');
  static final DateFormat hmDashDm = _df('HH:mm - dd/MM');
  static final DateFormat hmCommaDm = _df('HH:mm, dd/MM');
  static final DateFormat hmDotDm = _df('HH:mm · dd/MM');
  static final DateFormat hmDashDmy = _df('HH:mm - dd/MM/yyyy');
  static final DateFormat hmDotDmy = _df('HH:mm · dd/MM/yyyy');
  static final DateFormat hmBulletDmy = _df('HH:mm • dd/MM/yyyy');
  static final DateFormat hmSpaceDmy = _df('HH:mm dd/MM/yyyy');
  static final DateFormat dmyHm = _df('dd/MM/yyyy HH:mm');
  static final DateFormat dmyCommaHm = _df('dd/MM/yyyy, HH:mm');
  static final DateFormat weekdayDmyVi = _df('EEEE, dd/MM/yyyy', 'vi_VN');
  static final DateFormat hmDashWeekdayDmyVi = _df(
    'HH:mm - EEEE, dd/MM/yyyy',
    'vi_VN',
  );
  static final NumberFormat decimalShortVi = NumberFormat('0.#', 'vi');
}
