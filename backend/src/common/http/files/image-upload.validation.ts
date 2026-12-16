import { FileValidator, ParseFilePipeBuilder } from '@nestjs/common';
import 'multer';

export const MAX_IMAGE_SIZE_BYTES = 5 * 1024 * 1024;

const ALLOWED_SVG_TAGS = new Set([
  'svg',
  'g',
  'path',
  'circle',
  'ellipse',
  'rect',
  'line',
  'polyline',
  'polygon',
  'defs',
  'lineargradient',
  'radialgradient',
  'stop',
  'clippath',
  'mask',
  'title',
  'desc',
]);

export function isSafeSvgBuffer(buffer: Buffer): boolean {
  if (buffer.length < 10 || buffer.includes(0x00)) return false;
  const sample = buffer
    .subarray(0, Math.min(buffer.length, 1024))
    .toString('utf8')
    .trim()
    .toLowerCase();
  if (!sample.includes('<svg') && !sample.startsWith('<?xml')) return false;
  const fullText = buffer.toString('utf8');
  const lower = fullText.toLowerCase();
  if (
    lower.includes('<!doctype') ||
    lower.includes('<!entity') ||
    lower.includes('<!element') ||
    lower.includes('<script') ||
    lower.includes('<foreignobject') ||
    lower.includes('<iframe') ||
    lower.includes('<object') ||
    lower.includes('<embed') ||
    lower.includes('<style') ||
    lower.includes('<image') ||
    lower.includes('<feimage') ||
    lower.includes('<animate') ||
    lower.includes('<set') ||
    lower.includes('<use') ||
    lower.includes('javascript:') ||
    lower.includes('vbscript:') ||
    lower.includes('data:') ||
    lower.includes('&#') ||
    lower.includes('@import') ||
    /\b(?:xlink:)?href\s*=/i.test(lower) ||
    /\bon[a-z]+\s*=/i.test(lower) ||
    /url\s*\(\s*['"]?\s*(?:https?:|\/\/|data:|javascript:)/i.test(lower)
  ) {
    return false;
  }
  if (!lower.includes('</svg>')) return false;

  // Enforce a strict allowlist of static vector elements.
  const withoutCommentsAndPi = fullText
    .replace(/<!--[\s\S]*?-->/g, '')
    .replace(/<\?[\s\S]*?\?>/g, '');
  const tagRegex = /<\s*\/?\s*([a-zA-Z][a-zA-Z0-9:-]*)/g;
  let match: RegExpExecArray | null;
  let sawSvgRoot = false;
  while ((match = tagRegex.exec(withoutCommentsAndPi)) !== null) {
    const tagName = match[1].toLowerCase();
    if (!ALLOWED_SVG_TAGS.has(tagName)) return false;
    if (tagName === 'svg') sawSvgRoot = true;
  }
  return sawSvgRoot;
}

export class ImageContentValidator extends FileValidator<
  { allowSvg: boolean },
  Express.Multer.File
> {
  constructor(options: { allowSvg?: boolean } = {}) {
    super({ allowSvg: options.allowSvg ?? false });
  }

  isValid(
    input?:
      | Express.Multer.File
      | Express.Multer.File[]
      | Record<string, Express.Multer.File[]>,
  ): boolean {
    if (!input || Array.isArray(input)) return false;

    const buffer = (input as { buffer?: unknown }).buffer;
    if (!Buffer.isBuffer(buffer)) return false;
    const isJpeg =
      buffer.length >= 3 &&
      buffer[0] === 0xff &&
      buffer[1] === 0xd8 &&
      buffer[2] === 0xff;
    const isPng =
      buffer.length >= 8 &&
      buffer
        .subarray(0, 8)
        .equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]));
    const signature = buffer.subarray(0, 6).toString('ascii');
    const isGif = signature === 'GIF87a' || signature === 'GIF89a';
    const isWebp =
      buffer.length >= 12 &&
      buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
      buffer.subarray(8, 12).toString('ascii') === 'WEBP';
    const isSvg = isSafeSvgBuffer(buffer);

    return (
      isJpeg ||
      isPng ||
      isGif ||
      isWebp ||
      (this.validationOptions.allowSvg && isSvg)
    );
  }

  buildErrorMessage(): string {
    return this.validationOptions.allowSvg
      ? 'Nội dung file phải là ảnh JPEG, PNG, WEBP, GIF hoặc SVG hợp lệ.'
      : 'Giấy tờ phải là ảnh JPEG, PNG, WEBP hoặc GIF hợp lệ.';
  }
}

export function createImageUploadPipe(options: { allowSvg?: boolean } = {}) {
  return new ParseFilePipeBuilder()
    .addMaxSizeValidator({ maxSize: MAX_IMAGE_SIZE_BYTES })
    .addValidator(new ImageContentValidator(options))
    .build({ fileIsRequired: true });
}
