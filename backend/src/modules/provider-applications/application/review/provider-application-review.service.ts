import {
  Inject,
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import {
  InternalRole,
  Prisma,
  ProviderApplicationSection,
  ProviderApplicationStatus,
  ProviderServiceSuggestionStatus,
  ReviewStatus,
} from '@prisma/client';
import { assertProviderSectionReviewAllowed } from '../../domain/provider-review-permissions.policy';
import { providerDocumentSection } from '../../domain/provider-document.policy';
import type { RequestMetadata } from '../../../../common/http/types/request-metadata.type';
import { AuditService } from '../../../../infrastructure/audit/audit.service';
import { PrismaService } from '../../../../infrastructure/persistence/postgres/prisma.service';
import {
  MEDIA_STORAGE,
  type MediaStorage,
} from '../../../upload/application/media-storage.port';
import type {
  ProviderApplicationDecisionDto,
  ReviewItemDto,
} from '../../dto/review-provider-application.dto';
import { assertReviewNote } from '../../domain/provider-application.policy';
import { ProviderApplicationNotificationService } from '../notifications/provider-application-notification.service';
import {
  assertPendingApplication,
  lockProviderApplication,
  lockProviderCatalog,
} from '../persistence/provider-application-lock';
import { assertProviderServiceEligible } from '../../domain/provider-service-eligibility.policy';
import { ApproveProviderApplicationService } from './approve-provider-application.service';

@Injectable()
export class ProviderApplicationReviewService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly notifications: ProviderApplicationNotificationService,
    @Inject(MEDIA_STORAGE) private readonly mediaStorage: MediaStorage,
    @Optional()
    private readonly approvalService?: ApproveProviderApplicationService,
  ) {}

  async reviewCheck(
    applicationId: string,
    section: ProviderApplicationSection,
    dto: ReviewItemDto,
    actorId: string,
    request: RequestMetadata,
    roles?: InternalRole[],
  ) {
    if (roles) assertProviderSectionReviewAllowed(roles, section);
    assertReviewNote(dto.status, dto.reviewNote);
    const updated = await this.prisma.$transaction(async (transaction) => {
      await this.assertPending(applicationId, transaction);
      const check = await transaction.providerApplicationCheck.findUnique({
        where: { applicationId_section: { applicationId, section } },
      });
      if (!check)
        throw new NotFoundException('Không tìm thấy hạng mục xét duyệt.');
      const result = await transaction.providerApplicationCheck.update({
        where: { id: check.id },
        data: {
          status: dto.status,
          reviewNote: dto.reviewNote,
          reviewedById: actorId,
          reviewedAt: new Date(),
        },
      });
      await this.recordReview(
        'PROVIDER_APPLICATION_CHECK_REVIEWED',
        applicationId,
        actorId,
        { section, status: dto.status },
        request,
        transaction,
      );
      return result;
    });
    return {
      success: true,
      message: 'Đã cập nhật hạng mục xét duyệt.',
      data: updated,
    };
  }

  async reviewDocument(
    applicationId: string,
    documentId: string,
    dto: ReviewItemDto,
    actorId: string,
    request: RequestMetadata,
  ) {
    assertReviewNote(dto.status, dto.reviewNote);
    await this.prisma.$transaction(async (transaction) => {
      await this.assertPending(applicationId, transaction);
      const updated = await transaction.providerApplicationDocument.updateMany({
        where: { id: documentId, applicationId },
        data: {
          status: dto.status,
          reviewNote: dto.reviewNote,
          reviewedById: actorId,
          reviewedAt: new Date(),
        },
      });
      if (!updated.count) {
        throw new NotFoundException('Không tìm thấy tài liệu.');
      }
      await this.recordReview(
        'PROVIDER_APPLICATION_DOCUMENT_REVIEWED',
        applicationId,
        actorId,
        { documentId, status: dto.status },
        request,
        transaction,
      );
    });
    return { success: true, message: 'Đã xét duyệt tài liệu.' };
  }

  async reviewService(
    applicationId: string,
    itemId: string,
    dto: ReviewItemDto,
    actorId: string,
    request: RequestMetadata,
  ) {
    assertReviewNote(dto.status, dto.reviewNote);
    await this.prisma.$transaction(async (transaction) => {
      const current = await this.assertPending(applicationId, transaction);
      const item = current.services.find((item) => item.id === itemId);
      if (!item) throw new NotFoundException('Không tìm thấy dịch vụ đăng ký.');
      if (dto.status === ReviewStatus.VERIFIED)
        assertProviderServiceEligible(
          item,
          current.experienceYears,
          current.documents,
          true,
        );
      const updated = await transaction.providerApplicationService.updateMany({
        where: { id: itemId, applicationId },
        data: {
          status: dto.status,
          reviewNote: dto.reviewNote,
          reviewedById: actorId,
          reviewedAt: new Date(),
        },
      });
      if (!updated.count) {
        throw new NotFoundException('Không tìm thấy dịch vụ đăng ký.');
      }
      await this.recordReview(
        'PROVIDER_APPLICATION_SERVICE_REVIEWED',
        applicationId,
        actorId,
        { itemId, status: dto.status },
        request,
        transaction,
      );
    });
    return { success: true, message: 'Đã xét duyệt dịch vụ đăng ký.' };
  }

  async reviewAllEligible(
    applicationId: string,
    actorId: string,
    request: RequestMetadata,
  ) {
    const result = await this.prisma.$transaction(
      async (transaction) => {
        const current = await this.assertPending(applicationId, transaction);
        const reviewedAt = new Date();
        const pendingDocuments = current.documents.filter(
          (item) => item.status === ReviewStatus.PENDING,
        );
        const projectedDocuments = current.documents.map((item) =>
          item.status === ReviewStatus.PENDING
            ? { ...item, status: ReviewStatus.VERIFIED }
            : item,
        );
        const eligibleServiceIds: string[] = [];
        const skippedServices: Array<{
          id: string;
          name: string;
          reason: string;
        }> = [];

        for (const item of current.services.filter(
          (service) => service.status === ReviewStatus.PENDING,
        )) {
          try {
            assertProviderServiceEligible(
              item,
              current.experienceYears,
              projectedDocuments,
              true,
            );
            eligibleServiceIds.push(item.id);
          } catch (error: unknown) {
            skippedServices.push({
              id: item.id,
              name: item.service.name,
              reason:
                error instanceof BadRequestException
                  ? String(error.message)
                  : 'Dịch vụ chưa đáp ứng điều kiện xác minh.',
            });
          }
        }

        if (pendingDocuments.length > 0) {
          await transaction.providerApplicationDocument.updateMany({
            where: {
              applicationId,
              id: { in: pendingDocuments.map((item) => item.id) },
              status: ReviewStatus.PENDING,
            },
            data: {
              status: ReviewStatus.VERIFIED,
              reviewNote: null,
              reviewedById: actorId,
              reviewedAt,
            },
          });
        }
        if (eligibleServiceIds.length > 0) {
          await transaction.providerApplicationService.updateMany({
            where: {
              applicationId,
              id: { in: eligibleServiceIds },
              status: ReviewStatus.PENDING,
            },
            data: {
              status: ReviewStatus.VERIFIED,
              reviewNote: null,
              reviewedById: actorId,
              reviewedAt,
            },
          });
        }

        const hasPendingSuggestions = current.serviceSuggestions.some(
          (item) => item.status === ProviderServiceSuggestionStatus.PENDING,
        );
        const hasUnresolvedServices =
          skippedServices.length > 0 ||
          current.services.some(
            (item) => item.status === ReviewStatus.NEEDS_CHANGES,
          );
        const unresolvedDocSections = new Set(
          current.documents
            .filter(
              (doc) =>
                doc.status === ReviewStatus.NEEDS_CHANGES ||
                doc.status === ReviewStatus.REJECTED,
            )
            .map((doc) => providerDocumentSection(doc.type)),
        );
        const checkSections = current.checks
          .filter((item) => item.status === ReviewStatus.PENDING)
          .filter(
            (item) =>
              !unresolvedDocSections.has(item.section) &&
              (item.section !== ProviderApplicationSection.SERVICES ||
                (!hasPendingSuggestions && !hasUnresolvedServices)),
          )
          .map((item) => item.section);
        if (checkSections.length > 0) {
          await transaction.providerApplicationCheck.updateMany({
            where: {
              applicationId,
              section: { in: checkSections },
              status: ReviewStatus.PENDING,
            },
            data: {
              status: ReviewStatus.VERIFIED,
              reviewNote: null,
              reviewedById: actorId,
              reviewedAt,
            },
          });
        }

        await this.recordReview(
          'PROVIDER_APPLICATION_BULK_REVIEWED',
          applicationId,
          actorId,
          {
            verifiedDocuments: String(pendingDocuments.length),
            verifiedServices: String(eligibleServiceIds.length),
            verifiedChecks: String(checkSections.length),
            skippedServices: String(skippedServices.length),
          },
          request,
          transaction,
        );
        return {
          verifiedDocuments: pendingDocuments.length,
          verifiedServices: eligibleServiceIds.length,
          verifiedChecks: checkSections.length,
          skippedServices,
          pendingSuggestions: current.serviceSuggestions.filter(
            (item) => item.status === ProviderServiceSuggestionStatus.PENDING,
          ).length,
        };
      },
      { timeout: 60000, maxWait: 20000 },
    );

    return {
      success: true,
      message: 'Đã xác minh các mục đang chờ và đủ điều kiện.',
      data: result,
    };
  }

  async requestChanges(
    id: string,
    dto: ProviderApplicationDecisionDto,
    actorId: string,
    request: RequestMetadata,
  ) {
    await this.updateDecision(
      id,
      ProviderApplicationStatus.NEEDS_CHANGES,
      dto.reason,
      actorId,
      'PROVIDER_APPLICATION_CHANGES_REQUESTED',
      request,
    );
    return { success: true, message: 'Đã gửi yêu cầu bổ sung hồ sơ.' };
  }

  async reject(
    id: string,
    dto: ProviderApplicationDecisionDto,
    actorId: string,
    request: RequestMetadata,
  ) {
    await this.updateDecision(
      id,
      ProviderApplicationStatus.REJECTED,
      dto.reason,
      actorId,
      'PROVIDER_APPLICATION_REJECTED',
      request,
    );
    return { success: true, message: 'Đã từ chối hồ sơ đăng ký.' };
  }

  approve(id: string, actorId: string, request: RequestMetadata) {
    return (
      this.approvalService ??
      new ApproveProviderApplicationService(
        this.prisma,
        this.audit,
        this.notifications,
        this.mediaStorage,
      )
    ).approve(id, actorId, request);
  }

  private async assertPending(
    id: string,
    client: Prisma.TransactionClient,
    lockCatalog = false,
  ) {
    if (client !== this.prisma) await lockProviderApplication(client, id);
    if (lockCatalog) await lockProviderCatalog(client, id);
    const application = await client.providerApplication.findUnique({
      where: { id },
      include: {
        checks: true,
        documents: true,
        services: { include: { service: { include: { category: true } } } },
        serviceSuggestions: true,
        termsAcceptances: true,
      },
    });
    if (!application) {
      throw new NotFoundException('Không tìm thấy hồ sơ đăng ký nhà cung cấp.');
    }
    assertPendingApplication(application.status);
    return application;
  }

  private async updateDecision(
    id: string,
    status: ProviderApplicationStatus,
    reason: string,
    actorId: string,
    action: string,
    request: RequestMetadata,
  ): Promise<void> {
    await this.prisma.$transaction(
      async (transaction) => {
        const application = await this.assertPending(id, transaction);
        if (
          status === ProviderApplicationStatus.NEEDS_CHANGES &&
          ![
            ...application.checks,
            ...application.documents,
            ...application.services,
          ].some((item) => item.status === ReviewStatus.NEEDS_CHANGES)
        ) {
          throw new BadRequestException(
            'Phải đánh dấu ít nhất một hạng mục cần bổ sung trước.',
          );
        }
        const changed = await transaction.providerApplication.updateMany({
          where: { id, status: ProviderApplicationStatus.PENDING_REVIEW },
          data: {
            status,
            decisionReason: reason,
            reviewedById: actorId,
            reviewedAt: new Date(),
          },
        });
        if (changed.count !== 1) {
          throw new ConflictException(
            'Hồ sơ vừa được xử lý bởi một kiểm duyệt viên khác.',
          );
        }
        await this.audit.record(
          {
            actorInternalAccountId: actorId,
            action,
            resourceType: 'ProviderApplication',
            resourceId: id,
            result: 'SUCCESS',
            metadata: { status, reason },
          },
          request,
          transaction,
        );
        if (status === ProviderApplicationStatus.REJECTED)
          await this.notifications.notifyRejected(
            this.toEmailRecipient(application),
            reason,
            transaction,
          );
        else if (status === ProviderApplicationStatus.NEEDS_CHANGES)
          await this.notifications.notifyChangesRequested(
            this.toEmailRecipient(application),
            reason,
            transaction,
          );
      },
      { timeout: 60000, maxWait: 20000 },
    );
    await this.notifications.flushPending(
      `provider-application-${status.toLowerCase()}`,
    );
  }

  private async recordReview(
    action: string,
    applicationId: string,
    actorId: string,
    metadata: Record<string, string>,
    request: RequestMetadata,
    transaction?: Prisma.TransactionClient,
  ): Promise<void> {
    await this.audit.record(
      {
        actorInternalAccountId: actorId,
        action,
        resourceType: 'ProviderApplication',
        resourceId: applicationId,
        result: 'SUCCESS',
        metadata,
      },
      request,
      transaction,
    );
  }

  private toEmailRecipient(application: {
    id: string;
    userId: string;
    email: string | null;
    legalFullName: string | null;
    revisionNumber: number;
  }) {
    return {
      applicationId: application.id,
      userId: application.userId,
      email: application.email,
      displayName: application.legalFullName,
      revisionNumber: application.revisionNumber,
    };
  }
}
