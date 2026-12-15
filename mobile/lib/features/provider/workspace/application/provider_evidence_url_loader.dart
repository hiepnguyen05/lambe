import 'package:flutter/foundation.dart';

/// Quản lý tải signed URL ảnh bằng chứng tránh gọi trùng và ghi đè cache song song.
class ProviderEvidenceUrlLoader {
  final Set<String> _loadingIds = {};

  Map<String, dynamic> hydrateOrder(
    Map<String, dynamic> data,
    Map<String, String> evidenceUrls,
  ) {
    final hydrated = Map<String, dynamic>.from(data);
    final evidence = (data['evidence'] as List<dynamic>?) ?? const [];
    hydrated['evidence'] = evidence.map((item) {
      if (item is! Map) return item;
      final copy = Map<String, dynamic>.from(item);
      final id = copy['id']?.toString();
      if (id != null && evidenceUrls[id] != null) {
        copy['filePath'] = evidenceUrls[id];
      }
      return copy;
    }).toList();
    return hydrated;
  }

  Future<Map<String, String>> loadMissing({
    required Map<String, dynamic> order,
    required Map<String, String> knownUrls,
    required Future<String?> Function(String evidenceId) fetchSignedUrl,
  }) async {
    final evidence = (order['evidence'] as List<dynamic>?) ?? const [];
    final pending = evidence.whereType<Map>().where((item) {
      final id = item['id']?.toString();
      return id != null &&
          !knownUrls.containsKey(id) &&
          !_loadingIds.contains(id);
    }).toList();
    if (pending.isEmpty) return const {};

    final fetched = <String, String>{};
    await Future.wait(
      pending.map((item) async {
        final id = item['id']!.toString();
        _loadingIds.add(id);
        try {
          final url = await fetchSignedUrl(id);
          if (url != null && url.isNotEmpty) {
            fetched[id] = url;
          }
        } catch (error) {
          debugPrint(
            '[ProviderOrderExecution] Failed to load signed evidence URL for $id: $error',
          );
        } finally {
          _loadingIds.remove(id);
        }
      }),
    );
    return fetched;
  }
}
