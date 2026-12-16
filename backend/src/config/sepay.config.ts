import { registerAs } from '@nestjs/config';

export default registerAs('sepay', () => ({
  enabled: process.env.SEPAY_ENABLED === 'true',
  environment: process.env.SEPAY_ENVIRONMENT || 'sandbox',
  merchantId: process.env.SEPAY_MERCHANT_ID || '',
  secretKey: process.env.SEPAY_SECRET_KEY || '',
  ipnSecretKey: process.env.SEPAY_IPN_SECRET_KEY || '',
  publicBaseUrl: process.env.SEPAY_PUBLIC_BASE_URL || '',
  ipnUrl: process.env.SEPAY_IPN_URL || '',
  bankCode: process.env.SEPAY_BANK_CODE || '',
  bankName: process.env.SEPAY_BANK_NAME || '',
  accountNumber: process.env.SEPAY_ACCOUNT_NUMBER || '',
  accountName: process.env.SEPAY_ACCOUNT_NAME || '',
  qrTemplate: process.env.SEPAY_QR_TEMPLATE || 'compact',
}));
