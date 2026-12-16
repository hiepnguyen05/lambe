export type TargetAudience = 'ALL' | 'FEMALE' | 'MALE';

export interface PublicCategory {
  id: string;
  code: string;
  name: string;
  slug: string;
  description: string | null;
  iconUrl: string | null;
  coverImageUrl: string | null;
  sortOrder: number;
}

export interface PublicService {
  id: string;
  code: string;
  name: string;
  slug: string;
  description: string | null;
  iconUrl: string | null;
  coverImageUrl: string | null;
  minPriceAmount: number;
  maxPriceAmount: number;
  currencyCode: string;
  defaultDurationMinutes: number | null;
  targetAudience: string;
  requiresCertificate: boolean;
  minPortfolioImages: number;
  minExperienceYears: number;
  sortOrder: number;
  category: {
    id: string;
    code: string;
    name: string;
    slug: string;
  };
}

export interface PublicListResponse<T> {
  success: boolean;
  data: T[];
}
