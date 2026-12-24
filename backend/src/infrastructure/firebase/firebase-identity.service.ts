import {
  Injectable,
  Logger,
  OnModuleInit,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { App, ServiceAccount } from 'firebase-admin/app';
import {
  SUPPORTED_FIREBASE_SIGN_IN_PROVIDERS,
  type FirebaseIdentityVerifier,
  type SupportedFirebaseSignInProvider,
  type VerifiedFirebaseIdentity,
} from '../../modules/auth/application/firebase-identity-verifier.port';

const FIREBASE_SERVICE_ERRORS = new Set([
  'auth/insufficient-permission',
  'auth/internal-error',
  'auth/invalid-credential',
  'auth/project-not-found',
]);

const CREDENTIAL_FAILURE_BY_CODE = new Map([
  ['ENOENT', 'file_not_found'],
  ['ENOTDIR', 'invalid_path'],
  ['EISDIR', 'invalid_path'],
  ['ENAMETOOLONG', 'invalid_path'],
  ['EACCES', 'file_not_readable'],
  ['EPERM', 'file_not_readable'],
  ['ERR_OSSL_UNSUPPORTED', 'invalid_key_format'],
  ['ERR_OSSL_PEM_NO_START_LINE', 'invalid_key_format'],
  ['EAI_AGAIN', 'network_error'],
  ['ECONNRESET', 'network_error'],
  ['ETIMEDOUT', 'network_error'],
]);

function firebaseCredentialFailureReason(error: unknown): string {
  const cause = error instanceof Error ? error.cause : undefined;
  if (!(cause instanceof Error)) return 'unknown';
  if (cause instanceof SyntaxError) return 'invalid_json';

  const code = 'code' in cause ? cause.code : undefined;
  const reason =
    typeof code === 'string' ? CREDENTIAL_FAILURE_BY_CODE.get(code) : undefined;
  if (reason) return reason;

  const message = cause.message;
  if (message.startsWith('invalid_grant: Invalid JWT Signature')) {
    return 'oauth_key_rejected';
  }
  if (message.startsWith('invalid_grant: Invalid JWT: Token must be')) {
    return 'oauth_token_time_rejected';
  }
  if (message.startsWith('invalid_grant')) return 'oauth_invalid_grant';
  if (message.startsWith('invalid_client')) return 'oauth_invalid_client';
  if (message.startsWith('Could not load the default credentials')) {
    return 'default_credentials_unavailable';
  }
  if (/does not contain a (client_email|private_key) field/.test(message)) {
    return 'service_account_fields_missing';
  }
  return 'unknown';
}

@Injectable()
export class FirebaseIdentityService
  implements FirebaseIdentityVerifier, OnModuleInit
{
  private readonly logger = new Logger(FirebaseIdentityService.name);
  private app?: App;

  constructor(private readonly configService: ConfigService) {}

  async onModuleInit(): Promise<void> {
    if (!this.isEnabled()) {
      this.logger.warn('Firebase Authentication is disabled');
      return;
    }

    await this.getFirebaseApp();
    this.logger.log('Firebase Admin initialized');
  }

  async verifyIdToken(idToken: string): Promise<VerifiedFirebaseIdentity> {
    if (!this.isEnabled()) {
      throw new ServiceUnavailableException(
        'Đăng nhập bằng Firebase hiện chưa sẵn sàng.',
      );
    }

    try {
      const [{ getAuth }, app] = await Promise.all([
        import('firebase-admin/auth'),
        this.getFirebaseApp(),
      ]);
      const decodedToken = await getAuth(app).verifyIdToken(idToken, true);
      const signInProvider = decodedToken.firebase?.sign_in_provider;

      if (!this.isSupportedProvider(signInProvider)) {
        throw new UnauthorizedException(
          'Phương thức đăng nhập Firebase không được Lambe hỗ trợ.',
        );
      }

      return {
        uid: decodedToken.uid,
        signInProvider,
        phoneNumber: decodedToken.phone_number,
        email: decodedToken.email,
        displayName:
          typeof decodedToken.name === 'string' ? decodedToken.name : undefined,
      };
    } catch (error: unknown) {
      if (error instanceof UnauthorizedException) throw error;

      const code =
        error instanceof Error &&
        'code' in error &&
        typeof error.code === 'string' &&
        /^(app|auth)\/[a-z][a-z-]{0,63}$/.test(error.code)
          ? error.code
          : 'unknown';

      if (code.startsWith('app/') || FIREBASE_SERVICE_ERRORS.has(code)) {
        const details =
          code === 'app/invalid-credential'
            ? { reason: firebaseCredentialFailureReason(error) }
            : {};
        this.logger.error({
          event: 'firebase.auth.unavailable',
          code,
          ...details,
        });
        throw new ServiceUnavailableException(
          'Máy chủ đang gặp lỗi xác thực Firebase. Vui lòng thử lại sau.',
        );
      }

      this.logger.warn({ event: 'firebase.auth.token_rejected', code });
      throw new UnauthorizedException(
        'Phiên xác thực Firebase không hợp lệ hoặc đã hết hạn.',
      );
    }
  }

  private isSupportedProvider(
    provider: string | undefined,
  ): provider is SupportedFirebaseSignInProvider {
    return SUPPORTED_FIREBASE_SIGN_IN_PROVIDERS.some(
      (supportedProvider) => supportedProvider === provider,
    );
  }

  private isEnabled(): boolean {
    return this.configService.get<boolean>('firebase.enabled') === true;
  }

  async getFirebaseApp(): Promise<App> {
    if (this.app) return this.app;

    const { applicationDefault, cert, getApps, initializeApp } =
      await import('firebase-admin/app');
    const existingApp = getApps()[0];
    if (existingApp) {
      this.app = existingApp;
      return existingApp;
    }

    const serviceAccount = this.configService.get<ServiceAccount>(
      'firebase.serviceAccount',
    );
    this.app = initializeApp({
      credential: serviceAccount ? cert(serviceAccount) : applicationDefault(),
      projectId: this.configService.getOrThrow<string>('firebase.projectId'),
    });

    return this.app;
  }
}
