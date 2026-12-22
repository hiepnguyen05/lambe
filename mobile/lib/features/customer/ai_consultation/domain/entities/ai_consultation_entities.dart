import 'package:equatable/equatable.dart';

class AiSuggestedServiceEntity extends Equatable {
  final String id;
  final String name;
  final String slug;
  final int minPriceAmount;
  final int maxPriceAmount;
  final String currencyCode;
  final String? fitReason;
  final String? tradeoff;
  final String? relationship;
  final String? coverImageUrl;
  final int? durationMinutes;

  const AiSuggestedServiceEntity({
    required this.id,
    required this.name,
    this.slug = '',
    required this.minPriceAmount,
    required this.maxPriceAmount,
    this.currencyCode = 'VND',
    this.fitReason,
    this.tradeoff,
    this.relationship,
    this.coverImageUrl,
    this.durationMinutes,
  });

  factory AiSuggestedServiceEntity.fromJson(Map<String, dynamic> json) {
    return AiSuggestedServiceEntity(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Dịch vụ Lambe',
      slug: json['slug']?.toString() ?? '',
      minPriceAmount: (json['minPriceAmount'] as num?)?.toInt() ?? 0,
      maxPriceAmount: (json['maxPriceAmount'] as num?)?.toInt() ?? 0,
      currencyCode: json['currencyCode']?.toString() ?? 'VND',
      fitReason: json['fitReason']?.toString(),
      tradeoff: json['tradeoff']?.toString(),
      relationship: json['relationship']?.toString(),
      coverImageUrl: json['coverImageUrl']?.toString(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    slug,
    minPriceAmount,
    maxPriceAmount,
    currencyCode,
    fitReason,
    tradeoff,
    relationship,
    coverImageUrl,
    durationMinutes,
  ];
}

class AiSuggestedProviderEntity extends Equatable {
  final String id;
  final String displayName;
  final String? avatarUrl;
  final String? biography;
  final int experienceYears;
  final String? serviceAreaName;
  final double? distanceKm;
  final int? estimatedTravelFeeAmount;
  final bool available;
  final String providerServiceId;
  final String serviceName;
  final int priceAmount;
  final int durationMinutes;
  final String? serviceId;
  final String? fitReason;
  final double? rating;
  final int reviewCount;

  const AiSuggestedProviderEntity({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.biography,
    this.experienceYears = 0,
    this.serviceAreaName,
    required this.distanceKm,
    this.estimatedTravelFeeAmount,
    this.available = true,
    required this.providerServiceId,
    this.serviceName = 'Dịch vụ làm đẹp',
    required this.priceAmount,
    required this.durationMinutes,
    this.serviceId,
    this.fitReason,
    this.rating,
    this.reviewCount = 0,
  });

  factory AiSuggestedProviderEntity.fromJson(Map<String, dynamic> json) {
    final service = json['service'] is Map
        ? Map<String, dynamic>.from(json['service'] as Map)
        : <String, dynamic>{};
    final catalogService = service['service'] is Map
        ? Map<String, dynamic>.from(service['service'] as Map)
        : <String, dynamic>{};
    final review = json['reviewSummary'] is Map
        ? Map<String, dynamic>.from(json['reviewSummary'] as Map)
        : <String, dynamic>{};
    return AiSuggestedProviderEntity(
      id: json['id']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? 'Chuyên viên Lambe',
      avatarUrl: json['avatarUrl']?.toString(),
      biography: json['biography']?.toString(),
      experienceYears: (json['experienceYears'] as num?)?.toInt() ?? 0,
      serviceAreaName: json['serviceAreaName']?.toString(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      estimatedTravelFeeAmount: (json['estimatedTravelFeeAmount'] as num?)
          ?.toInt(),
      available: json['available'] == true,
      providerServiceId: service['id']?.toString() ?? '',
      serviceName: catalogService['name']?.toString() ?? 'Dịch vụ làm đẹp',
      priceAmount: (service['priceAmount'] as num?)?.toInt() ?? 0,
      durationMinutes: (service['durationMinutes'] as num?)?.toInt() ?? 60,
      serviceId: catalogService['id']?.toString(),
      fitReason: json['fitReason']?.toString(),
      rating: (review['averageRating'] as num?)?.toDouble(),
      reviewCount: (review['count'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
    id,
    displayName,
    avatarUrl,
    biography,
    experienceYears,
    serviceAreaName,
    distanceKm,
    estimatedTravelFeeAmount,
    available,
    providerServiceId,
    serviceName,
    priceAmount,
    durationMinutes,
    serviceId,
    fitReason,
    rating,
    reviewCount,
  ];
}

class AiCitationEntity extends Equatable {
  final String title;
  final String url;

  const AiCitationEntity({required this.title, required this.url});

  factory AiCitationEntity.fromJson(Map<String, dynamic> json) {
    return AiCitationEntity(
      title: json['title']?.toString() ?? 'Nguồn tham khảo',
      url: json['url']?.toString() ?? '',
    );
  }

  @override
  List<Object?> get props => [title, url];
}

class AiNextActionEntity extends Equatable {
  final String type;
  final String label;
  final String? targetId;

  const AiNextActionEntity({
    required this.type,
    required this.label,
    this.targetId,
  });

  factory AiNextActionEntity.fromJson(Map<String, dynamic> json) =>
      AiNextActionEntity(
        type: json['type']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        targetId: json['targetId']?.toString(),
      );

  @override
  List<Object?> get props => [type, label, targetId];
}

class AiConsultationReplyEntity extends Equatable {
  final String clientMessageId;
  final String reply;
  final String intent;
  final String nextAction;
  final String? followUpQuestion;
  final String? conversionPrompt;
  final bool degradedMode;
  final bool suggestionsExpired;
  final List<AiSuggestedServiceEntity> suggestedServices;
  final List<AiSuggestedProviderEntity> suggestedProviders;
  final List<AiNextActionEntity> nextActions;
  final List<AiCitationEntity> citations;
  final String? bookingType;
  final String? customerAddressId;
  final DateTime? scheduledAt;
  final String? selectedServiceId;
  final List<DateTime> suggestedBookingSlots;

  const AiConsultationReplyEntity({
    this.clientMessageId = '',
    required this.reply,
    required this.intent,
    required this.nextAction,
    this.followUpQuestion,
    this.conversionPrompt,
    this.degradedMode = false,
    this.suggestionsExpired = false,
    this.suggestedServices = const [],
    this.suggestedProviders = const [],
    this.nextActions = const [],
    this.citations = const [],
    this.bookingType,
    this.customerAddressId,
    this.scheduledAt,
    this.selectedServiceId,
    this.suggestedBookingSlots = const [],
  });

  factory AiConsultationReplyEntity.fromJson(Map<String, dynamic> json) {
    final booking = json['bookingContext'] is Map
        ? Map<String, dynamic>.from(json['bookingContext'] as Map)
        : <String, dynamic>{};
    return AiConsultationReplyEntity(
      clientMessageId: json['clientMessageId']?.toString() ?? '',
      reply: json['reply']?.toString() ?? '',
      intent: json['intent']?.toString() ?? 'CONSULTATION',
      nextAction: json['nextAction']?.toString() ?? 'CONTINUE_CONSULTATION',
      followUpQuestion: json['followUpQuestion']?.toString(),
      conversionPrompt: json['conversionPrompt']?.toString(),
      bookingType: booking['bookingType']?.toString(),
      customerAddressId: booking['customerAddressId']?.toString(),
      scheduledAt: DateTime.tryParse(booking['scheduledAt']?.toString() ?? '')
          ?.toLocal(),
      selectedServiceId: json['selectedServiceId']?.toString(),
      suggestedBookingSlots: json['suggestedBookingSlots'] is List
          ? (json['suggestedBookingSlots'] as List)
                .map((value) => DateTime.tryParse(value.toString())?.toLocal())
                .whereType<DateTime>()
                .toList(growable: false)
          : const [],
      degradedMode: json['degradedMode'] == true,
      suggestionsExpired: json['suggestionsExpired'] == true,
      suggestedServices: _maps(json['suggestedServices'])
          .map(AiSuggestedServiceEntity.fromJson)
          .toList(growable: false),
      suggestedProviders: _maps(json['suggestedProviders'])
          .map(AiSuggestedProviderEntity.fromJson)
          .toList(growable: false),
      nextActions: _maps(json['nextActions'])
          .where((action) => action['type'] != 'VIEW_INSPIRATION')
          .map(AiNextActionEntity.fromJson)
          .toList(growable: false),
      citations: _maps(json['citations'])
          .map(AiCitationEntity.fromJson)
          .where((item) => item.url.startsWith('https://'))
          .toList(growable: false),
    );
  }

  static Iterable<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<Map>().map(Map<String, dynamic>.from);
  }

  @override
  List<Object?> get props => [
    clientMessageId,
    reply,
    intent,
    nextAction,
    followUpQuestion,
    conversionPrompt,
    degradedMode,
    suggestionsExpired,
    suggestedServices,
    suggestedProviders,
    nextActions,
    citations,
    bookingType,
    customerAddressId,
    scheduledAt,
    selectedServiceId,
    suggestedBookingSlots,
  ];
}

class AiConsultationMessageEntity extends Equatable {
  final String id;
  final String role;
  final String text;
  final DateTime createdAt;
  final AiConsultationReplyEntity? result;
  final bool isPending;
  final bool hasError;
  final bool isRefreshingRecommendations;
  final bool recommendationsRefreshFailed;

  const AiConsultationMessageEntity({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.result,
    this.isPending = false,
    this.hasError = false,
    this.isRefreshingRecommendations = false,
    this.recommendationsRefreshFailed = false,
  });

  bool get isUser => role == 'user';

  factory AiConsultationMessageEntity.fromJson(Map<String, dynamic> json) {
    final result = json['result'];
    return AiConsultationMessageEntity(
      id: json['id']?.toString() ?? '',
      role: json['role']?.toString() ?? 'assistant',
      text: json['text']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      result: result is Map
          ? AiConsultationReplyEntity.fromJson(
              Map<String, dynamic>.from(result),
            )
          : null,
    );
  }

  AiConsultationMessageEntity copyWith({
    bool? isPending,
    bool? hasError,
    AiConsultationReplyEntity? result,
    bool? isRefreshingRecommendations,
    bool? recommendationsRefreshFailed,
  }) {
    return AiConsultationMessageEntity(
      id: id,
      role: role,
      text: text,
      createdAt: createdAt,
      result: result ?? this.result,
      isPending: isPending ?? this.isPending,
      hasError: hasError ?? this.hasError,
      isRefreshingRecommendations:
          isRefreshingRecommendations ?? this.isRefreshingRecommendations,
      recommendationsRefreshFailed:
          recommendationsRefreshFailed ?? this.recommendationsRefreshFailed,
    );
  }

  @override
  List<Object?> get props => [
    id,
    role,
    text,
    createdAt,
    result,
    isPending,
    hasError,
    isRefreshingRecommendations,
    recommendationsRefreshFailed,
  ];
}
