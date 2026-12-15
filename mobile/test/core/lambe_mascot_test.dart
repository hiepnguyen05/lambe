import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/widgets/mascot/lambe_mascot.dart';

void main() {
  group('LambeMascot Widget Tests', () {
    testWidgets('renders properly with default options and animates', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: LambeMascot(size: 100, isPlaying: true),
            ),
          ),
        ),
      );

      expect(find.byType(LambeMascot), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      // Advance animation across float, blink, and sparkle phases
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 1600));
      expect(tester.takeException(), isNull);
    });

    testWidgets('invokes onTap callback', (tester) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LambeMascot(
                size: 80,
                isPlaying: true,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(LambeMascot));
      await tester.pump(const Duration(milliseconds: 16));

      expect(tapped, isTrue);
    });

    testWidgets(
      'renders cleanly when isPlaying is false and optional accents disabled',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: LambeMascot(
                  size: 64,
                  isPlaying: false,
                  showSparkles: false,
                  showShadow: false,
                ),
              ),
            ),
          ),
        );

        expect(find.byType(LambeMascot), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
