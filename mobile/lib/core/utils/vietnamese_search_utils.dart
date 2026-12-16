/// Tiện ích hỗ trợ tìm kiếm tiếng Việt không dấu & có dấu chuẩn xác 100%
class VietnameseSearchUtils {
  static const _vietnameseChars = {
    'a': 'áàảãạăắằẳẵặâấầẩẫậ',
    'A': 'ÁÀẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬ',
    'd': 'đ',
    'D': 'Đ',
    'e': 'éèẻẽẹêếềểễệ',
    'E': 'ÉÈẺẼẸÊẾỀỂỄỆ',
    'i': 'íìỉĩị',
    'I': 'ÍÌỈĨỊ',
    'o': 'óòỏõọôốồổỗộơớờởỡợ',
    'O': 'ÓÒỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢ',
    'u': 'úùủũụưứừửữự',
    'U': 'ÚÙỦŨỤƯỨỪỬỮỰ',
    'y': 'ýỳỷỹỵ',
    'Y': 'ÝỲỶỸỴ',
  };

  static final Map<int, String> _diacriticLookup = () {
    final map = <int, String>{};
    _vietnameseChars.forEach((plain, diacritics) {
      for (var i = 0; i < diacritics.length; i++) {
        map[diacritics.codeUnitAt(i)] = plain;
      }
    });
    return map;
  }();

  /// Bỏ toàn bộ dấu tiếng Việt bằng một lượt duyệt duy nhất O(N)
  static String removeDiacritics(String str) {
    if (str.isEmpty) return str;
    final buffer = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      final code = str.codeUnitAt(i);
      final replaced = _diacriticLookup[code];
      if (replaced != null) {
        buffer.write(replaced);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  static final RegExp _whitespaceRegex = RegExp(r'\s+');

  /// Chuẩn hóa chuỗi sang chữ thường không dấu để cache/index một lần
  static String normalize(String str) {
    if (str.isEmpty) return '';
    return removeDiacritics(str).toLowerCase();
  }

  /// Tách từ khóa đã chuẩn hóa một lần trước khi lọc danh sách
  static List<String> tokenizeNormalized(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return const [];
    return normalizedQuery
        .split(_whitespaceRegex)
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
  }

  /// So khớp cực nhanh trên chuỗi nguồn đã chuẩn hóa sẵn
  static bool matchesNormalized(
    String normalizedSource,
    String normalizedQuery,
    List<String> queryWords,
  ) {
    if (normalizedQuery.isEmpty) return true;
    if (normalizedSource.contains(normalizedQuery)) return true;
    if (queryWords.length > 1) {
      return queryWords.every(normalizedSource.contains);
    }
    return false;
  }

  /// Kiểm tra chuỗi [source] có khớp với từ khóa tìm kiếm [query] không
  /// Hỗ trợ cả gõ có dấu lẫn không dấu, hỗ trợ tách từ thông minh
  static bool matches(String source, String query) {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return true;

    final normalizedSource = normalize(source);
    final normalizedQuery = normalize(cleanQuery);
    final queryWords = tokenizeNormalized(normalizedQuery);
    return matchesNormalized(normalizedSource, normalizedQuery, queryWords);
  }
}
