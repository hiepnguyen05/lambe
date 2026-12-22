import type { BookingType, Prisma } from '@prisma/client';
import type { ServiceRecommendation } from './ai-recommendations.service';
import type { ConsultationProvider } from '../domain/provider-recommendation.policy';

export type AiConsultationIntent =
  'CONSULTATION' | 'PROVIDER_SEARCH' | 'PRICE_INQUIRY' | 'OUT_OF_SCOPE';

export type AiConsultationNextAction =
  | 'CONTINUE_CONSULTATION'
  | 'OFFER_PROVIDER_SEARCH'
  | 'REQUEST_LOCATION'
  | 'REQUEST_BOOKING_TIME'
  | 'SHOW_PROVIDERS';

export type AiActionType =
  | 'VIEW_INSPIRATION'
  | 'VIEW_SERVICE'
  | 'FIND_PROVIDER'
  | 'CREATE_QUOTE'
  | 'SELECT_ADDRESS'
  | 'SELECT_BOOKING_TIME';

export interface AiAction {
  type: AiActionType;
  label: string;
  targetId?: string;
}

export interface AiConsultationResult {
  clientMessageId: string;
  reply: string;
  intent: AiConsultationIntent;
  suggestedServices: ServiceRecommendation[];
  selectedServiceId?: string;
  suggestedBookingSlots?: string[];
  bookingContext?: {
    customerAddressId?: string;
    bookingType?: BookingType;
    scheduledAt?: string;
  };
  consultationContext?: {
    serviceNames: string[];
    offeredServiceIds?: string[];
    referencePrice?: number;
    budget: { min?: number; max?: number };
    exclusions?: string[];
    paused: boolean;
    safetyHold?: boolean;
  };
  suggestedProviders: ConsultationProvider[];
  suggestedPosts: { id: string }[]; // Older stored replies can contain retired post references.
  nextActions: AiAction[];
  followUpQuestion: string | null;
  conversionPrompt: string | null;
  nextAction: AiConsultationNextAction;
  degradedMode: boolean;
  citations: { title: string; url: string }[];
  suggestionsExpired?: boolean;
}

function isObject(value: Prisma.JsonValue): value is Prisma.JsonObject {
  return Boolean(value && typeof value === 'object' && !Array.isArray(value));
}

function objectList(value: Prisma.JsonValue | undefined): Prisma.JsonObject[] {
  return Array.isArray(value) ? value.filter(isObject) : [];
}

// Normalize collections from older saved replies in one place. Keep the wire fields the client already knows.
export function readConsultationResult(
  value: Prisma.JsonValue | undefined,
): AiConsultationResult | null {
  if (value === undefined || !isObject(value)) return null;
  const result = { ...value };
  if (value.suggestedServices !== undefined) {
    result.suggestedServices = objectList(value.suggestedServices).filter(
      (service) => typeof service.id === 'string',
    );
  }
  if (value.suggestedProviders !== undefined) {
    result.suggestedProviders = objectList(value.suggestedProviders).filter(
      (provider) => typeof provider.id === 'string',
    );
  }
  if (value.suggestedPosts !== undefined) {
    result.suggestedPosts = objectList(value.suggestedPosts).filter(
      (post) => typeof post.id === 'string',
    );
  }
  if (value.nextActions !== undefined) {
    result.nextActions = objectList(value.nextActions).filter(
      (action) => typeof action.type === 'string',
    );
  }
  return result as unknown as AiConsultationResult;
}
