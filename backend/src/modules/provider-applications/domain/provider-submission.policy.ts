import { BadRequestException } from '@nestjs/common';
import {
  Prisma,
  ProviderDocumentType,
  ProviderServiceSuggestionStatus,
  ProviderType,
} from '@prisma/client';
import { CURRENT_PROVIDER_TERMS_VERSION } from '../constants/provider-terms.constants';
import { assertProviderAdult } from '../../../common/validation/provider-birth-date.policy';
import { assertProviderServiceEligible } from './provider-service-eligibility.policy';

export type SubmittableApplication = Prisma.ProviderApplicationGetPayload<{
  include: {
    documents: true;
    services: { include: { service: { include: { category: true } } } };
    serviceSuggestions: true;
    termsAcceptances: true;
    checks: true;
  };
}>;

export function assertProviderSubmissionComplete(
  application: SubmittableApplication,
): void {
  if (application.providerType !== ProviderType.INDIVIDUAL) {
    throw new BadRequestException(
      'Hệ thống chỉ tiếp nhận hồ sơ đối tác cá nhân.',
    );
  }

  const missing: string[] = [];
  if (!application.email) missing.push('email liên hệ');
  if (!application.legalFullName) missing.push('họ tên pháp lý');
  if (!application.birthDate) missing.push('ngày sinh');
  else assertProviderAdult(application.birthDate);
  if (!application.nationalIdEncrypted) missing.push('số CCCD được bảo vệ');
  if (application.experienceYears === null) missing.push('số năm kinh nghiệm');

  const requiredDocuments = [
    ProviderDocumentType.PORTRAIT,
    ProviderDocumentType.ID_CARD_FRONT,
    ProviderDocumentType.ID_CARD_BACK,
    ProviderDocumentType.IDENTITY_SELFIE,
  ];
  for (const type of requiredDocuments) {
    if (
      !application.documents.some(
        (doc) =>
          doc.type === type &&
          doc.status !== 'REJECTED' &&
          doc.deliveryType === 'authenticated' &&
          doc.fileFormat,
      )
    ) {
      missing.push(`tài liệu được bảo vệ ${type}`);
    }
  }
  if (!application.services.length && !application.serviceSuggestions.length)
    missing.push('ít nhất một dịch vụ hoặc đề xuất dịch vụ');
  if (
    application.serviceSuggestions.some(
      (suggestion) =>
        suggestion.status === ProviderServiceSuggestionStatus.REJECTED,
    )
  )
    missing.push('xử lý các đề xuất dịch vụ bị từ chối');
  if (
    !application.termsAcceptances.some(
      (item) => item.termsVersion === CURRENT_PROVIDER_TERMS_VERSION,
    )
  )
    missing.push('điều khoản hiện hành');
  if (missing.length)
    throw new BadRequestException(`Hồ sơ chưa đầy đủ: ${missing.join(', ')}.`);
  for (const item of application.services)
    assertProviderServiceEligible(
      item,
      application.experienceYears,
      application.documents,
      false,
    );
}
