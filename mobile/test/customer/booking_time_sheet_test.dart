import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile/core/widgets/booking/booking_day_picker.dart';
import 'package:mobile/core/widgets/booking/time_slot_period_picker.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_draft_entity.dart';
import 'package:mobile/features/customer/booking/presentation/widgets/config/booking_time_sheet.dart';

void main() {
  setUpAll(() => initializeDateFormatting('vi'));

  testWidgets('immediate search does not require a date or time', (
    tester,
  ) async {
    BookingTimeSelection? selection;
    await _openSheet(tester, (value) => selection = value);

    expect(find.byType(BookingDayPicker), findsNothing);
    await tester.tap(find.text('Tìm chuyên viên'));
    await tester.pumpAndSettle();

    expect(selection, (type: BookingType.asap, scheduledAt: null));
  });

  testWidgets(
    'advance search uses booking slots and submits the chosen instant',
    (tester) async {
      BookingTimeSelection? selection;
      await _openSheet(tester, (value) => selection = value);

      await tester.tap(find.text('Đặt trước'));
      await tester.pumpAndSettle();
      expect(find.byType(BookingDayPicker), findsOneWidget);
      expect(find.byType(BookingPeriodTabs), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tìm chuyên viên'),
            )
            .onPressed,
        isNull,
      );

      final picker = tester.widget<BookingDayPicker>(
        find.byType(BookingDayPicker),
      );
      final day = BookingDayPicker.generateUpcomingDays(
        baseDate: picker.baseDate,
      )[1];
      picker.onDaySelected(day);
      await tester.pumpAndSettle();
      final grid = tester.widget<BookingTimeSlotsGrid>(
        find.byType(BookingTimeSlotsGrid),
      );
      final slot = grid.slots.firstWhere((slot) => slot.isAvailable);
      await tester.ensureVisible(find.text(slot.formatted));
      await tester.tap(find.text(slot.formatted));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tìm chuyên viên'));
      await tester.tap(find.text('Tìm chuyên viên'));
      await tester.pumpAndSettle();

      expect(selection, (
        type: BookingType.scheduled,
        scheduledAt: DateTime(
          day.year,
          day.month,
          day.day,
          slot.hour,
          slot.minute,
        ),
      ));
    },
  );
}

Future<void> _openSheet(
  WidgetTester tester,
  ValueChanged<BookingTimeSelection?> onSelected,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                onSelected(await showBookingTimeSheet(context)),
            child: const Text('Mở chọn giờ'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở chọn giờ'));
  await tester.pumpAndSettle();
}
