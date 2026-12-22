import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/widgets/booking/booking_day_picker.dart';
import 'package:mobile/core/widgets/booking/time_slot_period_picker.dart';

import '../../../domain/entities/booking_draft_entity.dart';
import '../../providers/booking_draft_provider.dart';

class BookingConfigTimeSection extends ConsumerStatefulWidget {
  final BookingDraftEntity draft;

  const BookingConfigTimeSection({super.key, required this.draft});

  @override
  ConsumerState<BookingConfigTimeSection> createState() =>
      _BookingConfigTimeSectionState();
}

class _BookingConfigTimeSectionState
    extends ConsumerState<BookingConfigTimeSection> {
  late DateTime _selectedDay;
  late int _selectedHour;
  late int _selectedMinute;
  int _activePeriod = 0; // 0: Sáng, 1: Chiều, 2: Tối

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final minLeadTime = now.add(const Duration(minutes: 60));
    final todayEnd = DateTime(now.year, now.month, now.day, 22, 0);

    DateTime initialDate;
    if (widget.draft.scheduledAt != null &&
        widget.draft.scheduledAt!.isAfter(minLeadTime)) {
      initialDate = widget.draft.scheduledAt!;
    } else if (minLeadTime.isAfter(todayEnd)) {
      final tomorrow = now.add(const Duration(days: 1));
      initialDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7, 0);
    } else {
      initialDate = now.add(const Duration(minutes: 90));
    }

    _selectedDay = DateTime(
      initialDate.year,
      initialDate.month,
      initialDate.day,
    );
    _selectedHour = initialDate.hour;
    _selectedMinute = (initialDate.minute ~/ 30) * 30;
    if (_selectedHour < 7) {
      _selectedHour = 7;
      _selectedMinute = 0;
    } else if (_selectedHour > 22 ||
        (_selectedHour == 22 && _selectedMinute > 0)) {
      _selectedHour = 22;
      _selectedMinute = 0;
    }

    _activePeriod = bookingPeriodIndexForHour(_selectedHour);
  }

  @override
  void didUpdateWidget(covariant BookingConfigTimeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.draft.scheduledAt != null &&
        oldWidget.draft.scheduledAt != widget.draft.scheduledAt) {
      final dt = widget.draft.scheduledAt!;
      _selectedDay = DateTime(dt.year, dt.month, dt.day);
      _selectedHour = dt.hour;
      _selectedMinute = (dt.minute ~/ 30) * 30;
      _activePeriod = bookingPeriodIndexForHour(_selectedHour);
    }
  }

  void _onDaySelected(DateTime day) {
    setState(() {
      _selectedDay = day;
      _recalculateScheduledDateTime();
    });
  }

  void _onTimeSelected(int hour, int minute) {
    setState(() {
      _selectedHour = hour;
      _selectedMinute = minute;
      _recalculateScheduledDateTime();
    });
  }

  void _recalculateScheduledDateTime() {
    final now = DateTime.now();
    var scheduled = DateTime(
      _selectedDay.year,
      _selectedDay.month,
      _selectedDay.day,
      _selectedHour,
      _selectedMinute,
    );

    final minLeadTime = now.add(const Duration(minutes: 60));
    final todayEnd = DateTime(now.year, now.month, now.day, 22, 0);

    if (BookingDayPicker.isSameDay(_selectedDay, now)) {
      if (minLeadTime.isAfter(todayEnd)) {
        final tomorrow = now.add(const Duration(days: 1));
        _selectedDay = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
        _selectedHour = 7;
        _selectedMinute = 0;
        scheduled = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7, 0);
      } else if (scheduled.isBefore(minLeadTime)) {
        final nextMinute = ((minLeadTime.minute ~/ 30) + 1) * 30;
        int nextHour = minLeadTime.hour;
        int targetMin = nextMinute;
        if (nextMinute >= 60) {
          nextHour += 1;
          targetMin = 0;
        }
        if (nextHour < 7) {
          nextHour = 7;
          targetMin = 0;
        } else if (nextHour > 22 || (nextHour == 22 && targetMin > 0)) {
          final tomorrow = now.add(const Duration(days: 1));
          _selectedDay = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
          nextHour = 7;
          targetMin = 0;
        }
        _selectedHour = nextHour;
        _selectedMinute = targetMin;

        scheduled = DateTime(
          _selectedDay.year,
          _selectedDay.month,
          _selectedDay.day,
          _selectedHour,
          _selectedMinute,
        );
      }
    }

    _activePeriod = bookingPeriodIndexForHour(_selectedHour);
    ref.read(bookingDraftProvider.notifier).setScheduledAt(scheduled);
  }

  bool _isSlotAvailable(int hour, int minute) {
    final now = DateTime.now();
    if (!BookingDayPicker.isSameDay(_selectedDay, now)) return true;
    final minLeadTime = now.add(const Duration(minutes: 60));
    final slotDateTime = DateTime(
      _selectedDay.year,
      _selectedDay.month,
      _selectedDay.day,
      hour,
      minute,
    );
    return slotDateTime.isAfter(minLeadTime);
  }

  @override
  Widget build(BuildContext context) {
    final isAsap = widget.draft.bookingType == BookingType.asap;

    final activeSlots = generateBookingSlotsForPeriod(
      periodIndex: _activePeriod,
      isAvailable: _isSlotAvailable,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6F5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.access_time_rounded,
                  color: Color(0xFF0F766E),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Thời gian thực hiện',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0B1C30),
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (widget.draft.directProviderOnline == false) ...[
            const Text(
              'Chuyên viên đang offline. Bạn chỉ có thể đặt lịch trước.',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
            const SizedBox(height: 8),
          ],
          // ASAP vs SCHEDULED Toggle
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                if (widget.draft.directProviderOnline != false)
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        ref
                            .read(bookingDraftProvider.notifier)
                            .setBookingType(BookingType.asap);
                      },
                      borderRadius: BorderRadius.circular(9),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: isAsap ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: isAsap
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 17,
                              color: isAsap
                                  ? const Color(0xFF0F766E)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Đặt ngay',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: isAsap
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: isAsap
                                    ? const Color(0xFF0F766E)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      ref
                          .read(bookingDraftProvider.notifier)
                          .setBookingType(BookingType.scheduled);
                      _recalculateScheduledDateTime();
                    },
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: !isAsap ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: !isAsap
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 17,
                            color: !isAsap
                                ? const Color(0xFF0F766E)
                                : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Đặt lịch hẹn',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: !isAsap
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: !isAsap
                                  ? const Color(0xFF0F766E)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (isAsap)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF99F6E4).withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F766E),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Phục vụ ngay tức thì',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0B1C30),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Chuyên viên gần nhất tiếp nhận và có mặt sau 15 – 30 phút.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF475569),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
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
              onDaySelected: _onDaySelected,
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                const Text(
                  'Chọn khung giờ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
                const Spacer(),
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
                    'Đã chọn: ${formatBookingHourMinute(_selectedHour, _selectedMinute)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F766E),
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
              onSelect: _onTimeSelected,
              showSelectedShadow: true,
              emptyMessage: 'Các khung giờ buổi này đã qua, vui lòng chọn buổi khác hoặc ngày tiếp theo.',
            ),
          ],
        ],
      ),
    );
  }
}
