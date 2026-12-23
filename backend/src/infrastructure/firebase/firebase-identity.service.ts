import {
  Injectable,
  Logger,
  OnModuleInit,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { App } from 'firebase-admin/app';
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
    this.logger.log('Firebase Admin connected successfully');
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
        this.logger.error({ event: 'firebase.auth.unavailable', code });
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

    const { applicationDefault, getApps, initializeApp } =
      await import('firebase-admin/app');
    const existingApp = getApps()[0];
    this.app =
      existingApp ||
      initializeApp({
        credential: applicationDefault(),
        projectId: this.configService.getOrThrow<string>('firebase.projectId'),
      });

    return this.app;
  }
}
