import { HttpStatus, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { FirebaseIdentityService } from './firebase-identity.service';

describe('FirebaseIdentityService verification failures', () => {
  let service: FirebaseIdentityService;

  beforeEach(() => {
    service = new FirebaseIdentityService(
      new ConfigService({ firebase: { enabled: true } }),
    );
  });

  afterEach(() => jest.restoreAllMocks());

  it.each(['app/invalid-credential', 'auth/insufficient-permission'])(
    'reports %s as a service failure with only the error code in logs',
    async (code) => {
      const log = jest.spyOn(Logger.prototype, 'error').mockImplementation();
      jest
        .spyOn(service, 'getFirebaseApp')
        .mockRejectedValue(
          Object.assign(new Error('private Firebase error detail'), { code }),
        );

      await expect(service.verifyIdToken('session')).rejects.toMatchObject({
        status: HttpStatus.SERVICE_UNAVAILABLE,
      });
      expect(log.mock.calls).toEqual([
        [{ event: 'firebase.auth.unavailable', code }],
      ]);
    },
  );

  it.each(['auth/id-token-expired', 'auth/id-token-revoked'])(
    'rejects %s as an invalid session',
    async (code) => {
      const log = jest.spyOn(Logger.prototype, 'warn').mockImplementation();
      jest
        .spyOn(service, 'getFirebaseApp')
        .mockRejectedValue(Object.assign(new Error(), { code }));

      await expect(service.verifyIdToken('session')).rejects.toMatchObject({
        status: HttpStatus.UNAUTHORIZED,
      });
      expect(log.mock.calls).toEqual([
        [{ event: 'firebase.auth.token_rejected', code }],
      ]);
    },
  );
});
