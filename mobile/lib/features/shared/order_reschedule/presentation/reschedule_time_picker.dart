import 'package:flutter/material.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/core/widgets/booking/booking_day_picker.dart';
import 'package:mobile/core/widgets/booking/time_slot_period_picker.dart';

import '../domain/order_reschedule.dart';

String rescheduleTimeLabel(DateTime time) =>
    AppDateFormats.hmDotDmy.format(vietnamWallTime(time));

Future<DateTime?> pickRescheduleTime(
  BuildContext context, {
  required DateTime now,
  DateTime? current,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => RescheduleTimePickerSheet(now: now, current: current),
  );
}

class RescheduleTimePickerSheet extends StatefulWidget {
  final DateTime now;
  final DateTime? current;

  const RescheduleTimePickerSheet({
    super.key,
    required this.now,
    this.current,
  });

  @override
  State<RescheduleTimePickerSheet> createState() =>
      _RescheduleTimePickerSheetState();
}

class _RescheduleTimePickerSheetState extends State<RescheduleTimePickerSheet> {
  static const _primaryTeal = Color(0xFF0F766E);

  late DateTime _baseWallDay;
  late DateTime _selectedDay;
  late int _selectedHour;
  late int _selectedMinute;
  int _activePeriod = 0; // 0: Sáng, 1: Chiều, 2: Tối

  @override
  void initState() {
    super.initState();
    final nowWall = vietnamWallTime(widget.now);
    _baseWallDay = DateTime(nowWall.year, nowWall.month, nowWall.day);

    final minLead = widget.now.add(const Duration(minutes: 65));
    var initial = widget.current ?? minLead;
    if (validateRescheduleTime(initial, widget.now, widget.current) != null) {
      initial = minLead;
    }

    final initialWall = vietnamWallTime(initial);
    _selectedDay = DateTime(
      initialWall.year,
      initialWall.month,
      initialWall.day,
    );
    _selectedHour = initialWall.hour;
    _selectedMinute = ((initialWall.minute + 29) ~/ 30) * 30;
    if (_selectedMinute >= 60) {
      _selectedHour += 1;
      _selectedMinute = 0;
    }
    if (_selectedHour < 7) {
      _selectedHour = 7;
      _selectedMinute = 0;
    } else if (_selectedHour > 22 ||
        (_selectedHour == 22 && _selectedMinute > 0)) {
      _selectedDay = _selectedDay.add(const Duration(days: 1));
      _selectedHour = 7;
      _selectedMinute = 0;
    }

    _ensureValidSelectedSlot();
  }

  bool _isSlotSelectable(DateTime day, int hour, int minute) {
    final candidateUtc = fromVietnamWallTime(day, hour, minute);
    return validateRescheduleTime(candidateUtc, widget.now, widget.current) ==
        null;
  }

  void _ensureValidSelectedSlot() {
    if (!_isSlotSelectable(_selectedDay, _selectedHour, _selectedMinute)) {
      final allDaySlots = _allSlotsForDay(_selectedDay);
      final firstValid = allDaySlots.where((s) => s.isAvailable).firstOrNull;
      if (firstValid != null) {
        _selectedHour = firstValid.hour;
        _selectedMinute = firstValid.minute;
      } else {
        final nextDay = _selectedDay.add(const Duration(days: 1));
        final maxDay = _baseWallDay.add(const Duration(days: 30));
        if (!nextDay.isAfter(maxDay)) {
          _selectedDay = nextDay;
          final nextSlots = _allSlotsForDay(nextDay);
          final nextValid = nextSlots.where((s) => s.isAvailable).firstOrNull;
          if (nextValid != null) {
            _selectedHour = nextValid.hour;
            _selectedMinute = nextValid.minute;
          }
        }
      }
    }
    _activePeriod = bookingPeriodIndexForHour(_selectedHour);
  }

  List<BookingTimeSlot> _allSlotsForDay(DateTime day) => [
    for (var period = 0; period < 3; period++)
      ...generateBookingSlotsForPeriod(
        periodIndex: period,
        isAvailable: (h, m) => _isSlotSelectable(day, h, m),
      ),
  ];

  DateTime? get _selectedInstant {
    if (!_isSlotSelectable(_selectedDay, _selectedHour, _selectedMinute)) {
      return null;
    }
    return fromVietnamWallTime(_selectedDay, _selectedHour, _selectedMinute);
  }

  @override
  Widget build(BuildContext context) {
    final selectedInstant = _selectedInstant;
    final activeSlots = generateBookingSlotsForPeriod(
      periodIndex: _activePeriod,
      isAvailable: (h, m) => _isSlotSelectable(_selectedDay, h, m),
    );

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6F5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.event_repeat_rounded,
                    color: _primaryTeal,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Đề xuất giờ mới',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B1C30),
                        ),
                      ),
                      Text(
                        'Chọn ngày và khung giờ (giờ Việt Nam UTC+07:00)',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (widget.current != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Lịch hiện tại: ${rescheduleTimeLabel(widget.current!)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Text(
              'Chọn ngày',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 8),
            BookingDayPicker(
              selectedDay: _selectedDay,
              dayCount: 31,
              baseDate: _baseWallDay,
              onDaySelected: (day) {
                setState(() {
                  _selectedDay = day;
                  _ensureValidSelectedSlot();
                });
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Chọn khung giờ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (selectedInstant != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6F5),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Đã chọn: ${formatBookingHourMinute(_selectedHour, _selectedMinute)} · ${AppDateFormats.dm.format(_selectedDay)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _primaryTeal,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            BookingPeriodTabs(
              activePeriod: _activePeriod,
              onPeriodChanged: (index) => setState(() => _activePeriod = index),
            ),
            const SizedBox(height: 12),
            BookingTimeSlotsGrid(
              slots: activeSlots,
              selectedHour: _selectedHour,
              selectedMinute: _selectedMinute,
              onSelect: (hour, minute) {
                setState(() {
                  _selectedHour = hour;
                  _selectedMinute = minute;
                });
              },
              emptyMessage:
                  'Các khung giờ buổi này chưa hợp lệ (cần sau hiện tại ít nhất 60 phút và khác lịch cũ).',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Quay lại'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: selectedInstant == null
                        ? null
                        : () => Navigator.of(context).pop(selectedInstant),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryTeal,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Xác nhận khung giờ',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
