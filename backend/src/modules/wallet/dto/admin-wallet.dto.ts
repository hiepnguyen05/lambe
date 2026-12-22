import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { WalletTopUpStatus, WalletTransactionType } from '@prisma/client';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsDateString,
  IsEnum,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';

function toOptionalBoolean(value: unknown): boolean | undefined {
  if (value === undefined || value === null || value === '') return undefined;
  if (typeof value === 'boolean') return value;
  if (typeof value === 'string') {
    const normalized = value.trim().toLowerCase();
    if (normalized === 'true' || normalized === '1') return true;
    if (normalized === 'false' || normalized === '0') return false;
  }
  return undefined;
}

export class AdminTopUpQueryDto {
  @ApiPropertyOptional({ minimum: 1, default: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @IsOptional()
  page?: number;

  @ApiPropertyOptional({ minimum: 1, maximum: 50, default: 20 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  @IsOptional()
  limit?: number;

  @ApiPropertyOptional({ enum: WalletTopUpStatus })
  @IsEnum(WalletTopUpStatus)
  @IsOptional()
  status?: WalletTopUpStatus;

  @ApiPropertyOptional({ enum: ['SEPAY', 'MOMO'] })
  @IsIn(['SEPAY', 'MOMO'])
  @IsOptional()
  provider?: 'SEPAY' | 'MOMO';

  @ApiPropertyOptional({
    description: 'Chỉ lọc giao dịch cần đối soát thủ công',
  })
  @Transform(({ value }) => toOptionalBoolean(value))
  @IsBoolean()
  @IsOptional()
  needsReview?: boolean;

  @ApiPropertyOptional({
    description: 'Tìm theo mã đơn nạp, mã giao dịch, tên hoặc SĐT đối tác',
  })
  @IsString()
  @MaxLength(100)
  @IsOptional()
  search?: string;

  @ApiPropertyOptional({ description: 'Lọc từ ngày (ISO 8601)' })
  @IsDateString()
  @IsOptional()
  from?: string;

  @ApiPropertyOptional({ description: 'Lọc đến ngày (ISO 8601)' })
  @IsDateString()
  @IsOptional()
  to?: string;
}

export class AdminWalletTransactionQueryDto {
  @ApiPropertyOptional({ minimum: 1, default: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @IsOptional()
  page?: number;

  @ApiPropertyOptional({ minimum: 1, maximum: 50, default: 20 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  @IsOptional()
  limit?: number;

  @ApiPropertyOptional({ enum: WalletTransactionType })
  @IsEnum(WalletTransactionType)
  @IsOptional()
  type?: WalletTransactionType;

  @ApiPropertyOptional({ format: 'uuid' })
  @IsUUID('4')
  @IsOptional()
  walletId?: string;

  @ApiPropertyOptional({
    description: 'Tìm theo mã đơn, lý do, tên hoặc SĐT đối tác',
  })
  @IsString()
  @MaxLength(100)
  @IsOptional()
  search?: string;

  @ApiPropertyOptional({ description: 'Lọc từ ngày (ISO 8601)' })
  @IsDateString()
  @IsOptional()
  from?: string;

  @ApiPropertyOptional({ description: 'Lọc đến ngày (ISO 8601)' })
  @IsDateString()
  @IsOptional()
  to?: string;
}

export class AdminProviderWalletQueryDto {
  @ApiPropertyOptional({ minimum: 1, default: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @IsOptional()
  page?: number;

  @ApiPropertyOptional({ minimum: 1, maximum: 50, default: 20 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  @IsOptional()
  limit?: number;

  @ApiPropertyOptional({
    description: 'Tìm theo tên hiển thị hoặc SĐT đối tác',
  })
  @IsString()
  @MaxLength(100)
  @IsOptional()
  search?: string;

  @ApiPropertyOptional({
    description: 'Lọc các ví có số dư khả dụng thấp (<= 100.000đ)',
  })
  @Transform(({ value }) => toOptionalBoolean(value))
  @IsBoolean()
  @IsOptional()
  lowBalanceOnly?: boolean;
}

export class AdminWalletAdjustmentDto {
  @ApiProperty({
    description: 'Số tiền điều chỉnh (dương để cộng, âm để trừ), đơn vị VND',
    example: 50000,
    minimum: -50_000_000,
    maximum: 50_000_000,
  })
  @Type(() => Number)
  @IsInt()
  @Min(-50_000_000)
  @Max(50_000_000)
  amount: number;

  @ApiProperty({
    description: 'Lý do điều chỉnh số dư ví đối tác (tối thiểu 10 ký tự)',
    minLength: 10,
    maxLength: 500,
  })
  @IsString()
  @IsNotEmpty()
  @MinLength(10)
  @MaxLength(500)
  reason: string;

  @ApiPropertyOptional({ format: 'uuid' })
  @IsUUID('4')
  @IsOptional()
  idempotencyKey?: string;
}
