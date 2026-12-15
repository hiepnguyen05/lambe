import 'package:flutter/material.dart';

abstract class ProviderOrderActionDialogs {
  static Future<void> showAcceptedCancellation(
    BuildContext context, {
    required Future<bool> Function(String reason) onSubmit,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _ReasonInputDialog(
        title: 'Hủy đơn đã nhận',
        labelText: 'Lý do hủy',
        hintText: 'Nhập ít nhất 3 ký tự',
        cancelLabel: 'Quay lại',
        submitLabel: 'Xác nhận hủy',
        destructive: false,
        onSubmit: onSubmit,
      ),
    );
  }

  static Future<void> showRejectOrder(
    BuildContext context, {
    required Future<bool> Function(String reason) onSubmit,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _ReasonInputDialog(
        title: 'Từ chối nhận đơn',
        hintText: 'Nhập lý do từ chối (ít nhất 3 ký tự)...',
        cancelLabel: 'Hủy',
        submitLabel: 'Từ chối',
        destructive: true,
        onSubmit: onSubmit,
      ),
    );
  }
}

class _ReasonInputDialog extends StatefulWidget {
  final String title;
  final String? labelText;
  final String hintText;
  final String cancelLabel;
  final String submitLabel;
  final bool destructive;
  final Future<bool> Function(String reason) onSubmit;

  const _ReasonInputDialog({
    required this.title,
    this.labelText,
    required this.hintText,
    required this.cancelLabel,
    required this.submitLabel,
    required this.destructive,
    required this.onSubmit,
  });

  @override
  State<_ReasonInputDialog> createState() => _ReasonInputDialogState();
}

class _ReasonInputDialogState extends State<_ReasonInputDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _controller.text.trim();
    if (reason.length < 3) {
      setState(() => _errorText = 'Vui lòng nhập ít nhất 3 ký tự.');
      return;
    }
    setState(() => _submitting = true);
    final success = await widget.onSubmit(reason);
    if (!mounted) return;
    if (success) {
      Navigator.of(context).pop();
    } else {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.title,
        style: widget.destructive
            ? const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)
            : null,
      ),
      content: TextField(
        controller: _controller,
        maxLines: 3,
        maxLength: 500,
        onChanged: (_) {
          if (_errorText != null) {
            setState(() => _errorText = null);
          }
        },
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
          errorText: _errorText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        if (widget.destructive)
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            child: Text(widget.submitLabel),
          )
        else
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: Text(widget.submitLabel),
          ),
      ],
    );
  }
}
