String numberToVietnameseText(String numStr) {
  final digits = numStr.replaceAll(RegExp(r'[^0-9]'), '');
  final number = BigInt.tryParse(digits);
  if (number == null || number <= BigInt.zero) {
    return '';
  }

  const units = [
    'không',
    'một',
    'hai',
    'ba',
    'bốn',
    'năm',
    'sáu',
    'bảy',
    'tám',
    'chín',
  ];

  String readGroup(int n) {
    assert(n >= 0 && n <= 999);
    final h = n ~/ 100;
    final t = (n % 100) ~/ 10;
    final u = n % 10;

    final buffer = StringBuffer();
    if (h > 0) {
      buffer.write('${units[h]} trăm ');
    }

    if (t > 1) {
      buffer.write('${units[t]} mươi ');
      if (u == 1) {
        buffer.write('mốt ');
      } else if (u == 4) {
        buffer.write('tư ');
      } else if (u == 5) {
        buffer.write('lăm ');
      } else if (u > 0) {
        buffer.write('${units[u]} ');
      }
    } else if (t == 1) {
      buffer.write('mười ');
      if (u == 5) {
        buffer.write('lăm ');
      } else if (u > 0) {
        buffer.write('${units[u]} ');
      }
    } else if (t == 0 && u > 0) {
      if (h > 0) {
        buffer.write('lẻ ');
      }
      buffer.write('${units[u]} ');
    }
    return buffer.toString().trim();
  }

  String readThreeDigitPart(int value, String suffix, bool prependZeroHundreds) {
    if (value == 0) return '';
    final prefix = prependZeroHundreds && value < 100
        ? (value < 10 ? 'không trăm lẻ ' : 'không trăm ')
        : '';
    final spoken = '$prefix${readGroup(value)}';
    return suffix.isEmpty ? spoken : '$spoken $suffix';
  }

  String readBillionBlock(int block, {required bool hasHigherBlock}) {
    final parts = <String>[];
    final specs = [
      (block ~/ 1000000, 'triệu'),
      ((block % 1000000) ~/ 1000, 'ngàn'),
      (block % 1000, ''),
    ];
    for (final (value, suffix) in specs) {
      final formatted = readThreeDigitPart(
        value,
        suffix,
        hasHigherBlock || parts.isNotEmpty,
      );
      if (formatted.isNotEmpty) parts.add(formatted);
    }
    return parts.join(' ');
  }

  final billionBase = BigInt.from(1000000000);
  final blocks = <int>[];
  var remaining = number;
  while (remaining > BigInt.zero) {
    blocks.add((remaining % billionBase).toInt());
    remaining = remaining ~/ billionBase;
  }

  final parts = <String>[];
  for (var i = blocks.length - 1; i >= 0; i--) {
    final block = blocks[i];
    if (block == 0) continue;
    final spokenBlock = readBillionBlock(
      block,
      hasHigherBlock: parts.isNotEmpty,
    );
    if (spokenBlock.isEmpty) continue;
    final billionSuffix = i > 0 ? List.filled(i, 'tỷ').join(' ') : '';
    parts.add(
      billionSuffix.isEmpty ? spokenBlock : '$spokenBlock $billionSuffix',
    );
  }

  final res = parts.join(' ').trim();
  if (res.isEmpty) {
    return '';
  }
  return '${res[0].toUpperCase()}${res.substring(1)} đồng';
}
