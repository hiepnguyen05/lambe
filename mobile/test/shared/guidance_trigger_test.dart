import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/widgets/guided_tour/guided_tour_overlay.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/guidance/application/guidance_controller.dart';
import 'package:mobile/features/shared/guidance/domain/guidance_progress.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';

class _AuthRepository implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'tour-user', roles: ['PROVIDER']);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProgressController extends GuidanceController {
  final Map<String, GuidanceProgress> initial;
  _ProgressController(this.initial);
  @override
  Future<Map<String, GuidanceProgress>> build() async => initial;
  @override
  void save(String tourId, int version, int stepIndex, String status) {
    state = AsyncData({
      ...?state.valueOrNull,
      tourId: GuidanceProgress(
        tourId: tourId,
        version: version,
        stepIndex: stepIndex,
        status: status,
      ),
    });
  }
}

void main() {
  testWidgets(
    'returning from another page restores the target with system insets',
    (tester) async {
      tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
      addTearDown(tester.view.resetPadding);
      final target = GlobalKey();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_AuthRepository()),
          guidanceProgressProvider.overrideWith(() => _ProgressController({})),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authNotifierProvider.notifier).refreshSession();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SafeArea(
                child: Consumer(
                  builder: (context, ref, _) => Column(
                    children: [
                      const SizedBox(height: 80),
                      GuidanceAnchor(
                        id: 'provider_online',
                        child: SizedBox(
                          key: target,
                          width: 52,
                          height: 48,
                          child: Switch(value: false, onChanged: (_) {}),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(title: const Text('Trang khác')),
                              body: const GuidanceAnchor(
                                id: 'provider_online',
                                child: SizedBox(width: 100, height: 100),
                              ),
                            ),
                          ),
                        ),
                        child: const Text('Mở trang khác'),
                      ),
                      TextButton(
                        onPressed: () => showGuidance(
                          context,
                          ref,
                          'provider_start',
                          start: 2,
                        ),
                        child: const Text('Mở hướng dẫn'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở trang khác'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byKey(target));
      await tester.tap(find.text('Mở hướng dẫn'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(GuidedTourOverlay)), Offset.zero);
      final mask = find
          .descendant(
            of: find.byType(GuidedTourOverlay),
            matching: find.byType(CustomPaint),
          )
          .first;
      expect(
        tester.renderObject(mask),
        paints..path(includes: const [Offset(10, 10)], excludes: [center]),
      );
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  Future<void> mount(
    WidgetTester tester,
    ProviderContainer container,
    ValueNotifier<bool> enabled,
  ) async {
    await container.read(authNotifierProvider.notifier).refreshSession();
    await container.read(guidanceProgressProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: enabled,
            builder: (_, value, _) => GuidanceTrigger(
              tourId: 'provider_start',
              enabled: value,
              child: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => TextButton(
                    onPressed: () =>
                        showGuidance(context, ref, 'provider_start'),
                    child: const Text('Xem lại'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('incoming work closes a tour without marking it completed', (
    tester,
  ) async {
    final enabled = ValueNotifier(true);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_AuthRepository()),
        guidanceProgressProvider.overrideWith(() => _ProgressController({})),
      ],
    );
    addTearDown(enabled.dispose);
    addTearDown(container.dispose);
    await mount(tester, container, enabled);
    expect(find.byType(GuidedTourOverlay), findsOneWidget);
    enabled.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(GuidedTourOverlay), findsNothing);
    expect(container.read(guidanceBusyProvider), isFalse);
    expect(
      container.read(guidanceProgressProvider).value!['provider_start']!.status,
      'STARTED',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'completed tour stays hidden and replay does not undo completion',
    (tester) async {
      final enabled = ValueNotifier(true);
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_AuthRepository()),
          guidanceProgressProvider.overrideWith(
            () => _ProgressController({
              'provider_start': const GuidanceProgress(
                tourId: 'provider_start',
                version: 1,
                stepIndex: 2,
                status: 'COMPLETED',
              ),
            }),
          ),
        ],
      );
      addTearDown(enabled.dispose);
      addTearDown(container.dispose);
      await mount(tester, container, enabled);
      expect(find.byType(GuidedTourOverlay), findsNothing);
      await tester.tap(find.text('Xem lại'));
      await tester.pumpAndSettle();
      expect(find.byType(GuidedTourOverlay), findsOneWidget);
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(guidanceProgressProvider)
            .value!['provider_start']!
            .status,
        'COMPLETED',
      );
      expect(container.read(guidanceBusyProvider), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
