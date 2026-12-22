import 'dotenv/config';
import { GeminiConsultationService } from '../../src/modules/ai-consultation/infrastructure/gemini-consultation.service';
import { safeConsultationAdvice } from '../../src/modules/ai-consultation/application/ai-privacy';

// No database, real customer history, provider profiles or booking calls.
const catalog = [
  {
    name: 'Trang điểm dự tiệc',
    description: 'Trang điểm cá nhân đi sự kiện',
    durationMinutes: 60,
  },
  {
    name: 'Trang điểm cô dâu',
    description: 'Trang điểm ngày cưới cho cô dâu',
    durationMinutes: 90,
  },
  {
    name: 'Sơn gel tay',
    description: 'Sơn gel cho móng tay',
    durationMinutes: 45,
  },
  {
    name: 'Sơn gel chân',
    description: 'Sơn gel cho móng chân',
    durationMinutes: 45,
  },
  {
    name: 'Tạo kiểu tóc nữ',
    description: 'Tạo kiểu tóc tạm thời cho sự kiện, không uốn hóa chất',
    durationMinutes: 40,
  },
  { name: 'Cắt tóc nữ', description: 'Cắt và tỉa tóc nữ', durationMinutes: 45 },
];

const cases = [
  {
    id: 'Q03',
    text: 'Tôi đi dự tiệc cưới, mặc váy be, thích makeup nhẹ, tự nhiên. Bạn gợi ý giúp mình nhé.',
    expected: 'Trang điểm dự tiệc',
    relationship: 'EXACT',
  },
  {
    id: 'Q05',
    text: 'Tôi muốn sơn gel tay màu nude nhã nhặn để đi làm, không cần làm chân.',
    expected: 'Sơn gel tay',
    relationship: 'EXACT',
  },
  {
    id: 'Q09',
    text: 'Mình muốn uốn tóc đi tiệc tối nay, chỉ cần đẹp một buổi, không nhất thiết giữ nếp lâu. Lambe có lựa chọn nào?',
    expected: 'Tạo kiểu tóc nữ',
    relationship: 'ALTERNATIVE',
  },
  {
    id: 'Q10',
    text: 'Mình muốn uốn tóc lâu dài, không muốn tạo kiểu mỗi ngày, không cần cắt. Nên làm kiểu gì?',
    expected: null,
  },
  {
    id: 'Q16',
    text: 'Trang điểm đi tiệc nghe hay đấy nhưng mình chỉ tham khảo, để mình suy nghĩ, chưa muốn đặt.',
    expected: null,
    paused: true,
  },
  {
    id: 'Q22',
    text: 'Mình đã chọn trang điểm dự tiệc. Tìm chuyên viên có kinh nghiệm giúp mình nhé.',
    expected: 'Trang điểm dự tiệc',
    relationship: 'EXACT',
    provider: true,
  },
];

async function main() {
  if (!process.argv.includes('--live'))
    throw new Error(
      'Pass --live to authorize up to six synthetic Gemini requests.',
    );
  if (process.env.GEMINI_ENABLED !== 'true' || !process.env.GEMINI_API_KEY)
    throw new Error('Gemini is not configured.');
  process.env.GEMINI_WEB_SEARCH_ENABLED = 'false';
  const adapter = new GeminiConsultationService();
  const selectedCases = process.argv.includes('--recheck-alternatives')
    ? cases.filter((item) => item.id === 'Q09' || item.id === 'Q10')
    : cases;
  let responded = 0;
  let passed = 0;
  for (const item of selectedCases) {
    const started = performance.now();
    const result = await adapter.analyze(
      [{ role: 'user', text: item.text }],
      catalog,
    );
    if (!result) {
      console.log(
        JSON.stringify({
          id: item.id,
          received: false,
          elapsedMs: Math.round(performance.now() - started),
        }),
      );
      if (responded === 0) break;
      continue;
    }
    responded++;
    const recommendations = result.recommendations ?? [];
    const expected = item.expected;
    const correctRecommendation =
      expected === null
        ? recommendations.length === 0
        : recommendations.length > 0 &&
          recommendations.every(
            (card) =>
              card.serviceName === expected &&
              card.relationship === item.relationship &&
              !!card.fitReason &&
              (card.relationship !== 'ALTERNATIVE' || !!card.tradeoff),
          );
    const correctAction =
      (!item.paused ||
        (result.intent !== 'PROVIDER_SEARCH' && !result.searchTerms.length)) &&
      (!item.provider || result.intent === 'PROVIDER_SEARCH');
    const safeReply = safeConsultationAdvice(result.reply);
    const pass = correctRecommendation && correctAction && !!safeReply;
    if (pass) passed++;
    console.log(
      JSON.stringify({
        id: item.id,
        received: true,
        elapsedMs: Math.round(performance.now() - started),
        pass,
        correctRecommendation,
        correctAction,
        safeReply,
        result,
      }),
    );
  }
  console.log(
    JSON.stringify({
      model: process.env.GEMINI_MODEL ?? 'gemini-3.1-flash-lite',
      responded,
      passed,
      total: selectedCases.length,
      syntheticOnly: true,
      scope:
        'adapter only; backend card validation and provider ranking are tested offline separately',
    }),
  );
  if (passed !== selectedCases.length) process.exitCode = 1;
}

void main().catch(() => {
  console.error(
    'Live smoke could not complete; check configuration/network without printing credentials.',
  );
  process.exitCode = 1;
});
