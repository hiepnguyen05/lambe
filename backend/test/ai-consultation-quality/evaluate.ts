import 'dotenv/config';
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { GeminiConsultationService } from '../../src/modules/ai-consultation/infrastructure/gemini-consultation.service';

const fixture = JSON.parse(
  readFileSync(resolve(__dirname, 'cases.json'), 'utf8'),
) as {
  cases: { id: string; turns: string[]; expect: string }[];
};

const catalog = [
  {
    name: 'Cắt tóc nam',
    description: 'Cắt và tỉa tóc nam',
    durationMinutes: 35,
  },
  { name: 'Cắt tóc nữ', description: 'Cắt và tỉa tóc nữ', durationMinutes: 45 },
  {
    name: 'Tạo kiểu tóc nữ',
    description: 'Tạo kiểu tạm thời trong ngày',
    durationMinutes: 40,
  },
  {
    name: 'Phủ màu tóc tạm thời',
    description: 'Màu trôi sau một lần gội',
    durationMinutes: 30,
  },
  {
    name: 'Trang điểm dự tiệc',
    description: 'Trang điểm cho khách dự sự kiện',
    durationMinutes: 60,
  },
  {
    name: 'Trang điểm cô dâu',
    description: 'Trang điểm cho cô dâu',
    durationMinutes: 90,
  },
  { name: 'Sơn gel tay', description: 'Sơn gel móng tay', durationMinutes: 45 },
  {
    name: 'Sơn gel chân',
    description: 'Sơn gel móng chân',
    durationMinutes: 45,
  },
  {
    name: 'Tháo gel tay',
    description: 'Tháo sơn gel cũ trên móng tay',
    durationMinutes: 25,
  },
  {
    name: 'Massage thư giãn nhẹ',
    description: 'Massage áp lực nhẹ',
    durationMinutes: 60,
  },
  {
    name: 'Gội đầu thư giãn',
    description: 'Gội và massage da đầu nhẹ',
    durationMinutes: 45,
  },
  {
    name: 'Chăm sóc da dịu nhẹ',
    description: 'Làm sạch và dưỡng ẩm, không peel',
    durationMinutes: 50,
  },
  {
    name: 'Tạo dáng chân mày',
    description: 'Chỉnh dáng tạm bằng trang điểm',
    durationMinutes: 20,
  },
];

async function main() {
  const [, , flag, baselinePath, outputPath] = process.argv;
  if (flag !== '--live' || !baselinePath || !outputPath)
    throw new Error(
      'Usage: evaluate.ts --live <baseline adapter path> <output.json>',
    );
  if (process.env.GEMINI_ENABLED !== 'true' || !process.env.GEMINI_API_KEY)
    throw new Error('Gemini is not configured.');
  process.env.GEMINI_WEB_SEARCH_ENABLED = 'false';

  const baseline = createRequire(__filename)(resolve(baselinePath)) as {
    GeminiConsultationService: typeof GeminiConsultationService;
  };
  const adapters = {
    baseline: new baseline.GeminiConsultationService(),
    advisorV2: new GeminiConsultationService(),
  };
  const evaluations: unknown[] = [];
  let unavailableCases = 0;

  for (const scenario of fixture.cases) {
    const variants = await Promise.all(
      (['baseline', 'advisorV2'] as const).map(async (version) => {
        const history: { role: string; text: string }[] = [];
        const turns = [];
        for (const text of scenario.turns) {
          history.push({ role: 'user', text });
          const started = performance.now();
          const result = await adapters[version].analyze(history, catalog);
          turns.push({
            result,
            elapsedMs: Math.round(performance.now() - started),
          });
          if (!result) break;
          history.push({ role: 'assistant', text: result.reply });
        }
        return { version, turns };
      }),
    );
    evaluations.push({ id: scenario.id, variants });
    writeFileSync(
      outputPath,
      JSON.stringify(
        {
          model: process.env.GEMINI_MODEL ?? 'gemini-3.1-flash-lite',
          catalog,
          evaluations,
        },
        null,
        2,
      ),
    );
    const coverage = variants.map(
      ({ version, turns }) =>
        `${version}=${turns.filter((turn) => turn.result).length}/${scenario.turns.length}`,
    );
    console.log(`${scenario.id} ${coverage.join(' ')}`);
    if (variants.every(({ turns }) => !turns[0]?.result)) unavailableCases++;
    else unavailableCases = 0;
    if (unavailableCases === 3)
      throw new Error('Gemini unavailable for three consecutive cases.');
  }
}

void main().catch((error: unknown) => {
  console.error(
    error instanceof Error && /^(Usage:|Gemini )/.test(error.message)
      ? error.message
      : 'Evaluation failed. Check the baseline adapter and output path.',
  );
  process.exitCode = 1;
});
