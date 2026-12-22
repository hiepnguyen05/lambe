import { Injectable } from '@nestjs/common';
import {
  ServiceCategoryStatus,
  ServiceStatus,
  ServiceTargetAudience,
} from '@prisma/client';
import { normalizeName } from '../../../common/utils/text-normalizer';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';

import {
  ACTIONS,
  DOMAINS,
  IMPLIED_DOMAINS,
  STOP_WORDS,
} from '../domain/service-search-aliases';

type Aliases = Record<string, string[]>;
type Budget = { min?: number; max?: number };
type Query = ReturnType<typeof parseQuery>;

export interface ServiceRecommendationOptions {
  contextTerms?: string[];
  /** Booking or price follow-ups must keep the previous service, not search the whole domain. */
  reuseContext?: boolean;
  referencePrice?: number;
  /** Allows concrete model service terms to resolve on short contextual turns (e.g. "Gợi ý dịch vụ cho tôi"). */
  allowContextualModelTerms?: boolean;
  /** A direct catalog check may list services in the requested category. */
  allowCategoryMatches?: boolean;
  allowAlternatives?: boolean;
  proposedAlternatives?: {
    serviceName: string;
    relationship: 'ALTERNATIVE' | 'RELATED';
    fitReason: string;
    tradeoff?: string;
  }[];
  rememberedBudget?: Budget;
  rememberedExclusions?: string[];
}

export type RecommendationRelationship = 'EXACT' | 'ALTERNATIVE' | 'RELATED';

export interface ServiceRecommendation {
  id: string;
  name: string;
  slug: string;
  minPriceAmount: number;
  maxPriceAmount: number;
  currencyCode: string;
  description?: string;
  coverImageUrl?: string;
  durationMinutes?: number;
  relationship?: RecommendationRelationship;
  fitReason?: string;
  tradeoff?: string;
}

function words(text: string): string {
  return normalizeName(text)
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

function containsPhrase(text: string, phrase: string): boolean {
  return (' ' + text + ' ').includes(' ' + phrase + ' ');
}

function labels(text: string, aliases: Aliases): string[] {
  return Object.keys(aliases).filter((key) =>
    aliases[key].some((alias) => containsPhrase(text, alias)),
  );
}

function intersects(a: string[], b: string[]): boolean {
  return a.some((value) => b.includes(value));
}

function parseQuery(text: string) {
  const phrase = words(text);
  const actions = labels(phrase, ACTIONS);
  const domains = labels(phrase, DOMAINS);
  if (!domains.length) {
    domains.push(
      ...new Set(
        actions.map((action) => IMPLIED_DOMAINS[action]).filter(Boolean),
      ),
    );
    if (actions.includes('removal') && containsPhrase(phrase, 'gel'))
      domains.push('nail');
  }
  return {
    phrase,
    tokens: [...new Set(phrase.split(' '))].filter(
      (token) =>
        (token.length >= 3 || ['mi', 'da', 'nu'].includes(token)) &&
        /^[a-z]+$/.test(token) &&
        !STOP_WORDS.has(token),
    ),
    domains,
    actions,
    audience: ['nam', 'nu', 'tre em', 'be trai', 'be gai'].filter((token) =>
      containsPhrase(phrase, token),
    ),
  };
}

function enrichCandidateQuery(
  candidate: Query,
  categoryNormalizedName?: string | null,
  targetAudience?: ServiceTargetAudience | null,
): Query {
  const domains = candidate.domains.length
    ? candidate.domains
    : categoryNormalizedName
      ? labels(words(categoryNormalizedName), DOMAINS)
      : [];
  const audience = [...candidate.audience];
  if (!audience.length) {
    if (targetAudience === ServiceTargetAudience.MEN) audience.push('nam');
    else if (targetAudience === ServiceTargetAudience.WOMEN)
      audience.push('nu');
  }
  return { ...candidate, domains, audience };
}

function isExplicit(query: Query): boolean {
  return query.domains.length > 0 || query.actions.length > 0;
}

function isSpecific(query: Query): boolean {
  return (
    query.actions.length > 0 ||
    query.domains.some((domain) =>
      ['makeup', 'massage', 'skin', 'waxing'].includes(domain),
    )
  );
}

// Never let a model term for another category or operation override the user.
function compatible(query: Query, candidate: Query): boolean {
  const parts = (value: Query) =>
    value.domains.includes('nail')
      ? ['tay', 'chan'].filter((part) => containsPhrase(value.phrase, part))
      : [];
  const queryParts = parts(query);
  const candidateParts = parts(candidate);
  const requestsGuest =
    /\b(?:di dam cuoi|du dam cuoi|du tiec|di tiec|khach moi|dam tang)\b/.test(
      query.phrase,
    ) && !/\b(?:toi la co dau|minh la co dau|lam co dau)\b/.test(query.phrase);
  return (
    (!queryParts.length ||
      !candidateParts.length ||
      intersects(queryParts, candidateParts)) &&
    !(requestsGuest && candidate.actions.includes('bridal')) &&
    (!query.domains.length || intersects(query.domains, candidate.domains)) &&
    (!query.actions.length || intersects(query.actions, candidate.actions)) &&
    (!query.audience.length ||
      !candidate.audience.length ||
      intersects(query.audience, candidate.audience))
  );
}

function relevance(query: Query, candidate: Query, modelTerm = false): number {
  if (!isExplicit(query) || !compatible(query, candidate)) return 0;
  if (query.phrase === candidate.phrase) return 40;
  if (!modelTerm && containsPhrase(query.phrase, candidate.phrase)) return 30;
  // Extra words in a model service name are meaningful (e.g. 'tự nhiên',
  // 'dưỡng sinh'). A shared category must not match a different style.
  const categoryWords = new Set(
    [
      ...query.domains.flatMap((domain) => (DOMAINS as Aliases)[domain]),
      ...query.actions.flatMap((action) => (ACTIONS as Aliases)[action]),
      ...query.audience,
    ].flatMap((phrase) => phrase.split(' ')),
  );
  const details = query.tokens.filter((token) => !categoryWords.has(token));
  if (details.length && (modelTerm || !query.actions.length)) {
    const matchesDetails = modelTerm
      ? details.every((token) => candidate.tokens.includes(token))
      : details.some((token) => candidate.tokens.includes(token));
    if (!matchesDetails) return 0;
  }
  if (containsPhrase(query.phrase, candidate.phrase)) return 30;
  const overlap = query.tokens.filter((token) =>
    candidate.tokens.includes(token),
  ).length;
  // A shared operation is a strong signal; a shared category alone is not.
  if (query.actions.length) return 15 + overlap * 3;
  if (overlap >= 2) return 10 + overlap * 3;
  return isSpecific(query) && intersects(query.domains, candidate.domains)
    ? 8 + overlap
    : 0;
}

const AMOUNT = String.raw`\d+(?:[.,]\d+)*(?:\s*(?:trieu|tr|nghin|ngan|k|vnd|dong|d)(?:\s*\d{1,3})?)?`;
const UNIT = /(?:trieu|tr|nghin|ngan|k|vnd|dong|d)/;

function amountVnd(text: string, inheritedUnit = ''): number | undefined {
  const match = text
    .trim()
    .match(
      /^(\d+(?:[.,]\d+)*)(?:\s*(trieu|tr|nghin|ngan|k|vnd|dong|d)(?:\s*(\d{1,3}))?)?$/,
    );
  if (!match) return undefined;
  const [, raw, unit = inheritedUnit, fraction] = match;
  const grouped = /^\d{1,3}(?:[.,]\d{3})+$/.test(raw);
  const number = Number(
    grouped ? raw.replace(/[.,]/g, '') : raw.replace(',', '.'),
  );
  const multiplier = /^(trieu|tr)$/.test(unit)
    ? 1_000_000
    : /^(nghin|ngan|k)$/.test(unit)
      ? 1_000
      : 1;
  const value = Math.round(
    (number + (fraction ? Number('0.' + fraction) : 0)) * multiplier,
  );
  return value >= 10_000 && value <= 100_000_000 ? value : undefined;
}

function extractConstraints(message: string) {
  let text = normalizeName(message);
  const budget: Budget = {};
  text = text.replace(
    new RegExp(
      String.raw`(?:\btu\s+)?(${AMOUNT})\s*(?:den|toi|-)\s*(${AMOUNT})(?![a-z0-9])`,
      'g',
    ),
    (match: string, from: string, to: string) => {
      const min = amountVnd(from, to.match(UNIT)?.[0]);
      const max = amountVnd(to);
      if (min === undefined || max === undefined) return match;
      budget.min = min;
      budget.max = max;
      return ' ';
    },
  );
  text = text.replace(
    new RegExp(
      String.raw`\b(duoi|toi da|khong qua|khong vuot qua|tren|toi thieu|tam|khoang|ngan sach|budget)\s+(${AMOUNT})(?![a-z0-9])`,
      'g',
    ),
    (match: string, condition: string, amount: string) => {
      const value = amountVnd(amount);
      if (value === undefined) return match;
      if (condition === 'tren' || condition === 'toi thieu') budget.min = value;
      else budget.max = value;
      return ' ';
    },
  );
  text = text.replace(
    new RegExp(String.raw`(${AMOUNT})\s*(?:do lai|tro xuong|quay dau)\b`, 'g'),
    (match: string, amount: string) => {
      const value = amountVnd(amount);
      if (value === undefined) return match;
      budget.max = value;
      return ' ';
    },
  );
  const negated: Query[] = [];
  // Match normalized Vietnamese so word boundaries work for accented input.
  text = text.replace(
    /\bkhong\s+(?:(?:muon|can|thich|chon|lam)\s+)?([^,.!?;]+?)(?=\s+(?:ma chi|nhung|thay vao do|chi muon|chi)\b|[,.;!?]|$)/g,
    (match: string, clause: string) => {
      // Missing supplies are a constraint on self-care, not a rejected service.
      if (/^(?:biet|ro|qua|the|co|mang|dem|cam)\b/.test(clause)) return match;
      if (/^(?:toi|minh|em|chi|anh) (?:muon|can|thich|doi sang)\b/.test(clause))
        return match;
      const exclusions = clause
        .split(/\s+(?:va|hay|hoac|voi)\s+|\//)
        .map(parseQuery)
        .filter(isExplicit);
      if (!exclusions.length) return match;
      negated.push(...exclusions);
      return ' ';
    },
  );
  return { query: parseQuery(text), budget, negated };
}

function excludes(negated: Query[], candidate: Query): boolean {
  return negated.some((query) => compatible(query, candidate));
}

function isOccasion(message: string): boolean {
  return /\b(?:di date|hen ho|du tiec|di tiec|tiec toi|dam cuoi|an cuoi|tiec cuoi|co dau|chu re|an hoi|ky yeu|tot nghiep|thu gian|di su kien|su kien|di lam|van phong|di choi|chup anh|phong van|du lich|cuoi tuan|sau gio lam)\b/.test(
    words(message),
  );
}

export function parseConsultationRequest(text: string) {
  const { query, budget, negated } = extractConstraints(text);
  return {
    text,
    query,
    budget,
    negated,
    explicit: isExplicit(query),
    hasBudget: budget.min !== undefined || budget.max !== undefined,
    exclusions: negated.map((item) => item.phrase),
  };
}

export type ConsultationRequest = ReturnType<typeof parseConsultationRequest>;

export function sameConsultationTopic(
  { query: current, explicit }: ConsultationRequest,
  previousNames: string[],
): boolean {
  return (
    !explicit ||
    previousNames.some((name) => {
      const previous = parseQuery(name);
      return (
        intersects(current.domains, previous.domains) ||
        intersects(current.actions, previous.actions)
      );
    })
  );
}

/** Scope the prompt catalog to the customer's current topic, not global sort order. */
export function consultationCatalogTokens(
  { query: latest }: ConsultationRequest,
  previousNames: string[] = [],
): string[] {
  const selected = latest.domains.length
    ? [latest]
    : previousNames.map(parseQuery);
  const categories = selected.flatMap((query) => query.domains);
  if (!categories.length) return [];
  return [
    ...new Set(categories.flatMap((domain) => (DOMAINS as Aliases)[domain])),
  ].slice(0, 24);
}

export function isServiceFollowUp({
  text,
  hasBudget,
  negated,
}: ConsultationRequest): boolean {
  return (
    hasBudget ||
    negated.length > 0 ||
    /\b(?:re hon|gia thap hon|loai nao khac|kieu khac|dich vu (?:nay|do|tren)|gia bao nhieu|bao nhieu tien|gan vi tri hien tai|dat kieu gi|dat the nao|dat nhu the nao|lam sao de dat|cach dat|dat lich the nao|dat lich kieu gi)\b/.test(
      words(text),
    ) ||
    /^(?:gia|chi phi|bao gia|tim tho|tim chuyen vien|tim giup|tim di)$/.test(
      words(text),
    )
  );
}

function matchesBudget(
  item: { minPriceAmount: number; maxPriceAmount: number },
  budget: Budget,
): boolean {
  if (budget.min === undefined && budget.max === undefined) return true;
  // An unknown or partially over-budget range is not a confirmed match.
  return (
    item.minPriceAmount > 0 &&
    item.maxPriceAmount >= item.minPriceAmount &&
    (budget.min === undefined || item.minPriceAmount >= budget.min) &&
    (budget.max === undefined || item.maxPriceAmount <= budget.max)
  );
}

function searchTokens(queries: Query[]): string[] {
  return [
    ...new Set(
      queries.flatMap((query) =>
        query.actions.length
          ? query.actions.flatMap((action) => (ACTIONS as Aliases)[action])
          : query.domains.flatMap((domain) => (DOMAINS as Aliases)[domain]),
      ),
    ),
  ].slice(0, 24);
}

@Injectable()
export class AiRecommendationsService {
  constructor(private readonly prisma: PrismaService) {}

  async services(
    terms: string[],
    request: string | ConsultationRequest,
    options?: ServiceRecommendationOptions,
  ): Promise<ServiceRecommendation[]> {
    const parsed =
      typeof request === 'string' ? parseConsultationRequest(request) : request;
    const { query, text: message, explicit, hasBudget } = parsed;
    const budget = { ...parsed.budget };
    const negated = [...parsed.negated];
    if (
      budget.min === undefined &&
      budget.max === undefined &&
      options?.rememberedBudget
    )
      Object.assign(budget, options.rememberedBudget);
    if (options?.rememberedExclusions?.length && !negated.length)
      negated.push(
        ...options.rememberedExclusions.map(parseQuery).filter(isExplicit),
      );
    const context = (options?.contextTerms ?? [])
      .map(parseQuery)
      .filter(isExplicit);
    const reuse = !explicit && options?.reuseContext && context.length > 0;
    const refine =
      !explicit &&
      context.length > 0 &&
      (hasBudget ||
        parsed.negated.length > 0 ||
        /\b(?:re hon|gia thap hon|loai nao khac|kieu khac)\b/.test(
          words(message),
        ));
    const scope = explicit ? [query] : refine || reuse ? context : [];
    const cheaper = /\b(?:re hon|gia thap hon)\b/.test(words(message));
    if (cheaper && !explicit && refine) {
      if (!options?.referencePrice) return [];
      budget.max = Math.min(budget.max ?? Infinity, options.referencePrice - 1);
    }
    const model = terms
      .map(parseQuery)
      .filter(isSpecific)
      .filter((term) => !excludes(negated, term))
      .filter((term) =>
        scope.length
          ? scope.some((request) => compatible(request, term))
          : isOccasion(query.phrase) ||
            Boolean(options?.allowContextualModelTerms) ||
            !message.trim(),
      );
    if (!scope.length && !model.length) return [];

    const exactContext = reuse && !refine;
    const active = exactContext
      ? context
      : [...scope, ...model].filter(isExplicit);
    const tokens = searchTokens(active);
    if (!tokens.length) return [];
    const candidates = await this.prisma.service.findMany({
      where: {
        status: ServiceStatus.ACTIVE,
        category: { status: ServiceCategoryStatus.ACTIVE },
        ...(budget.min !== undefined || budget.max !== undefined
          ? {
              minPriceAmount: {
                gt: 0,
                ...(budget.min !== undefined ? { gte: budget.min } : {}),
              },
              ...(budget.max !== undefined
                ? { maxPriceAmount: { lte: budget.max } }
                : {}),
            }
          : {}),
        OR: tokens.map((token) => ({ normalizedName: { contains: token } })),
      },
      select: {
        id: true,
        name: true,
        slug: true,
        normalizedName: true,
        minPriceAmount: true,
        maxPriceAmount: true,
        currencyCode: true,
        description: true,
        coverImageUrl: true,
        defaultDurationMinutes: true,
        targetAudience: true,
        category: { select: { normalizedName: true } },
      },
      orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }],
      take: 100,
    });
    const ranked = candidates
      .flatMap((item) => {
        if (!matchesBudget(item, budget)) return [];
        const candidate = enrichCandidateQuery(
          parseQuery(item.name || item.normalizedName),
          item.category?.normalizedName,
          item.targetAudience,
        );
        if (excludes(negated, candidate)) return [];
        if (exactContext) {
          const index = context.findIndex(
            (term) => term.phrase === candidate.phrase,
          );
          return index < 0
            ? []
            : [
                {
                  item,
                  score: 100 - index,
                  directScore: 100,
                  modelScore: 0,
                  modelOrder: index,
                },
              ];
        }
        if (scope.length && !scope.some((term) => compatible(term, candidate)))
          return [];
        const directScore = Math.max(
          0,
          ...scope.map((term) => relevance(term, candidate)),
          options?.allowCategoryMatches &&
            scope.some(
              (term) =>
                !term.actions.length && compatible(term, candidate),
            )
            ? 1
            : 0,
        );
        const modelScores = model.map((term) =>
          relevance(term, candidate, true),
        );
        const modelScore = Math.max(0, ...modelScores);
        const modelOrder = modelScores.findIndex((score) => score > 0);
        // For vague category enquiries, only concrete model matches may produce cards.
        if (!directScore && !modelScore) return [];
        return [
          {
            item,
            score: directScore * 2 + modelScore,
            directScore,
            modelScore,
            modelOrder: modelOrder < 0 ? Number.MAX_SAFE_INTEGER : modelOrder,
          },
        ];
      })
      .sort(
        (a, b) =>
          b.score - a.score ||
          a.modelOrder - b.modelOrder ||
          a.item.id.localeCompare(b.item.id),
      );
    const resolvedModel = ranked.some(({ modelScore }) => modelScore > 0);
    const exact = ranked
      .filter(
        ({ directScore, modelScore }) =>
          !resolvedModel || directScore >= 30 || modelScore > 0,
      )
      .slice(0, 3)
      .map(
        ({
          item: {
            id,
            name,
            slug,
            minPriceAmount,
            maxPriceAmount,
            currencyCode,
            description,
            coverImageUrl,
            defaultDurationMinutes,
          },
        }) => ({
          id,
          name,
          slug,
          minPriceAmount,
          maxPriceAmount,
          currencyCode,
          ...(description ? { description } : {}),
          ...(coverImageUrl ? { coverImageUrl } : {}),
          ...(defaultDurationMinutes
            ? { durationMinutes: defaultDurationMinutes }
            : {}),
        }),
      );
    if (
      exact.length ||
      !options?.allowAlternatives ||
      !explicit ||
      negated.length ||
      cheaper
    )
      return exact;
    return this.findAlternatives(query, budget, options.proposedAlternatives);
  }

  private async findAlternatives(
    query: Query,
    budget: Budget,
    proposedAlternatives: ServiceRecommendationOptions['proposedAlternatives'],
  ): Promise<ServiceRecommendation[]> {
    // Do not relax action matching globally. Only bridge a known temporary goal;
    // a different technique is not equivalent to a permanent result.
    const shortOccasion =
      /\b(?:hom nay|toi nay|ngay mai|di tiec|du tiec|tiec toi|chup anh|di date|hen ho|su kien|cuoi tuan)\b/.test(
        query.phrase,
      );
    // A negated durability requirement is not a request for a lasting result.
    const durabilityPhrase = query.phrase.replace(
      /\bkhong\s+(?:nhat thiet\s+|can\s+|yeu cau\s+)(?:phai\s+)?(?:giu nep lau(?: dai)?|lau dai|vinh vien|nhieu thang|ben lau)\b/g,
      '',
    );
    const durable =
      /\b(?:lau dai|vinh vien|giu nep lau|nhieu thang|ben lau|khong muon tao kieu|khong muon nhiet)\b/.test(
        durabilityPhrase,
      );
    const hairStyle =
      query.domains.includes('hair') &&
      query.actions.includes('curl') &&
      shortOccasion &&
      !durable;
    if (hairStyle) {
      const alternatives = await this.services(
        [],
        ['tạo kiểu tóc', ...query.audience].join(' '),
        { allowAlternatives: false },
      );
      const matched = alternatives
        .filter((item) => matchesBudget(item, budget))
        .slice(0, 1)
        .map((item) => ({
          ...item,
          relationship: 'ALTERNATIVE' as const,
          fitReason:
            'Nếu mục tiêu là mái tóc đẹp cho dịp sắp tới, tạo kiểu tóc có thể giúp bạn thử dáng sóng mà không cần uốn lâu dài.',
          tradeoff: 'Tạo kiểu tạm thời không thay thế uốn tóc lâu dài.',
        }));
      if (matched.length) return matched;
    }
    // Other model-proposed alternatives must be exact catalog names, preserve domain,
    // body area, audience and exclusions, and explicitly explain how they differ.
    if (durable || !query.domains.length) return [];
    const proposals = (proposedAlternatives ?? [])
      .filter((candidate) => candidate.fitReason && candidate.tradeoff)
      .slice(0, 2);
    const result: ServiceRecommendation[] = [];
    const domainScope = { ...query, actions: [] };
    for (const proposal of proposals) {
      const candidate = parseQuery(proposal.serviceName);
      if (
        !compatible(domainScope, candidate) ||
        !intersects(query.domains, candidate.domains)
      )
        continue;
      // For a different operation, never call it equivalent: keep the relationship explicit.
      const exactMatches = await this.services([], proposal.serviceName, {
        allowAlternatives: false,
      });
      const resolved = exactMatches.find(
        (item) =>
          words(item.name) === candidate.phrase && matchesBudget(item, budget),
      );
      if (resolved)
        result.push({
          ...resolved,
          relationship: proposal.relationship,
          fitReason: proposal.fitReason,
          tradeoff: proposal.tradeoff,
        });
    }
    return result.slice(0, 2);
  }
}
