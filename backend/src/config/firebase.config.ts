import { registerAs } from '@nestjs/config';

function parseServiceAccount(json: string, projectId: string) {
  let parsed: unknown;
  try {
    parsed = JSON.parse(json);
  } catch {
    throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON must contain valid JSON');
  }

  const account =
    parsed && typeof parsed === 'object'
      ? (parsed as Record<string, unknown>)
      : {};
  const { type, project_id, client_email, private_key, private_key_id } =
    account;
  if (
    type !== 'service_account' ||
    typeof project_id !== 'string' ||
    typeof client_email !== 'string' ||
    !client_email.trim() ||
    typeof private_key !== 'string' ||
    !private_key.trim()
  ) {
    throw new Error(
      'FIREBASE_SERVICE_ACCOUNT_JSON must contain a Firebase service account',
    );
  }
  if (project_id !== projectId) {
    throw new Error(
      'FIREBASE_SERVICE_ACCOUNT_JSON must match FIREBASE_PROJECT_ID',
    );
  }

  return {
    type,
    projectId,
    clientEmail: client_email,
    privateKey: private_key,
    private_key_id:
      typeof private_key_id === 'string' ? private_key_id : undefined,
  };
}

export default registerAs('firebase', () => {
  const enabled = process.env.FIREBASE_ENABLED === 'true';
  const projectId = process.env.FIREBASE_PROJECT_ID?.trim() ?? '';
  const authEmulatorHost =
    process.env.FIREBASE_AUTH_EMULATOR_HOST?.trim() ?? '';
  const serviceAccountJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim();

  return {
    enabled,
    projectId,
    authEmulatorHost,
    serviceAccount:
      enabled && !authEmulatorHost && serviceAccountJson
        ? parseServiceAccount(serviceAccountJson, projectId)
        : undefined,
  };
});
