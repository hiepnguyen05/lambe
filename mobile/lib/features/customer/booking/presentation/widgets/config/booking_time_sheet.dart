import 'package:flutter/material.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/core/widgets/booking/booking_day_picker.dart';
import 'package:mobile/core/widgets/booking/time_slot_period_picker.dart';

import '../../../domain/entities/booking_draft_entity.dart';

typedef BookingTimeSelection = ({BookingType type, DateTime? scheduledAt});

Future<BookingTimeSelection?> showBookingTimeSheet(
  BuildContext context, {
  DateTime? initialTime,
}) => showModalBottomSheet<BookingTimeSelection>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surfaceContainerLowest,
  builder: (_) => _BookingTimeSheet(initialTime: initialTime?.toLocal()),
);

class _BookingTimeSheet extends StatefulWidget {
  final DateTime? initialTime;

  const _BookingTimeSheet({this.initialTime});

  @override
  State<_BookingTimeSheet> createState() => _BookingTimeSheetState();
}

class _BookingTimeSheetState extends State<_BookingTimeSheet> {
  final _now = DateTime.now();
  late BookingType _type;
  late DateTime _day;
  DateTime? _selected;
  int _period = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTime;
    _type = initial == null ? BookingType.asap : BookingType.scheduled;
    _day = _now;
    if (initial != null && _isValid(initial)) {
      _day = initial;
      _selected = initial;
      _period = bookingPeriodIndexForHour(initial.hour);
    } else {
      final firstPeriod = _firstAvailablePeriod(_day);
      if (firstPeriod == null) {
        _day = DateTime(_day.year, _day.month, _day.day + 1);
      } else {
        _period = firstPeriod;
      }
    }
  }

  bool _isValid(DateTime time) =>
      !time.isBefore(_now.add(const Duration(hours: 1))) &&
      !time.isAfter(_now.add(const Duration(days: 30)));

  DateTime _at(DateTime day, int hour, int minute) =>
      DateTime(day.year, day.month, day.day, hour, minute);

  List<BookingTimeSlot> _slots(DateTime day, int period) =>
      generateBookingSlotsForPeriod(
        periodIndex: period,
        isAvailable: (hour, minute) => _isValid(_at(day, hour, minute)),
      );

  int? _firstAvailablePeriod(DateTime day) => [0, 1, 2]
      .where((period) => _slots(day, period).any((slot) => slot.isAvailable))
      .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final isScheduled = _type == BookingType.scheduled;
    final selected = _selected;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chọn thời gian làm dịch vụ',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SegmentedButton<BookingType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: BookingType.asap,
                  label: Text('Làm ngay'),
                  icon: Icon(Icons.bolt_outlined),
                ),
                ButtonSegment(
                  value: BookingType.scheduled,
                  label: Text('Đặt trước'),
                  icon: Icon(Icons.calendar_month_outlined),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (value) =>
                  setState(() => _type = value.single),
            ),
            if (isScheduled) ...[
              const SizedBox(height: 16),
              const Text('Chọn ngày'),
              const SizedBox(height: 8),
              BookingDayPicker(
                baseDate: _now,
                dayCount: 31,
                selectedDay: _day,
                onDaySelected: (day) {
                  if (BookingDayPicker.isSameDay(_day, day)) return;
                  setState(() {
                    _day = day;
                    _selected = null;
                    if (!_slots(day, _period).any((slot) => slot.isAvailable)) {
                      _period = _firstAvailablePeriod(day) ?? _period;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              const Text('Chọn khung giờ'),
              const SizedBox(height: 8),
              BookingPeriodTabs(
                activePeriod: _period,
                onPeriodChanged: (period) => setState(() => _period = period),
              ),
              const SizedBox(height: 8),
              BookingTimeSlotsGrid(
                slots: _slots(_day, _period),
                selectedHour: selected?.hour ?? -1,
                selectedMinute: selected?.minute ?? -1,
                onSelect: (hour, minute) =>
                    setState(() => _selected = _at(_day, hour, minute)),
                emptyMessage: 'Buổi này không còn giờ đặt trước. Bạn thử buổi hoặc ngày khác nhé.',
              ),
              if (selected != null) ...[
                const SizedBox(height: 8),
                Text('Đã chọn ${AppDateFormats.hmDotDmy.format(selected)}'),
              ],
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: isScheduled && selected == null
                  ? null
                  : () => Navigator.pop(context, (
                      type: _type,
                      scheduledAt: isScheduled ? selected : null,
                    )),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: AppColors.onPrimary,
              ),
              child: const Text('Tìm chuyên viên'),
            ),
          ],
        ),
      ),
    );
  }
}
