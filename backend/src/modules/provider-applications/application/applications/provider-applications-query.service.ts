import { Injectable, NotFoundException } from '@nestjs/common';
import { InternalRole, Prisma, ProviderDocumentType } from '@prisma/client';
import { PrismaService } from '../../../../infrastructure/persistence/postgres/prisma.service';
import { AuditService } from '../../../../infrastructure/audit/audit.service';
import type { RequestMetadata } from '../../../../common/http/types/request-metadata.type';
import type { AuthenticatedInternalAccount } from '../../../internal-auth/types/authenticated-internal-account.type';
import { canReviewProviderKyc } from '../../domain/provider-review-permissions.policy';
import type { ProviderApplicationQueryDto } from '../../dto/provider-application-query.dto';
import {
  applicantProviderApplicationSelect,
  internalProviderApplicationDetailInclude,
  providerApplicationListSelect,
} from '../persistence/provider-application.select';
import { KycCryptoService } from '../../../../infrastructure/kyc/kyc-crypto.service';

@Injectable()
export class ProviderApplicationsQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly kycCrypto: KycCryptoService,
    private readonly audit: AuditService,
  ) {}

  async findMine(userId: string) {
    const applications = await this.prisma.providerApplication.findMany({
      where: { userId },
      orderBy: { createdAt: 'desc' },
      select: providerApplicationListSelect,
    });
    return { success: true, data: applications };
  }

  async findMineById(id: string, userId: string) {
    const application = await this.prisma.providerApplication.findFirst({
      where: { id, userId },
      select: applicantProviderApplicationSelect,
    });
    if (!application) {
      throw new NotFoundException('Không tìm thấy hồ sơ đăng ký nhà cung cấp.');
    }
    const { nationalIdLast4, ...safeApplication } = application;
    return {
      success: true,
      data: {
        ...safeApplication,
        nationalIdMasked: this.kycCrypto.maskNationalId(nationalIdLast4),
      },
    };
  }

  async findAllForInternal(
    query: ProviderApplicationQueryDto,
    allowIdentitySearch = false,
  ) {
    const where: Prisma.ProviderApplicationWhereInput = {};
    if (query.status) where.status = query.status;
    if (query.providerType) where.providerType = query.providerType;
    if (query.search?.trim()) {
      const search = query.search.trim();
      const conditions: Prisma.ProviderApplicationWhereInput[] = [
        { legalFullName: { contains: search, mode: 'insensitive' } },
        { user: { phone: { contains: search } } },
        { user: { fullName: { contains: search, mode: 'insensitive' } } },
      ];
      if (
        allowIdentitySearch &&
        /^\d{12}$/.test(search) &&
        this.kycCrypto.isConfigured()
      ) {
        conditions.push({
          nationalIdHash: this.kycCrypto.hashNationalId(search),
        });
      }
      where.OR = conditions;
    }

    const [applications, total] = await Promise.all([
      this.prisma.providerApplication.findMany({
        where,
        orderBy: [{ submittedAt: 'asc' }, { createdAt: 'asc' }],
        skip: (query.page - 1) * query.limit,
        take: query.limit,
        select: providerApplicationListSelect,
      }),
      this.prisma.providerApplication.count({ where }),
    ]);
    return {
      success: true,
      data: applications,
      meta: {
        page: query.page,
        limit: query.limit,
        total,
        totalPages: Math.ceil(total / query.limit),
      },
    };
  }

  async findOneForInternal(
    id: string,
    actorId: string,
    request: RequestMetadata,
  ) {
    const application = await this.prisma.providerApplication.findUnique({
      where: { id },
      include: internalProviderApplicationDetailInclude,
    });
    if (!application) {
      throw new NotFoundException('Không tìm thấy hồ sơ đăng ký nhà cung cấp.');
    }
    const {
      nationalIdEncrypted,
      nationalIdHash: _nationalIdHash,
      nationalIdLast4,
      ...safeApplication
    } = application;
    void _nationalIdHash;
    const nationalIdNumber = nationalIdEncrypted
      ? this.kycCrypto.revealNationalId(nationalIdEncrypted)
      : null;
    await this.audit.record(
      {
        actorInternalAccountId: actorId,
        action: 'KYC_APPLICATION_ACCESSED',
        resourceType: 'ProviderApplication',
        resourceId: id,
        result: 'SUCCESS',
      },
      request,
    );
    return {
      success: true,
      data: {
        ...safeApplication,
        nationalIdNumber,
        nationalIdMasked: this.kycCrypto.maskNationalId(nationalIdLast4),
      },
    };
  }

  findOneForAccount(
    id: string,
    account: AuthenticatedInternalAccount,
    request: RequestMetadata,
  ) {
    if (canReviewProviderKyc(account.roles)) {
      return this.findOneForInternal(id, account.accountId, request);
    }
    if (account.roles.includes(InternalRole.SERVICE_REVIEWER)) {
      return this.findOneForServiceReviewer(id);
    }
    return this.findOneForSupport(id);
  }

  async findOneForServiceReviewer(id: string) {
    const application = await this.prisma.providerApplication.findUnique({
      where: { id },
      select: {
        ...providerApplicationListSelect,
        experienceYears: true,
        biography: true,
        checks: {
          orderBy: { section: 'asc' },
          select: {
            id: true,
            section: true,
            status: true,
            reviewNote: true,
            reviewedAt: true,
          },
        },
        documents: {
          where: {
            type: {
              in: [
                ProviderDocumentType.PROFESSIONAL_CERTIFICATE,
                ProviderDocumentType.PORTFOLIO,
              ],
            },
          },
          orderBy: { createdAt: 'asc' },
          select: {
            id: true,
            applicationServiceId: true,
            type: true,
            fileFormat: true,
            status: true,
            reviewNote: true,
            reviewedAt: true,
            createdAt: true,
          },
        },
        services: {
          select: {
            id: true,
            serviceId: true,
            proposedPriceAmount: true,
            description: true,
            status: true,
            reviewNote: true,
            service: { select: { id: true, name: true, targetAudience: true } },
          },
        },
        serviceSuggestions: {
          select: {
            id: true,
            categoryId: true,
            name: true,
            proposedPriceAmount: true,
            status: true,
            reviewNote: true,
          },
        },
      },
    });
    if (!application)
      throw new NotFoundException('Không tìm thấy hồ sơ đăng ký nhà cung cấp.');
    return { success: true, data: application };
  }

  async findOneForSupport(id: string) {
    const application = await this.prisma.providerApplication.findUnique({
      where: { id },
      select: {
        ...providerApplicationListSelect,
        services: {
          select: {
            id: true,
            serviceId: true,
            proposedPriceAmount: true,
            status: true,
            service: { select: { id: true, name: true, targetAudience: true } },
          },
        },
        serviceSuggestions: {
          select: {
            id: true,
            categoryId: true,
            name: true,
            proposedPriceAmount: true,
            status: true,
            reviewNote: true,
          },
        },
      },
    });
    if (!application)
      throw new NotFoundException('Không tìm thấy hồ sơ đăng ký nhà cung cấp.');
    return { success: true, data: application };
  }
}
