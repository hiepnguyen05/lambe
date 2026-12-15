import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';

import '../application/ai_consultation_notifier.dart';
import '../data/repositories/dio_ai_consultation_repository.dart';
import '../domain/repositories/ai_consultation_repository.dart';

final aiConsultationRepositoryProvider = Provider<AiConsultationRepository>(
  (ref) => DioAiConsultationRepository(ref.watch(dioProvider)),
);

final aiConsultationNotifierProvider =
    StateNotifierProvider.autoDispose<
      AiConsultationNotifier,
      AiConsultationState
    >((ref) {
      return AiConsultationNotifier(
        ref.watch(aiConsultationRepositoryProvider),
      );
    });
