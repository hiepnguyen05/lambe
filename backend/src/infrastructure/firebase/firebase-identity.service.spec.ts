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

  it('reports missing Firebase Admin permissions with a safe error code', async () => {
    const code = 'auth/insufficient-permission';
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
  });

  it.each([
    [
      Object.assign(new Error('/private/path'), { code: 'ENOENT' }),
      'file_not_found',
    ],
    [
      Object.assign(new Error('/private/path'), { code: 'EACCES' }),
      'file_not_readable',
    ],
    [new SyntaxError('private JSON fragment'), 'invalid_json'],
    [
      new Error('invalid_grant: Invalid JWT Signature. private detail'),
      'oauth_key_rejected',
    ],
    [new Error('unrecognized private detail'), 'unknown'],
  ])(
    'reports the credential failure using only a safe reason',
    async (cause, reason) => {
      const code = 'app/invalid-credential';
      const log = jest.spyOn(Logger.prototype, 'error').mockImplementation();
      const failure = Object.assign(new Error('private detail', { cause }), {
        code,
      });
      jest.spyOn(service, 'getFirebaseApp').mockRejectedValue(failure);

      await expect(service.verifyIdToken('session')).rejects.toMatchObject({
        status: HttpStatus.SERVICE_UNAVAILABLE,
      });
      expect(log.mock.calls).toEqual([
        [{ event: 'firebase.auth.unavailable', code, reason }],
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
