import { Module } from '@nestjs/common';
import { AuditModule } from '../../infrastructure/audit/audit.module';
import { SePayPaymentGateway } from '../../infrastructure/payment/sepay-payment.gateway';
import { PostgresModule } from '../../infrastructure/persistence/postgres/postgres.module';
import { AuthModule } from '../auth/auth.module';
import { InternalAuthModule } from '../internal-auth/internal-auth.module';
import { AdminWalletService } from './application/admin-wallet.service';
import { SePayReconciliationService } from './application/sepay-reconciliation.service';
import { WalletTopUpSettlementService } from './application/wallet-top-up-settlement.service';
import { WalletService } from './application/wallet.service';
import { WalletIncidentService } from './application/wallet-incident.service';
import {
  AdminWalletIncidentController,
  ProviderWalletIncidentController,
} from './controllers/wallet-incident.controller';
import { AdminWalletController } from './controllers/admin-wallet.controller';
import { ProviderWalletController } from './controllers/provider-wallet.controller';
import { SePayWebhookController } from './controllers/sepay-webhook.controller';

@Module({
  imports: [PostgresModule, AuditModule, AuthModule, InternalAuthModule],
  controllers: [
    ProviderWalletController,
    SePayWebhookController,
    AdminWalletController,
    AdminWalletIncidentController,
    ProviderWalletIncidentController,
  ],
  providers: [
    WalletService,
    WalletTopUpSettlementService,
    SePayReconciliationService,
    SePayPaymentGateway,
    AdminWalletService,
    WalletIncidentService,
  ],
})
export class WalletModule {}
