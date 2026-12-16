import { ConflictException, NotFoundException } from '@nestjs/common';
import {
  InternalRole,
  ProviderApplicationStatus,
  ProviderDocumentType,
  ReviewStatus,
} from '@prisma/client';
import { ProviderApplicationDocumentsService } from './provider-application-documents.service';

describe('ProviderApplicationDocumentsService', () => {
  const applicationId = '7a813785-8ce1-4aa6-84fb-92af85c993f6';
  const documentId = '983433c1-3eb9-46ee-8a7d-937709700a49';
  const userId = '6cd8d6ee-c3d4-4aaf-aa9b-9905477a74c2';

  function createContext() {
    const storedDocument = {
      id: documentId,
      applicationId,
      applicationServiceId: null,
      type: ProviderDocumentType.ID_CARD_FRONT,
      fileUrl: 'https://res.cloudinary.test/private.webp',
      publicId: `lambe/provider-applications/${applicationId}/private`,
      fileFormat: 'webp',
      deliveryType: 'authenticated',
      isPublicCandidate: false,
      status: ReviewStatus.PENDING,
      reviewNote: null,
      reviewedById: null,
      reviewedAt: null,
      createdAt: new Date(),
      updatedAt: new Date(),
    };
    const providerApplication = {
      findFirst: jest.fn().mockResolvedValue({
        id: applicationId,
        userId,
        providerType: 'INDIVIDUAL',
        status: ProviderApplicationStatus.DRAFT,
        documents: [],
        checks: [],
      }),
    };
    const providerApplicationDocument = {
      create: jest.fn().mockResolvedValue(storedDocument),
      findFirst: jest.fn().mockResolvedValue(storedDocument),
      findMany: jest.fn().mockResolvedValue([storedDocument]),
    };
    const providerApplicationCheck = {
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
    };
    const transaction = {
      providerApplication,
      providerApplicationService: { findFirst: jest.fn() },
      $queryRaw: jest.fn().mockResolvedValue([{ id: applicationId }]),
      providerApplicationDocument,
      providerApplicationCheck,
    };
    const prisma = {
      providerApplication,
      providerApplicationDocument,
      providerApplicationCheck,
      providerApplicationService: { findFirst: jest.fn() },
      $transaction: jest.fn(
        (callback: (client: typeof transaction) => Promise<unknown>) =>
          callback(transaction),
      ),
    };
    const audit = { record: jest.fn().mockResolvedValue(undefined) };
    const mediaStorage = {
      uploadImage: jest.fn(),
      uploadPrivateImage: jest.fn().mockResolvedValue({
        url: 'http://res.cloudinary.test/private.webp',
        secureUrl: storedDocument.fileUrl,
        publicId: storedDocument.publicId,
        format: 'webp',
        resourceType: 'image',
        deliveryType: 'authenticated' as const,
      }),
      uploadChatImage: jest.fn(),
      publishPrivateImage: jest.fn(),
      createPrivateDownloadUrl: jest
        .fn()
        .mockReturnValue('https://signed.example.test/temporary'),
      deleteImage: jest.fn().mockResolvedValue(true),
    };
    return {
      service: new ProviderApplicationDocumentsService(
        prisma as never,
        audit as never,
        mediaStorage,
      ),
      prisma,
      audit,
      mediaStorage,
      storedDocument,
    };
  }

  it('uploads KYC privately and omits storage secrets from the response', async () => {
    const { service, mediaStorage } = createContext();

    const result = await service.upload(
      applicationId,
      userId,
      ProviderDocumentType.ID_CARD_FRONT,
      {},
      Buffer.from('image'),
    );

    expect(mediaStorage.uploadPrivateImage).toHaveBeenCalled();
    expect(result.data).not.toHaveProperty('fileUrl');
    expect(result.data).not.toHaveProperty('publicId');
    expect(result.data).not.toHaveProperty('deliveryType');
  });

  it('issues a signed URL only after ownership validation and records access', async () => {
    const { service, prisma, audit, mediaStorage } = createContext();
    const request = { requestId: 'request-id', ipAddress: '127.0.0.1' };

    await expect(
      service.getApplicantAccess(applicationId, documentId, userId, request),
    ).resolves.toEqual({
      success: true,
      data: {
        url: 'https://signed.example.test/temporary',
        fileFormat: 'webp',
      },
    });
    const [ownershipQuery] = prisma.providerApplicationDocument.findFirst.mock
      .calls[0] as unknown as [{ where: { application: { userId: string } } }];
    expect(ownershipQuery.where.application).toEqual({ userId });
    expect(mediaStorage.createPrivateDownloadUrl).toHaveBeenCalledWith(
      expect.any(String),
      'webp',
    );
    expect(audit.record).toHaveBeenCalledWith(
      expect.objectContaining({
        actorUserId: userId,
        action: 'KYC_DOCUMENT_ACCESSED',
      }),
      request,
    );
  });

  it('issues document metadata for an internal KYC reviewer and audits access', async () => {
    const { service, audit } = createContext();
    const reviewerId = '5d87b169-b352-402e-a49b-c5d67bb36274';
    const request = {
      requestId: 'internal-request-id',
      ipAddress: '127.0.0.1',
    };

    await expect(
      service.getInternalAccess(applicationId, documentId, reviewerId, request),
    ).resolves.toEqual({
      success: true,
      data: {
        url: 'https://signed.example.test/temporary',
        fileFormat: 'webp',
      },
    });
    expect(audit.record).toHaveBeenCalledWith(
      expect.objectContaining({
        actorInternalAccountId: reviewerId,
        action: 'KYC_DOCUMENT_ACCESSED',
      }),
      request,
    );
  });

  it('returns all document previews in one audited request', async () => {
    const { service, audit } = createContext();
    const reviewerId = '5d87b169-b352-402e-a49b-c5d67bb36274';

    await expect(
      service.getInternalPreviewGallery(applicationId, reviewerId, {}),
    ).resolves.toEqual({
      success: true,
      data: [
        {
          documentId,
          url: 'https://signed.example.test/temporary',
          fileFormat: 'webp',
        },
      ],
    });
    expect(audit.record).toHaveBeenCalledWith(
      expect.objectContaining({
        actorInternalAccountId: reviewerId,
        action: 'KYC_DOCUMENT_GALLERY_ACCESSED',
        metadata: { documentCount: 1 },
      }),
      {},
    );
  });

  it('refuses legacy public documents even for internal reviewers', async () => {
    const { service, prisma, mediaStorage, storedDocument } = createContext();
    prisma.providerApplicationDocument.findFirst.mockResolvedValue({
      ...storedDocument,
      deliveryType: 'upload',
    });

    await expect(
      service.getInternalAccess(applicationId, documentId, userId, {}),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(mediaStorage.createPrivateDownloadUrl).not.toHaveBeenCalled();
  });

  it('refuses to issue access URLs for legacy public documents', async () => {
    const { service, prisma, mediaStorage, storedDocument } = createContext();
    prisma.providerApplicationDocument.findFirst.mockResolvedValue({
      ...storedDocument,
      deliveryType: 'upload',
    });

    await expect(
      service.getApplicantAccess(applicationId, documentId, userId, {}),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(mediaStorage.createPrivateDownloadUrl).not.toHaveBeenCalled();
  });

  it('cleans up an upload when the application became pending during the network request', async () => {
    const { service, prisma, mediaStorage } = createContext();
    prisma.providerApplication.findFirst
      .mockResolvedValueOnce({
        id: applicationId,
        userId,
        providerType: 'INDIVIDUAL',
        status: ProviderApplicationStatus.DRAFT,
        documents: [],
        checks: [],
      })
      .mockResolvedValue({
        id: applicationId,
        userId,
        providerType: 'INDIVIDUAL',
        status: ProviderApplicationStatus.PENDING_REVIEW,
        documents: [],
        checks: [],
      });
    await expect(
      service.upload(
        applicationId,
        userId,
        ProviderDocumentType.ID_CARD_FRONT,
        {},
        Buffer.from('image'),
      ),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(prisma.providerApplicationDocument.create).not.toHaveBeenCalled();
    expect(mediaStorage.deleteImage).toHaveBeenCalledWith(
      expect.any(String),
      'authenticated',
    );
  });

  it('rejects preview gallery access for an unknown application without auditing', async () => {
    const { service, prisma, audit } = createContext();
    prisma.providerApplication.findFirst.mockResolvedValue(null);

    await expect(
      service.getInternalPreviewGallery(applicationId, userId, {}),
    ).rejects.toBeInstanceOf(NotFoundException);
    expect(audit.record).not.toHaveBeenCalled();
  });

  it('scopes SERVICE_REVIEWER document preview access to expertise documents only', async () => {
    const { service, prisma } = createContext();

    await service.getInternalPreviewGallery(applicationId, userId, {}, [
      InternalRole.SERVICE_REVIEWER,
    ]);

    expect(prisma.providerApplicationDocument.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          applicationId,
          type: {
            in: [
              ProviderDocumentType.PROFESSIONAL_CERTIFICATE,
              ProviderDocumentType.PORTFOLIO,
            ],
          },
        }) as object,
      }),
    );
  });
});
