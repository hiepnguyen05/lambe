import { Prisma, ServiceCategoryStatus, ServiceStatus } from '@prisma/client';
import { normalizeName } from '../../../common/utils/text-normalizer';
import {
  AiRecommendationsService,
  parseConsultationRequest,
} from './ai-recommendations.service';

function item(id: string, name: string, min = 100000, max = 200000) {
  return {
    id,
    name,
    slug: id,
    normalizedName: normalizeName(name),
    minPriceAmount: min,
    maxPriceAmount: max,
    currencyCode: 'VND',
  };
}

const catalog = [
  item('cut-men', 'Cắt tóc nam'),
  item('cut-women', 'Cắt tóc nữ', 150000, 250000),
  item('cut-premium', 'Cắt tóc nam cao cấp', 350000, 500000),
  item('dye', 'Nhuộm tóc', 500000, 900000),
  item('curl', 'Uốn tóc', 400000, 800000),
  item('style', 'Tạo kiểu tóc dự tiệc'),
  item('makeup-party', 'Trang điểm dự tiệc', 200000, 300000),
  item('makeup-bridal', 'Trang điểm cô dâu', 1000000, 1600000),
  item('makeup-natural', 'Trang điểm tự nhiên', 200000, 300000),
  item('gel', 'Sơn gel tay', 70000, 150000),
  item('remove-gel', 'Tháo gel', 50000, 80000),
  item('massage', 'Massage thư giãn', 200000, 350000),
  item('unpriced', 'Cắt tóc nam tư vấn', 0, 0),
];

const extendedCatalog = [
  ...catalog,
  item('nail-design', 'Úp Móng & Thiết Kế Nail', 200000, 800000),
  item('nail-care', 'Cắt Da & Chăm Sóc Móng', 60000, 200000),
  item('wash-herbal', 'Gội Đầu Dưỡng Sinh', 120000, 500000),
  item('hair-repair', 'Phục Hồi Tóc Chuyên Sâu', 200000, 1500000),
  item('skin-care', 'Chăm Sóc Da Mặt Chuyên Sâu', 250000, 1200000),
  item('massage-neck', 'Massage Trị Liệu Cổ Vai Gáy', 150000, 600000),
  item('lash', 'Nối Mi Tự Nhiên', 150000, 400000),
  item('wax', 'Triệt Lông Toàn Thân', 200000, 900000),
];

describe('AiRecommendationsService', () => {
  const prisma = {
    service: { findMany: jest.fn() },
  };
  const service = new AiRecommendationsService(prisma as never);

  beforeEach(() => {
    jest.resetAllMocks();
    prisma.service.findMany.mockResolvedValue(catalog);
  });

  it('offers temporary styling as an explicitly different alternative for an event', async () => {
    prisma.service.findMany.mockResolvedValue([
      item('style', 'Tạo kiểu tóc dự tiệc'),
    ]);
    const result = await service.services(
      [],
      'Tôi muốn uốn tóc đi tiệc tối nay',
      { allowAlternatives: true },
    );
    expect(result).toEqual([
      expect.objectContaining({
        id: 'style',
        relationship: 'ALTERNATIVE',
        tradeoff: expect.stringContaining('không thay thế') as unknown,
      }),
    ]);
  });

  it('does not substitute temporary styling for a lasting result', async () => {
    prisma.service.findMany.mockResolvedValue([
      item('style', 'Tạo kiểu tóc dự tiệc'),
    ]);
    expect(
      await service.services([], 'Tôi muốn uốn tóc lâu dài, tối nay đi tiệc', {
        allowAlternatives: true,
      }),
    ).toEqual([]);
  });

  it('keeps the temporary option when the customer explicitly does not need a lasting result', async () => {
    prisma.service.findMany.mockResolvedValue([
      item('style', 'Tạo kiểu tóc nữ'),
    ]);
    const result = await service.services(
      ['Tạo kiểu tóc nữ'],
      'Mình muốn uốn tóc đi tiệc tối nay, chỉ cần đẹp một buổi, không nhất thiết giữ nếp lâu.',
      { allowAlternatives: true },
    );
    expect(result).toEqual([
      expect.objectContaining({ id: 'style', relationship: 'ALTERNATIVE' }),
    ]);
  });

  it('rejects even model-proposed temporary cards against a lasting requirement', async () => {
    prisma.service.findMany.mockResolvedValue([
      item('style', 'Tạo kiểu tóc nữ'),
      item('cut', 'Cắt tóc nữ'),
    ]);
    expect(
      await service.services(
        ['Tạo kiểu tóc nữ'],
        'Mình muốn uốn tóc lâu dài, không muốn tạo kiểu mỗi ngày, không cần cắt.',
        {
          allowAlternatives: true,
          proposedAlternatives: [
            {
              serviceName: 'Tạo kiểu tóc nữ',
              relationship: 'ALTERNATIVE',
              fitReason: 'Tạo sóng tóc.',
              tradeoff: 'Chỉ giữ nếp tạm.',
            },
          ],
        },
      ),
    ).toEqual([]);
  });

  it('does not substitute a pedicure for a manicure', async () => {
    prisma.service.findMany.mockResolvedValue([item('feet', 'Sơn gel chân')]);
    expect(
      await service.services(['Sơn gel chân'], 'Tôi muốn sơn gel tay', {
        allowAlternatives: true,
      }),
    ).toEqual([]);
  });

  it('resolves only active catalog services by normalized name', async () => {
    prisma.service.findMany.mockResolvedValue([
      {
        id: 'hair',
        name: 'Cắt tóc nam',
        slug: 'hair',
        normalizedName: 'cat toc nam',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        currencyCode: 'VND',
      },
    ]);
    const result = await service.services(['Cắt tóc nam'], 'Tư vấn đi date');
    expect(result).toEqual([
      {
        id: 'hair',
        name: 'Cắt tóc nam',
        slug: 'hair',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        currencyCode: 'VND',
      },
    ]);
    const calls = prisma.service.findMany.mock.calls as unknown as [
      Prisma.ServiceFindManyArgs,
    ][];
    const query = calls[0][0];
    expect(query.where?.status).toBe(ServiceStatus.ACTIVE);
    expect(query.where?.category).toEqual({
      status: ServiceCategoryStatus.ACTIVE,
    });
    expect(query.where?.OR).toContainEqual({
      normalizedName: { contains: 'cat' },
    });
    expect(query.where?.OR).not.toContainEqual({
      normalizedName: { contains: 'toc' },
    });
    expect(query.take).toBe(100);
  });

  it.each([
    'Xin chào',
    'Cảm ơn',
    'Tôi muốn làm đẹp',
    'Có dịch vụ gì?',
    'Tôi muốn sửa máy tính',
  ])(
    'does not query the catalog for vague or unrelated requests even with model terms: %s',
    async (message) => {
      expect(
        await service.services(['Cắt tóc nam', 'Massage'], message),
      ).toEqual([]);
      expect(prisma.service.findMany).not.toHaveBeenCalled();
    },
  );

  it('excludes unrelated operations sharing a category or occasion', async () => {
    const result = await service.services(
      ['Cắt tóc nam', 'Nhuộm tóc', 'Trang điểm dự tiệc'],
      'Tôi muốn cắt tóc nam đi dự tiệc',
    );
    expect(result.length).toBeGreaterThan(0);
    expect(result.length).toBeLessThanOrEqual(3);
    expect(result.every((row) => row.name.startsWith('Cắt tóc nam'))).toBe(
      true,
    );
    expect(result[0].id).toBe('cut-men');
  });

  it('uses concrete model terms for a broad category, including synonyms', async () => {
    const result = await service.services(
      ['Sơn gel', 'Massage'],
      'Tôi muốn làm nail',
    );
    expect(result.map((row) => row.id)).toEqual(['gel']);
  });

  it('does not suggest bridal makeup for party makeup', async () => {
    const result = await service.services(
      ['Trang điểm cô dâu'],
      'Trang điểm dự tiệc',
    );
    expect(result.map((row) => row.id)).toEqual(['makeup-party']);
  });

  it('only returns a service matching the style selected by the model', async () => {
    const result = await service.services(
      ['Trang điểm tự nhiên'],
      'Tôi muốn trang điểm nhẹ nhàng',
    );
    expect(result.map((row) => row.id)).toEqual(['makeup-natural']);
  });

  it.each(['dưới 300k', 'không quá 300.000đ', 'từ 100 đến 300k'])(
    'keeps the full price range within the explicit budget: %s',
    async (budget) => {
      const result = await service.services([], 'Cắt tóc nam ' + budget);
      expect(result.map((row) => row.id)).toEqual(['cut-men']);
    },
  );

  it('honors Vietnamese negation and contrast even when the model proposes excluded services', async () => {
    const result = await service.services(
      ['Nhuộm tóc', 'Uốn tóc', 'Cắt tóc nam'],
      'Không uốn và nhuộm tóc mà chỉ cắt tóc nam',
    );
    expect(result.length).toBeGreaterThan(0);
    expect(result.every((row) => row.name.startsWith('Cắt tóc nam'))).toBe(
      true,
    );
  });

  it('distinguishes missing makeup supplies from declining makeup service', async () => {
    const message = parseConsultationRequest(
      'Mình không mang đồ trang điểm vào đây',
    );
    const serviceQuery = parseConsultationRequest('Trang điểm dự tiệc');
    expect(message.exclusions).toEqual([]);
    expect(
      (
        await service.services([], {
          ...message,
          query: serviceQuery.query,
          explicit: true,
        })
      ).map((row) => row.id),
    ).toEqual(['makeup-party']);
    expect(
      parseConsultationRequest('Không muốn trang điểm').exclusions,
    ).toEqual(['trang diem']);
  });

  it('does not fall back to unrelated services when no price matches', async () => {
    expect(await service.services(['Massage'], 'Nhuộm tóc dưới 100k')).toEqual(
      [],
    );
  });

  it('uses previous context only for a real follow-up', async () => {
    const context = {
      contextTerms: ['Cắt tóc nam cao cấp'],
      referencePrice: 350000,
    };
    expect(
      (
        await service.services(
          ['Sơn gel'],
          'Có loại nào rẻ hơn không?',
          context,
        )
      ).map((row) => row.id),
    ).toEqual(['cut-men']);
    expect(
      (
        await service.services(['Cắt tóc nam'], 'Tôi muốn massage', context)
      ).map((row) => row.id),
    ).toEqual(['massage']);
    expect(
      await service.services(['Cắt tóc nam'], 'Xin chào', context),
    ).toEqual([]);
  });

  it('keeps the exact prior service for a provider continuation', async () => {
    const result = await service.services(
      [],
      'Tìm chuyên viên phù hợp cho dịch vụ này',
      { contextTerms: ['Cắt tóc nam cao cấp'], reuseContext: true },
    );
    expect(result.map((row) => row.id)).toEqual(['cut-premium']);
  });

  it('does not replace a previously selected inactive service with another service', async () => {
    prisma.service.findMany.mockResolvedValue([catalog[0]]);
    expect(
      await service.services([], 'Tìm chuyên viên phù hợp cho dịch vụ này', {
        contextTerms: ['Cắt tóc nam cao cấp'],
        reuseContext: true,
      }),
    ).toEqual([]);
  });

  it('matches nail extensions and nail art services from Vietnamese user phrases', async () => {
    prisma.service.findMany.mockResolvedValue(extendedCatalog);
    const result = await service.services(
      [],
      'Mình muốn úp móng và vẽ nail đính đá',
    );
    expect(result.map((row) => row.id)).toEqual(['nail-design']);
  });

  it('matches neck and shoulder massage when user describes pain without saying massage', async () => {
    prisma.service.findMany.mockResolvedValue(extendedCatalog);
    const result = await service.services([], 'Đau mỏi cổ vai gáy quá');
    expect(result.map((row) => row.id)).toEqual(['massage-neck']);
  });

  it('matches facial care from skin concerns and model terms', async () => {
    prisma.service.findMany.mockResolvedValue(extendedCatalog);
    const result = await service.services(
      ['Chăm sóc da mặt'],
      'Da dầu nhiều mụn ẩn nên làm gì?',
    );
    expect(result.map((row) => row.id)).toEqual(['skin-care']);
  });

  it('matches hairstyle style names and office occasions using concrete model terms', async () => {
    prisma.service.findMany.mockResolvedValue(extendedCatalog);
    const hair = await service.services(
      ['Cắt tóc nam'],
      'Mặt tròn hợp Side Part hay Layer hơn?',
    );
    expect(hair.map((row) => row.id)).toContain('cut-men');

    const nail = await service.services(
      ['Sơn gel'],
      'Gợi ý mẫu nhẹ nhàng đi làm văn phòng',
    );
    expect(nail.map((row) => row.id)).toEqual(['gel']);
  });

  it('matches combo cut & wash services and inherits missing domain/audience from category metadata', async () => {
    prisma.service.findMany.mockResolvedValue([
      {
        ...item('combo-men', 'Combo Cắt & Gội Nam', 100000, 600000),
        targetAudience: 'MEN',
        category: { normalizedName: 'toc nam' },
      },
      {
        ...item('cut-women-meta', 'Tỉa Đuôi Tạo Phom', 150000, 300000),
        targetAudience: 'WOMEN',
        category: { normalizedName: 'toc nu' },
      },
    ]);

    const combo = await service.services([], 'Tôi muốn cắt tóc nam');
    expect(combo.map((row) => row.id)).toEqual(['combo-men']);

    const wash = await service.services([], 'Gội đầu nam');
    expect(wash.map((row) => row.id)).toEqual(['combo-men']);

    const women = await service.services([], 'Tỉa tóc nữ');
    expect(women.map((row) => row.id)).toEqual(['cut-women-meta']);
  });

  it('matches herbal hair wash, hair repair, eyelash, and waxing queries', async () => {
    prisma.service.findMany.mockResolvedValue(extendedCatalog);
    expect(
      (await service.services([], 'Gội đầu dưỡng sinh thảo dược')).map(
        (r) => r.id,
      ),
    ).toEqual(['wash-herbal']);
    expect(
      (await service.services([], 'Tóc khô xơ muốn hấp collagen phục hồi')).map(
        (r) => r.id,
      ),
    ).toEqual(['hair-repair']);
    expect(
      (await service.services([], 'Mình muốn nối mi tự nhiên')).map(
        (r) => r.id,
      ),
    ).toEqual(['lash']);
    expect(
      (await service.services([], 'Triệt lông tại nhà')).map((r) => r.id),
    ).toEqual(['wax']);
  });

  it('does not suggest bridal makeup for guest queries mentioning co dau, and matches exact real catalog names', async () => {
    const liveCatalog = [
      item('bridal', 'Trang Điểm Cô Dâu Ngày Cưới', 800000, 2500000),
      item('photo', 'Trang Điểm Chụp Ảnh', 300000, 900000),
      item('party', 'Trang Điểm Đi Tiệc', 60000, 600000),
      item('gel', 'Sơn Gel Móng Tay', 100000, 400000),
      item('nail-art', 'Vẽ Nail Nghệ Thuật', 150000, 500000),
      item('pedicure', 'Cắt Da & Chăm Sóc Móng Chân', 50000, 500000),
    ];
    prisma.service.findMany.mockResolvedValue(liveCatalog);

    const exWedding = await service.services(
      ['Trang Điểm Đi Tiệc', 'Vẽ Nail Nghệ Thuật'],
      'Làm thế nào để xinh hơn cô dâu khiến chú rể phải tiếc nuối',
    );
    expect(exWedding.map((r) => r.id)).toEqual(['party', 'nail-art']);

    const hello = await service.services(
      ['Cắt Da & Chăm Sóc Móng Chân'],
      'Hello',
    );
    expect(hello).toEqual([]);

    const contextual = await service.services(
      ['Trang Điểm Đi Tiệc'],
      'Gợi ý dịch vụ cho tôi',
      { allowContextualModelTerms: true },
    );
    expect(contextual.map((r) => r.id)).toEqual(['party']);
  });
});
