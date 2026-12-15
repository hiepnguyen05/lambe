import { ImageContentValidator } from './image-upload.validation';

describe('ImageContentValidator', () => {
  const validator = new ImageContentValidator();
  const file = (buffer: Buffer) => ({ buffer }) as Express.Multer.File;

  it.each([
    Buffer.from([0xff, 0xd8, 0xff, 0x00]),
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    Buffer.from('GIF89a', 'ascii'),
    Buffer.concat([
      Buffer.from('RIFF', 'ascii'),
      Buffer.alloc(4),
      Buffer.from('WEBP', 'ascii'),
    ]),
  ])('accepts a supported raster image signature by default', (buffer) => {
    expect(validator.isValid(file(buffer))).toBe(true);
  });

  it('rejects content that only claims to be an image', () => {
    expect(
      validator.isValid(file(Buffer.from('<script>alert(1)</script>'))),
    ).toBe(false);
  });

  it('rejects SVG by default and only allows sanitized SVG when explicitly opted in', () => {
    const svg = file(
      Buffer.from(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M0 0h24v24H0z"/></svg>',
        'utf8',
      ),
    );
    expect(validator.isValid(svg)).toBe(false);
    expect(new ImageContentValidator({ allowSvg: false }).isValid(svg)).toBe(
      false,
    );
    expect(new ImageContentValidator({ allowSvg: true }).isValid(svg)).toBe(
      true,
    );
  });

  it('rejects unsafe SVGs with script, foreignObject, or encoded entities even when allowSvg is true', () => {
    const svgValidator = new ImageContentValidator({ allowSvg: true });
    for (const payload of [
      '<svg><script>alert(1)</script><path d="M0 0"/></svg>',
      '<svg><foreignObject><body></body></foreignObject></svg>',
      '<svg><use href="data:image/svg+xml;base64,abc"/></svg>',
      '<svg><a href="&#106;avascript:alert(1)"></a></svg>',
    ]) {
      expect(svgValidator.isValid(file(Buffer.from(payload, 'utf8')))).toBe(
        false,
      );
    }
  });
});
