import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/widgets/guided_tour/guided_tour_overlay.dart';

void main() {
  testWidgets('spotlight uses the overlay origin and follows target movement', (
    tester,
  ) async {
    final target = GlobalKey();
    final offset = ValueNotifier(120.0);
    addTearDown(offset.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            ValueListenableBuilder<double>(
              valueListenable: offset,
              builder: (_, top, _) => Positioned(
                top: top,
                left: 100,
                child: SizedBox(key: target, width: 100, height: 40),
              ),
            ),
            Positioned(
              top: 40,
              left: 20,
              right: 0,
              bottom: 0,
              child: GuidedTourOverlay(
                steps: const [
                  GuidedTourStep(
                    'Chọn vị trí',
                    'Khoanh đúng nút.',
                    target: 'button',
                  ),
                ],
                targetBounds: (_) {
                  final box =
                      target.currentContext!.findRenderObject()! as RenderBox;
                  return box.localToGlobal(Offset.zero) & box.size;
                },
                revealTarget: (_) async {},
                onProgress: (_, _) {},
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mask = find
        .descendant(
          of: find.byType(GuidedTourOverlay),
          matching: find.byType(CustomPaint),
        )
        .first;
    expect(
      tester.renderObject(mask),
      paints..path(
        includes: const [Offset(5, 5)],
        excludes: const [Offset(82, 82)],
      ),
    );
    offset.value = 180;
    await tester.pumpAndSettle();
    expect(
      tester.renderObject(mask),
      paints..path(
        includes: const [Offset(82, 82)],
        excludes: const [Offset(82, 142)],
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'tour supports resume, next, completion and large text without a target',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final progress = <(int, String)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 640),
                    textScaler: TextScaler.linear(1.7),
                  ),
                  child: GuidedTourOverlay(
                    steps: const [
                      GuidedTourStep('Bước đầu', 'Mở chức năng phù hợp.'),
                      GuidedTourStep(
                        'Tiếp tục',
                        'Kiểm tra thông tin trước khi xác nhận.',
                      ),
                      GuidedTourStep(
                        'Kết thúc',
                        'Bạn có thể xem lại trong mục Hướng dẫn sử dụng.',
                      ),
                    ],
                    initialStep: 1,
                    targetBounds: (_) => null,
                    revealTarget: (_) async {},
                    onProgress: (step, status) => progress.add((step, status)),
                  ),
                ),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(find.text('Bước đầu'), findsNothing);
      expect(find.text('Tiếp tục'), findsOneWidget);
      await tester.ensureVisible(find.text('Tiếp theo'));
      await tester.tap(find.text('Tiếp theo'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Đã hiểu'));
      await tester.tap(find.text('Đã hiểu'));
      await tester.pumpAndSettle();
      expect(progress.last, (2, 'COMPLETED'));
      expect(tester.takeException(), isNull);
    },
  );
}
