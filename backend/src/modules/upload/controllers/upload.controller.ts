import {
  Controller,
  Post,
  Query,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import {
  ApiBearerAuth,
  ApiBody,
  ApiConsumes,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { InternalRole } from '@prisma/client';
import 'multer';
import { CurrentRequestMetadata } from '../../../common/http/decorators/current-request-metadata.decorator';
import {
  createImageUploadPipe,
  MAX_IMAGE_SIZE_BYTES,
} from '../../../common/http/files/image-upload.validation';
import { uploadImageExample } from '../../../common/openapi/api-examples';
import {
  ApiInternalAuthorizationErrors,
  ApiRateLimitError,
  ApiStandardCreated,
  ApiValidationError,
} from '../../../common/openapi/api-response.decorators';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import { CurrentInternalAccount } from '../../internal-auth/decorators/current-internal-account.decorator';
import { InternalRoles } from '../../internal-auth/decorators/internal-roles.decorator';
import { InternalJwtAuthGuard } from '../../internal-auth/guards/internal-jwt-auth.guard';
import { InternalRolesGuard } from '../../internal-auth/guards/internal-roles.guard';
import type { AuthenticatedInternalAccount } from '../../internal-auth/types/authenticated-internal-account.type';
import { UploadImageService } from '../application/upload-image.service';
import { UploadImageQueryDto } from '../dto/upload-image-query.dto';

@ApiTags('Admin Upload')
@ApiBearerAuth('internal-token')
@Controller('admin/upload')
@UseGuards(InternalJwtAuthGuard, InternalRolesGuard)
@InternalRoles(InternalRole.ADMIN, InternalRole.MODERATOR)
export class UploadController {
  constructor(private readonly uploadImageService: UploadImageService) {}

  @Post('image')
  @Throttle({
    short: { limit: 2, ttl: 1000 },
    medium: { limit: 30, ttl: 60_000 },
  })
  @ApiOperation({ summary: 'Upload an image for managed Lambe content' })
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['file'],
      properties: {
        file: {
          type: 'string',
          format: 'binary',
          description: 'JPEG, PNG, WEBP, GIF, or SVG; maximum 5 MB',
        },
      },
    },
  })
  @UseInterceptors(
    FileInterceptor('file', { limits: { fileSize: MAX_IMAGE_SIZE_BYTES } }),
  )
  @ApiStandardCreated({
    description: 'Upload ảnh thành công lên Cloudinary.',
    data: uploadImageExample,
  })
  @ApiInternalAuthorizationErrors()
  @ApiValidationError()
  @ApiRateLimitError()
  uploadImage(
    @UploadedFile(createImageUploadPipe({ allowSvg: true }))
    file: Express.Multer.File,
    @Query() query: UploadImageQueryDto,
    @CurrentInternalAccount() account: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.uploadImageService.execute(
      file.buffer,
      query.folder,
      account.accountId,
      request,
    );
  }
}
