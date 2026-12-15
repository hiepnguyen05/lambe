import 'package:flutter/material.dart';

class BookingTimeSlot {
  final int hour;
  final int minute;
  final bool isAvailable;

  const BookingTimeSlot({
    required this.hour,
    required this.minute,
    required this.isAvailable,
  });

  String get formatted => formatBookingHourMinute(hour, minute);
}

String formatBookingHourMinute(int hour, int minute) {
  final h = hour.toString().padLeft(2, '0');
  final m = minute.toString().padLeft(2, '0');
  return '$h:$m';
}

int bookingPeriodIndexForHour(int hour) {
  if (hour < 12) return 0;
  if (hour < 18) return 1;
  return 2;
}

List<BookingTimeSlot> generateBookingSlotsForRange({
  required int startHour,
  required int startMin,
  required int endHour,
  required int endMin,
  required bool Function(int hour, int minute) isAvailable,
}) {
  final slots = <BookingTimeSlot>[];
  var currentMinutes = startHour * 60 + startMin;
  final endMinutes = endHour * 60 + endMin;
  while (currentMinutes <= endMinutes) {
    final hour = currentMinutes ~/ 60;
    final min = currentMinutes % 60;
    slots.add(
      BookingTimeSlot(
        hour: hour,
        minute: min,
        isAvailable: isAvailable(hour, min),
      ),
    );
    currentMinutes += 30;
  }
  return slots;
}

List<BookingTimeSlot> generateBookingSlotsForPeriod({
  required int periodIndex,
  required bool Function(int hour, int minute) isAvailable,
}) {
  return switch (periodIndex) {
    0 => generateBookingSlotsForRange(
      startHour: 7,
      startMin: 0,
      endHour: 11,
      endMin: 30,
      isAvailable: isAvailable,
    ),
    1 => generateBookingSlotsForRange(
      startHour: 12,
      startMin: 0,
      endHour: 17,
      endMin: 30,
      isAvailable: isAvailable,
    ),
    _ => generateBookingSlotsForRange(
      startHour: 18,
      startMin: 0,
      endHour: 22,
      endMin: 0,
      isAvailable: isAvailable,
    ),
  };
}

class BookingPeriodTabs extends StatelessWidget {
  static const _primaryTeal = Color(0xFF0F766E);
  static const _periods = [
    (label: 'Sáng', time: '07:00 - 11:30', icon: Icons.wb_sunny_rounded),
    (label: 'Chiều', time: '12:00 - 17:30', icon: Icons.wb_twilight_rounded),
    (label: 'Tối', time: '18:00 - 22:00', icon: Icons.nightlight_round),
  ];

  final int activePeriod;
  final ValueChanged<int> onPeriodChanged;

  const BookingPeriodTabs({
    super.key,
    required this.activePeriod,
    required this.onPeriodChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: List.generate(_periods.length, (index) {
          final isSelected = activePeriod == index;
          final item = _periods[index];
          return Expanded(
            child: InkWell(
              onTap: () => onPeriodChanged(index),
              borderRadius: BorderRadius.circular(9),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.icon,
                          size: 13,
                          color: isSelected
                              ? _primaryTeal
                              : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isSelected
                                ? _primaryTeal
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.time,
                      style: TextStyle(
                        fontSize: 10,
                        color: isSelected
                            ? _primaryTeal.withValues(alpha: 0.8)
                            : const Color(0xFF94A3B8),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class BookingTimeSlotsGrid extends StatelessWidget {
  static const _primaryTeal = Color(0xFF0F766E);

  final List<BookingTimeSlot> slots;
  final int selectedHour;
  final int selectedMinute;
  final void Function(int hour, int minute) onSelect;
  final String emptyMessage;
  final bool showSelectedShadow;

  const BookingTimeSlotsGrid({
    super.key,
    required this.slots,
    required this.selectedHour,
    required this.selectedMinute,
    required this.onSelect,
    required this.emptyMessage,
    this.showSelectedShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    if (slots.isEmpty) return const SizedBox.shrink();

    final hasAvailable = slots.any((s) => s.isAvailable);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth < 310 ? 3 : 4;
        final itemWidth = (constraints.maxWidth - (cols - 1) * 8) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: slots.map((slot) {
                final isSelected =
                    slot.hour == selectedHour &&
                    slot.minute == selectedMinute &&
                    slot.isAvailable;

                return SizedBox(
                  width: itemWidth,
                  child: InkWell(
                    onTap: slot.isAvailable
                        ? () => onSelect(slot.hour, slot.minute)
                        : null,
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _primaryTeal
                            : (slot.isAvailable
                                  ? const Color(0xFFF8FAFC)
                                  : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? _primaryTeal
                              : (slot.isAvailable
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(
                                        0xFFE2E8F0,
                                      ).withValues(alpha: 0.5)),
                          width: isSelected ? 1.5 : 1,
                        ),
                        boxShadow: isSelected && showSelectedShadow
                            ? [
                                BoxShadow(
                                  color: _primaryTeal.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        slot.formatted,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : (slot.isAvailable
                                    ? const Color(0xFF0B1C30)
                                    : const Color(0xFF94A3B8)),
                          decoration: slot.isAvailable
                              ? null
                              : TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            if (!hasAvailable) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: Color(0xFFD97706),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        emptyMessage,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
