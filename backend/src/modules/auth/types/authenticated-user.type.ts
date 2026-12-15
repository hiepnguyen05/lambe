export interface AuthenticatedUser {
  userId: string;
  authExpiresAt?: number;
  phone: string;
  sessionId: string;
}
