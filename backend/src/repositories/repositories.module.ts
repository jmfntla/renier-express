import { DeletionRequestRepository } from './deletion-request.repository';
import { InMemoryDeletionRequestRepository } from './deletion-request.repository.memory';
import { PostgresDeletionRequestRepository } from './deletion-request.repository.postgres';
import { Global, InjectionToken, Module, Provider } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../store/app.store';
import { PgService } from '../postgres/pg.service';
import { resolvePersistenceMode } from '../common/utils/persistence-mode';

import { ProfileRepository } from './profile.repository';
import { InMemoryProfileRepository } from './profile.repository.memory';
import { PostgresProfileRepository } from './profile.repository.postgres';
import { InviteLinkRepository } from './invite-link.repository';
import { InMemoryInviteLinkRepository } from './invite-link.repository.memory';
import { PostgresInviteLinkRepository } from './invite-link.repository.postgres';
import { AuthCodeRepository } from './auth-code.repository';
import { InMemoryAuthCodeRepository } from './auth-code.repository.memory';
import { PostgresAuthCodeRepository } from './auth-code.repository.postgres';
import { NotificationRepository } from './notification.repository';
import { InMemoryNotificationRepository } from './notification.repository.memory';
import { PostgresNotificationRepository } from './notification.repository.postgres';
import { AddressRepository } from './address.repository';
import { InMemoryAddressRepository } from './address.repository.memory';
import { PostgresAddressRepository } from './address.repository.postgres';
import { OrderRepository } from './order.repository';
import { InMemoryOrderRepository } from './order.repository.memory';
import { PostgresOrderRepository } from './order.repository.postgres';
import { StopRepository } from './stop.repository';
import { InMemoryStopRepository } from './stop.repository.memory';
import { PostgresStopRepository } from './stop.repository.postgres';
import { OrderStatusHistoryRepository } from './order-status-history.repository';
import { InMemoryOrderStatusHistoryRepository } from './order-status-history.repository.memory';
import { PostgresOrderStatusHistoryRepository } from './order-status-history.repository.postgres';
import { BatchRepository } from './batch.repository';
import { InMemoryBatchRepository } from './batch.repository.memory';
import { PostgresBatchRepository } from './batch.repository.postgres';
import { RiderProfileRepository } from './rider-profile.repository';
import { InMemoryRiderProfileRepository } from './rider-profile.repository.memory';
import { PostgresRiderProfileRepository } from './rider-profile.repository.postgres';
import { ProofOfDeliveryRepository } from './proof-of-delivery.repository';
import { InMemoryProofOfDeliveryRepository } from './proof-of-delivery.repository.memory';
import { PostgresProofOfDeliveryRepository } from './proof-of-delivery.repository.postgres';
import { ProofOfPickupRepository } from './proof-of-pickup.repository';
import { InMemoryProofOfPickupRepository } from './proof-of-pickup.repository.memory';
import { PostgresProofOfPickupRepository } from './proof-of-pickup.repository.postgres';
import { AiTrainingDataRepository } from './ai-training-data.repository';
import { InMemoryAiTrainingDataRepository } from './ai-training-data.repository.memory';
import { PostgresAiTrainingDataRepository } from './ai-training-data.repository.postgres';
import { RiderLocationRepository } from './rider-location.repository';
import { InMemoryRiderLocationRepository } from './rider-location.repository.memory';
import { PostgresRiderLocationRepository } from './rider-location.repository.postgres';
import { DeviceTokenRepository } from './device-token.repository';
import { InMemoryDeviceTokenRepository } from './device-token.repository.memory';
import { PostgresDeviceTokenRepository } from './device-token.repository.postgres';
import { RatingRepository } from './rating.repository';
import { InMemoryRatingRepository } from './rating.repository.memory';
import { PostgresRatingRepository } from './rating.repository.postgres';
import { RemittanceRepository } from './remittance.repository';
import { InMemoryRemittanceRepository } from './remittance.repository.memory';
import { PostgresRemittanceRepository } from './remittance.repository.postgres';
import { ReferenceCodeRepository } from './reference-code.repository';
import { InMemoryReferenceCodeRepository } from './reference-code.repository.memory';
import { PostgresReferenceCodeRepository } from './reference-code.repository.postgres';
import { UnitOfWork } from './unit-of-work';
import { InMemoryUnitOfWork } from './unit-of-work.memory';
import { PostgresUnitOfWork } from './unit-of-work.postgres';
import { NotificationPreferencesRepository } from './notification-preferences.repository';
import { InMemoryNotificationPreferencesRepository } from './notification-preferences.repository.memory';
import { PostgresNotificationPreferencesRepository } from './notification-preferences.repository.postgres';
import { SystemConfigRepository } from './system-config.repository';
import { InMemorySystemConfigRepository } from './system-config.repository.memory';
import { PostgresSystemConfigRepository } from './system-config.repository.postgres';
import { EncryptedArchiveRepository } from './encrypted-archive.repository';
import { InMemoryEncryptedArchiveRepository } from './encrypted-archive.repository.memory';
import { PostgresEncryptedArchiveRepository } from './encrypted-archive.repository.postgres';
import { ArchiveUnlockRepository } from './archive-unlock.repository';
import { InMemoryArchiveUnlockRepository } from './archive-unlock.repository.memory';
import { PostgresArchiveUnlockRepository } from './archive-unlock.repository.postgres';

interface ModeCtors {
  postgres: (pg: PgService) => object;
  memory: (store: AppStore) => object;
}

/**
 * Builds a mode-switched provider: postgres | memory, resolved once at
 * construction from PERSISTENCE_MODE (see resolvePersistenceMode).
 */
function repoProvider(provide: InjectionToken, ctors: ModeCtors): Provider {
  return {
    provide,
    inject: [ConfigService, AppStore, PgService],
    useFactory: (config: ConfigService, store: AppStore, pg: PgService) => {
      const mode = resolvePersistenceMode(config);
      return mode === 'postgres' ? ctors.postgres(pg) : ctors.memory(store);
    },
  };
}

const providers: Provider[] = [
  repoProvider(DeletionRequestRepository, {
    postgres: (pg) => new PostgresDeletionRequestRepository(pg),
    memory: (store) => new InMemoryDeletionRequestRepository(store),
  }),
  repoProvider(ProfileRepository, {
    postgres: (pg) => new PostgresProfileRepository(pg),
    memory: (store) => new InMemoryProfileRepository(store),
  }),
  repoProvider(InviteLinkRepository, {
    postgres: (pg) => new PostgresInviteLinkRepository(pg),
    memory: (store) => new InMemoryInviteLinkRepository(store),
  }),
  repoProvider(AuthCodeRepository, {
    postgres: (pg) => new PostgresAuthCodeRepository(pg),
    memory: (store) => new InMemoryAuthCodeRepository(store),
  }),
  repoProvider(NotificationRepository, {
    postgres: (pg) => new PostgresNotificationRepository(pg),
    memory: (store) => new InMemoryNotificationRepository(store),
  }),
  repoProvider(AddressRepository, {
    postgres: (pg) => new PostgresAddressRepository(pg),
    memory: (store) => new InMemoryAddressRepository(store),
  }),
  repoProvider(OrderRepository, {
    postgres: (pg) => new PostgresOrderRepository(pg),
    memory: (store) => new InMemoryOrderRepository(store),
  }),
  repoProvider(StopRepository, {
    postgres: (pg) => new PostgresStopRepository(pg),
    memory: (store) => new InMemoryStopRepository(store),
  }),
  repoProvider(OrderStatusHistoryRepository, {
    postgres: (pg) => new PostgresOrderStatusHistoryRepository(pg),
    memory: (store) => new InMemoryOrderStatusHistoryRepository(store),
  }),
  repoProvider(BatchRepository, {
    postgres: (pg) => new PostgresBatchRepository(pg),
    memory: (store) => new InMemoryBatchRepository(store),
  }),
  repoProvider(RiderProfileRepository, {
    postgres: (pg) => new PostgresRiderProfileRepository(pg),
    memory: (store) => new InMemoryRiderProfileRepository(store),
  }),
  repoProvider(ProofOfDeliveryRepository, {
    postgres: (pg) => new PostgresProofOfDeliveryRepository(pg),
    memory: (store) => new InMemoryProofOfDeliveryRepository(store),
  }),
  repoProvider(ProofOfPickupRepository, {
    postgres: (pg) => new PostgresProofOfPickupRepository(pg),
    memory: (store) => new InMemoryProofOfPickupRepository(store),
  }),
  repoProvider(AiTrainingDataRepository, {
    postgres: (pg) => new PostgresAiTrainingDataRepository(pg),
    memory: (store) => new InMemoryAiTrainingDataRepository(store),
  }),
  repoProvider(RiderLocationRepository, {
    postgres: (pg) => new PostgresRiderLocationRepository(pg),
    memory: (store) => new InMemoryRiderLocationRepository(store),
  }),
  repoProvider(DeviceTokenRepository, {
    postgres: (pg) => new PostgresDeviceTokenRepository(pg),
    memory: (store) => new InMemoryDeviceTokenRepository(store),
  }),
  repoProvider(RatingRepository, {
    postgres: (pg) => new PostgresRatingRepository(pg),
    memory: (store) => new InMemoryRatingRepository(store),
  }),
  repoProvider(RemittanceRepository, {
    postgres: (pg) => new PostgresRemittanceRepository(pg),
    memory: (store) => new InMemoryRemittanceRepository(store),
  }),
  repoProvider(ReferenceCodeRepository, {
    postgres: (pg) => new PostgresReferenceCodeRepository(pg),
    memory: (store) => new InMemoryReferenceCodeRepository(store),
  }),
  repoProvider(UnitOfWork, {
    postgres: (pg) => new PostgresUnitOfWork(pg),
    memory: () => new InMemoryUnitOfWork(),
  }),
  repoProvider(NotificationPreferencesRepository, {
    postgres: (pg) => new PostgresNotificationPreferencesRepository(pg),
    memory: (store) => new InMemoryNotificationPreferencesRepository(store),
  }),
  repoProvider(SystemConfigRepository, {
    postgres: (pg) => new PostgresSystemConfigRepository(pg),
    memory: () => new InMemorySystemConfigRepository(),
  }),
  repoProvider(EncryptedArchiveRepository, {
    postgres: (pg) => new PostgresEncryptedArchiveRepository(pg),
    memory: (store) => new InMemoryEncryptedArchiveRepository(store),
  }),
  repoProvider(ArchiveUnlockRepository, {
    postgres: (pg) => new PostgresArchiveUnlockRepository(pg),
    memory: (store) => new InMemoryArchiveUnlockRepository(store),
  }),
];

@Global()
@Module({
  providers,
  exports: [
    DeletionRequestRepository,
    ProfileRepository,
    InviteLinkRepository,
    AuthCodeRepository,
    NotificationRepository,
    AddressRepository,
    OrderRepository,
    StopRepository,
    OrderStatusHistoryRepository,
    BatchRepository,
    RiderProfileRepository,
    ProofOfDeliveryRepository,
    ProofOfPickupRepository,
    AiTrainingDataRepository,
    RiderLocationRepository,
    DeviceTokenRepository,
    RatingRepository,
    UnitOfWork,
    ReferenceCodeRepository,
    RemittanceRepository,
    NotificationPreferencesRepository,
    SystemConfigRepository,
    EncryptedArchiveRepository,
    ArchiveUnlockRepository,
  ],
})
export class RepositoriesModule {}
