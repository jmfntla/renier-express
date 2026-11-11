import { AccountDeletionModule } from './modules/account-deletion/account-deletion.module';
import { ArchiveModule } from './modules/archive/archive.module';
import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { AuthModule } from './modules/auth/auth.module';
import { MailModule } from './modules/mail/mail.module';
import { UserModule } from './modules/user/user.module';
import { AddressModule } from './modules/address/address.module';
import { BookingModule } from './modules/booking/booking.module';
import { BatchModule } from './modules/batch/batch.module';
import { RouteModule } from './modules/route/route.module';
import { StatusModule } from './modules/status/status.module';
import { PodModule } from './modules/pod/pod.module';
import { PickupProofModule } from './modules/pickup-proof/pickup-proof.module';
import { NotificationModule } from './modules/notification/notification.module';
import { AiModule } from './modules/ai/ai.module';
import { AnalyticsModule } from './modules/analytics/analytics.module';
import { DownloadModule } from './modules/download/download.module';
import { UploadModule } from './modules/upload/upload.module';
import { GpsModule } from './modules/gps/gps.module';
import { RiderModule } from './modules/rider/rider.module';
import { RatingModule } from './modules/rating/rating.module';
import { ReconciliationModule } from './modules/reconciliation/reconciliation.module';
import { AccountModule } from './modules/account/account.module';
import { SettingsModule } from './modules/settings/settings.module';
import { RetentionModule } from './modules/retention/retention.module';
import { SimulationModule } from './modules/simulation/simulation.module';
import { SimulationJournalGuardService } from './modules/simulation/simulation-journal-guard.service';
import { TestSupportModule } from './modules/test-support/test-support.module';
import { ClockModule } from './common/clock/clock.module';
import { ArchiveCryptoModule } from './common/crypto/archive-crypto.module';
import { StoreModule } from './store/store.module';
import { SystemConfigBootstrapService } from './store/system-config-bootstrap.service';
import { NotificationPreferencesBootstrapService } from './store/notification-preferences-bootstrap.service';
import { PostgresModule } from './postgres/postgres.module';
import { RepositoriesModule } from './repositories/repositories.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    // Global rate limiting. Defends every route against brute-force /
    // credential-stuffing / DoS (auth routes add tighter per-route limits via
    // @Throttle). Skipped under Jest and when DISABLE_RATE_LIMIT=true so
    // deterministic test runs are not throttled.
    ThrottlerModule.forRoot({
      throttlers: [{ ttl: 60_000, limit: 300 }],
      skipIf: () =>
        process.env.NODE_ENV === 'test' ||
        process.env.DISABLE_RATE_LIMIT === 'true',
    }),
    StoreModule,
    ClockModule,
    ArchiveCryptoModule,
    PostgresModule,
    RepositoriesModule,
    SettingsModule,
    RetentionModule,
    MailModule,
    NotificationModule,
    AuthModule,
    UserModule,
    AddressModule,
    BookingModule,
    BatchModule,
    RouteModule,
    StatusModule,
    PodModule,
    PickupProofModule,
    AiModule,
    AnalyticsModule,
    DownloadModule,
    UploadModule,
    GpsModule,
    RiderModule,
    RatingModule,
    ReconciliationModule,
    AccountModule,
    AccountDeletionModule,
    ArchiveModule,
    TestSupportModule,
    // Bootstrap-time exclusion, not a runtime check: with the flag off the
    // simulation routes are never registered, so a misconfigured guard cannot
    // expose a clock-manipulation endpoint in production.
    ...(process.env.SIMULATION_ENABLED === 'true' ? [SimulationModule] : []),
  ],
  controllers: [AppController],
  providers: [
    // Registered globally so ThrottlerModule's limits actually apply. Without
    // this the module's config is inert and only controllers that declare
    // @UseGuards(ThrottlerGuard) themselves are ever rate limited.
    { provide: APP_GUARD, useClass: ThrottlerGuard },
    AppService,
    SystemConfigBootstrapService,
    NotificationPreferencesBootstrapService,
    // Registered unconditionally, unlike SimulationModule above. The
    // simulation journal is attached to the schema as triggers, so it outlives
    // the process that switched it on — an environment that boots with the
    // flag off has to actively take them back off.
    SimulationJournalGuardService,
  ],
})
export class AppModule {}
