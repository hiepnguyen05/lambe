import 'package:flutter/material.dart';
import 'package:mobile/core/widgets/common/app_search_bar.dart';

class ServiceChoiceField extends StatelessWidget {
  final String label;
  final String? selected;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final bool enabled;
  const ServiceChoiceField({
    super.key,
    required this.label,
    this.selected,
    required this.options,
    required this.onChanged,
    this.enabled = true,
  });
  @override
  Widget build(BuildContext context) {
    final matches = options.where((v) => v.$1 == selected);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        matches.isEmpty ? 'Chọn từ danh sách hệ thống' : matches.first.$2,
      ),
      trailing: const Icon(Icons.expand_more),
      enabled: enabled,
      onTap: !enabled
          ? null
          : () async {
              final result = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _ChoiceSheet(label: label, options: options),
              );
              if (result != null && context.mounted) onChanged(result);
            },
    );
  }
}

class _ChoiceSheet extends StatefulWidget {
  final String label;
  final List<(String, String)> options;
  const _ChoiceSheet({required this.label, required this.options});
  @override
  State<_ChoiceSheet> createState() => _ChoiceSheetState();
}

class _ChoiceSheetState extends State<_ChoiceSheet> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final items = widget.options
        .where((v) => v.$2.toLowerCase().contains(_query))
        .toList(growable: false);
    final size = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight =
        (size.height - bottomInset - 48).clamp(160.0, size.height * 0.65);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        bottomInset + 12,
      ),
      child: SizedBox(
        height: availableHeight,
        child: Column(
          children: [
            Text(widget.label, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            AppSearchBar(
              hintText: 'Tìm trong danh sách',
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('Không có lựa chọn phù hợp.'))
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) => ListTile(
                        title: Text(items[index].$2),
                        onTap: () => Navigator.pop(context, items[index].$1),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
