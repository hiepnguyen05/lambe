import {
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import {
  v2 as cloudinary,
  type UploadApiErrorResponse,
  type UploadApiResponse,
} from 'cloudinary';
import { Readable } from 'stream';
import { isSafeSvgBuffer } from '../../common/http/files/image-upload.validation';
import type {
  MediaDeliveryType,
  MediaStorage,
  UploadImageOptions,
  UploadResult,
} from '../../modules/upload/application/media-storage.port';

interface CloudinaryDestroyResponse {
  result?: string;
}

const MAX_PUBLISHED_IMAGE_BYTES = 10 * 1024 * 1024;
const IMAGE_UPLOAD_TIMEOUT_MS = 30_000;

@Injectable()
export class CloudinaryService implements MediaStorage {
  private readonly logger = new Logger(CloudinaryService.name);
  private readonly enabled: boolean;
  private readonly uploadPreset: string;
  private readonly kycUploadPreset: string;
  private readonly chatUploadPreset: string;
  private readonly privateUrlTtlSeconds: number;

  constructor(private readonly configService: ConfigService) {
    this.enabled = this.configService.get<boolean>('cloudinary.enabled', false);
    this.uploadPreset = this.configService.get<string>(
      'cloudinary.uploadPreset',
      '',
    );
    this.kycUploadPreset = this.configService.get<string>(
      'cloudinary.kycUploadPreset',
      this.uploadPreset,
    );
    this.chatUploadPreset = this.configService.get<string>(
      'cloudinary.chatUploadPreset',
      '',
    );
    this.privateUrlTtlSeconds = this.configService.get<number>(
      'cloudinary.privateUrlTtlSeconds',
      300,
    );

    if (this.enabled) {
      cloudinary.config({
        cloud_name: this.configService.getOrThrow<string>(
          'cloudinary.cloudName',
        ),
        api_key: this.configService.getOrThrow<string>('cloudinary.apiKey'),
        api_secret: this.configService.getOrThrow<string>(
          'cloudinary.apiSecret',
        ),
        secure: true,
      });
    }
  }

  async uploadImage(
    buffer: Buffer,
    folder: string,
    options?: UploadImageOptions,
  ): Promise<UploadResult> {
    return this.upload(
      buffer,
      folder,
      this.uploadPreset,
      'upload',
      'strip_profile',
      options?.allowSvg ?? false,
    );
  }

  async uploadPrivateImage(
    buffer: Buffer,
    folder: string,
  ): Promise<UploadResult> {
    return this.upload(buffer, folder, this.kycUploadPreset, 'authenticated');
  }

  async uploadChatImage(buffer: Buffer, folder: string): Promise<UploadResult> {
    return this.upload(
      buffer,
      folder,
      this.chatUploadPreset,
      'authenticated',
      'strip_profile',
    );
  }

  async publishPrivateImage(
    publicId: string,
    format: string,
    folder: string,
  ): Promise<UploadResult> {
    const privateUrl = this.createPrivateDownloadUrl(publicId, format);
    try {
      const response = await fetch(privateUrl, {
        signal: AbortSignal.timeout(15_000),
      });
      if (!response.ok)
        throw new Error(`download failed with ${response.status}`);
      const contentLength = Number(response.headers.get('content-length') ?? 0);
      if (contentLength > MAX_PUBLISHED_IMAGE_BYTES) {
        throw new Error('private image exceeds publication limit');
      }
      const buffer = Buffer.from(await response.arrayBuffer());
      if (buffer.length === 0 || buffer.length > MAX_PUBLISHED_IMAGE_BYTES) {
        throw new Error('private image has invalid size');
      }
      return await this.uploadImage(buffer, folder);
    } catch {
      this.logger.error('cloudinary.image.publication_failed');
      throw new ServiceUnavailableException(
        'Image storage is temporarily unavailable',
      );
    }
  }

  createPrivateDownloadUrl(publicId: string, format: string): string {
    this.assertEnabled();

    return cloudinary.utils.private_download_url(publicId, format, {
      resource_type: 'image',
      type: 'authenticated',
      expires_at: Math.floor(Date.now() / 1000) + this.privateUrlTtlSeconds,
      attachment: false,
    });
  }

  private async upload(
    buffer: Buffer,
    folder: string,
    preset: string,
    deliveryType: MediaDeliveryType,
    stripMetadata: false | 'strip_profile' | 'force_strip' = false,
    allowSvg = false,
  ): Promise<UploadResult> {
    this.assertEnabled();
    const isSvg = allowSvg && isSafeSvgBuffer(buffer);
    const allowedFormats = allowSvg
      ? ['jpg', 'jpeg', 'png', 'gif', 'webp', 'svg']
      : ['jpg', 'jpeg', 'png', 'gif', 'webp'];

    return new Promise((resolve, reject) => {
      let settled = false;
      const timer = setTimeout(() => {
        if (settled) return;
        settled = true;
        uploadStream.destroy();
        this.logger.error('cloudinary.image.upload_timeout');
        reject(
          new ServiceUnavailableException(
            'Image storage is temporarily unavailable',
          ),
        );
      }, IMAGE_UPLOAD_TIMEOUT_MS);
      timer.unref?.();

      const uploadStream = cloudinary.uploader.upload_stream(
        {
          folder,
          ...(preset && { upload_preset: preset }),
          resource_type: 'image',
          type: deliveryType,
          timeout: IMAGE_UPLOAD_TIMEOUT_MS,
          allowed_formats: allowedFormats,
          ...(stripMetadata &&
            !isSvg && {
              transformation: [{ flags: stripMetadata }],
            }),
        },
        (error?: UploadApiErrorResponse, result?: UploadApiResponse) => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          if (error || !result) {
            this.logger.error('cloudinary.image.upload_failed');
            reject(
              new ServiceUnavailableException(
                'Image storage is temporarily unavailable',
              ),
            );
            return;
          }

          resolve({
            url: result.url,
            secureUrl: result.secure_url,
            publicId: result.public_id,
            format: result.format,
            width: result.width,
            height: result.height,
            resourceType: result.resource_type,
            deliveryType,
          });
        },
      );

      Readable.from(buffer).pipe(uploadStream);
    });
  }

  async deleteImage(
    publicId: string,
    deliveryType: MediaDeliveryType = 'upload',
  ): Promise<boolean> {
    this.assertEnabled();

    try {
      const response = (await cloudinary.uploader.destroy(publicId, {
        resource_type: 'image',
        type: deliveryType,
        invalidate: true,
      })) as CloudinaryDestroyResponse;
      return response.result === 'ok';
    } catch {
      this.logger.error('cloudinary.image.delete_failed');
      throw new ServiceUnavailableException(
        'Image storage is temporarily unavailable',
      );
    }
  }

  private assertEnabled(): void {
    if (!this.enabled) {
      throw new ServiceUnavailableException('Image storage is not configured');
    }
  }
}
