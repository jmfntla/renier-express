import {
  Global,
  InjectionToken,
  Module,
  Provider,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../store/app.store';
import { SupabaseService } from '../supabase/supabase.service';
import { PgService } from '../postgres/pg.service';
import { resolvePersistenceMode } from '../common/utils/persistence-mode';

import { ProfileRepository } from './profile.repository';
import { InMemoryProfileRepository } from './profile.repository.memory';
import { SupabaseProfileRepository } from './profile.repository.supabase';
import { PostgresProfileRepository } from './profile.repository.postgres';
import { InviteLinkRepository } from './invite-link.repository';
import { InMemoryInviteLinkRepository } from './invite-link.repository.memory';
import { SupabaseInviteLinkRepository } from './invite-link.repository.supabase';
import { PostgresInviteLinkRepository } from './invite-link.repository.postgres';
import { NotificationRepository } from './notification.repository';
import { InMemoryNotificationRepository } from './notification.repository.memory';
import { SupabaseNotificationRepository } from './notification.repository.supabase';
import { PostgresNotificationRepository } from './notification.repository.postgres';
import { AddressRepository } from './address.repository';
import { InMemoryAddressRepository } from './address.repository.memory';
import { SupabaseAddressRepository } from './address.repository.supabase';
import { PostgresAddressRepository } from './address.repository.postgres';
import { OrderRepository } from './order.repository';
import { InMemoryOrderRepository } from './order.repository.memory';
import { SupabaseOrderRepository } from './order.repository.supabase';
import { PostgresOrderRepository } from './order.repository.postgres';
import { StopRepository } from './stop.repository';
import { InMemoryStopRepository } from './stop.repository.memory';
import { SupabaseStopRepository } from './stop.repository.supabase';
import { PostgresStopRepository } from './stop.repository.postgres';
import { OrderStatusHistoryRepository } from './order-status-history.repository';
import { InMemoryOrderStatusHistoryRepository } from './order-status-history.repository.memory';
import { SupabaseOrderStatusHistoryRepository } from './order-status-history.repository.supabase';
import { PostgresOrderStatusHistoryRepository } from './order-status-history.repository.postgres';
import { BatchRepository } from './batch.repository';
import { InMemoryBatchRepository } from './batch.repository.memory';
import { SupabaseBatchRepository } from './batch.repository.supabase';
import { PostgresBatchRepository } from './batch.repository.postgres';
import { RiderProfileRepository } from './rider-profile.repository';
import { InMemoryRiderProfileRepository } from './rider-profile.repository.memory';
import { SupabaseRiderProfileRepository } from './rider-profile.repository.supabase';
import { PostgresRiderProfileRepository } from './rider-profile.repository.postgres';
import { ProofOfDeliveryRepository } from './proof-of-delivery.repository';
import { InMemoryProofOfDeliveryRepository } from './proof-of-delivery.repository.memory';
import { SupabaseProofOfDeliveryRepository } from './proof-of-delivery.repository.supabase';
import { PostgresProofOfDeliveryRepository } from './proof-of-delivery.repository.postgres';
import { ProofOfPickupRepository } from './proof-of-pickup.repository';
import { InMemoryProofOfPickupRepository } from './proof-of-pickup.repository.memory';
import { SupabaseProofOfPickupRepository } from './proof-of-pickup.repository.supabase';
import { PostgresProofOfPickupRepository } from './proof-of-pickup.repository.postgres';
import { AiTrainingDataRepository } from './ai-training-data.repository';
import { InMemoryAiTrainingDataRepository } from './ai-training-data.repository.memory';
import { SupabaseAiTrainingDataRepository } from './ai-training-data.repository.supabase';
import { PostgresAiTrainingDataRepository } from './ai-training-data.repository.postgres';
import { RiderLocationRepository } from './rider-location.repository';
import { InMemoryRiderLocationRepository } from './rider-location.repository.memory';
import { SupabaseRiderLocationRepository } from './rider-location.repository.supabase';
import { PostgresRiderLocationRepository } from './rider-location.repository.postgres';
import { DeviceTokenRepository } from './device-token.repository';
import { InMemoryDeviceTokenRepository } from './device-token.repository.memory';
import { SupabaseDeviceTokenRepository } from './device-token.repository.supabase';
import { PostgresDeviceTokenRepository } from './device-token.repository.postgres';
import { RatingRepository } from './rating.repository';
import { InMemoryRatingRepository } from './rating.repository.memory';
import { SupabaseRatingRepository } from './rating.repository.supabase';
import { PostgresRatingRepository } from './rating.repository.postgres';
import { SystemConfigRepository } from './system-config.repository';
import { InMemorySystemConfigRepository } from './system-config.repository.memory';
import { SupabaseSystemConfigRepository } from './system-config.repository.supabase';
import { PostgresSystemConfigRepository } from './system-config.repository.postgres';

interface ModeCtors {
  postgres: (pg: PgService) => object;
  supabase: (supabase: SupabaseService) => object;
  memory: (store: AppStore) => object;
}

/**
 * Builds a mode-switched provider: postgres | supabase | memory, resolved once
 * at construction from PERSISTENCE_MODE (see resolvePersistenceMode).
 */
function repoProvider(provide: InjectionToken, ctors: ModeCtors): Provider {
  return {
    provide,
    inject: [ConfigService, AppStore, SupabaseService, PgService],
    useFactory: (
      config: ConfigService,
      store: AppStore,
      supabase: SupabaseService,
      pg: PgService,
    ) => {
      const mode = resolvePersistenceMode(config);
      if (mode === 'postgres') return ctors.postgres(pg);
      if (mode === 'supabase') return ctors.supabase(supabase);
      return ctors.memory(store);
    },
  };
}

const providers: Provider[] = [
  repoProvider(ProfileRepository, {
    postgres: (pg) => new PostgresProfileRepository(pg),
    supabase: (s) => new SupabaseProfileRepository(s),
    memory: (store) => new InMemoryProfileRepository(store),
  }),
  repoProvider(InviteLinkRepository, {
    postgres: (pg) => new PostgresInviteLinkRepository(pg),
    supabase: (s) => new SupabaseInviteLinkRepository(s),
    memory: (store) => new InMemoryInviteLinkRepository(store),
  }),
  repoProvider(NotificationRepository, {
    postgres: (pg) => new PostgresNotificationRepository(pg),
    supabase: (s) => new SupabaseNotificationRepository(s),
    memory: (store) => new InMemoryNotificationRepository(store),
  }),
  repoProvider(AddressRepository, {
    postgres: (pg) => new PostgresAddressRepository(pg),
    supabase: (s) => new SupabaseAddressRepository(s),
    memory: (store) => new InMemoryAddressRepository(store),
  }),
  repoProvider(OrderRepository, {
    postgres: (pg) => new PostgresOrderRepository(pg),
    supabase: (s) => new SupabaseOrderRepository(s),
    memory: (store) => new InMemoryOrderRepository(store),
  }),
  repoProvider(StopRepository, {
    postgres: (pg) => new PostgresStopRepository(pg),
    supabase: (s) => new SupabaseStopRepository(s),
    memory: (store) => new InMemoryStopRepository(store),
  }),
  repoProvider(OrderStatusHistoryRepository, {
    postgres: (pg) => new PostgresOrderStatusHistoryRepository(pg),
    supabase: (s) => new SupabaseOrderStatusHistoryRepository(s),
    memory: (store) => new InMemoryOrderStatusHistoryRepository(store),
  }),
  repoProvider(BatchRepository, {
    postgres: (pg) => new PostgresBatchRepository(pg),
    supabase: (s) => new SupabaseBatchRepository(s),
    memory: (store) => new InMemoryBatchRepository(store),
  }),
  repoProvider(RiderProfileRepository, {
    postgres: (pg) => new PostgresRiderProfileRepository(pg),
    supabase: (s) => new SupabaseRiderProfileRepository(s),
    memory: (store) => new InMemoryRiderProfileRepository(store),
  }),
  repoProvider(ProofOfDeliveryRepository, {
    postgres: (pg) => new PostgresProofOfDeliveryRepository(pg),
    supabase: (s) => new SupabaseProofOfDeliveryRepository(s),
    memory: (store) => new InMemoryProofOfDeliveryRepository(store),
  }),
  repoProvider(ProofOfPickupRepository, {
    postgres: (pg) => new PostgresProofOfPickupRepository(pg),
    supabase: (s) => new SupabaseProofOfPickupRepository(s),
    memory: (store) => new InMemoryProofOfPickupRepository(store),
  }),
  repoProvider(AiTrainingDataRepository, {
    postgres: (pg) => new PostgresAiTrainingDataRepository(pg),
    supabase: (s) => new SupabaseAiTrainingDataRepository(s),
    memory: (store) => new InMemoryAiTrainingDataRepository(store),
  }),
  repoProvider(RiderLocationRepository, {
    postgres: (pg) => new PostgresRiderLocationRepository(pg),
    supabase: (s) => new SupabaseRiderLocationRepository(s),
    memory: (store) => new InMemoryRiderLocationRepository(store),
  }),
  repoProvider(DeviceTokenRepository, {
    postgres: (pg) => new PostgresDeviceTokenRepository(pg),
    supabase: (s) => new SupabaseDeviceTokenRepository(s),
    memory: (store) => new InMemoryDeviceTokenRepository(store),
  }),
  repoProvider(RatingRepository, {
    postgres: (pg) => new PostgresRatingRepository(pg),
    supabase: (s) => new SupabaseRatingRepository(s),
    memory: (store) => new InMemoryRatingRepository(store),
  }),
  repoProvider(SystemConfigRepository, {
    postgres: (pg) => new PostgresSystemConfigRepository(pg),
    supabase: (s) => new SupabaseSystemConfigRepository(s),
    memory: () => new InMemorySystemConfigRepository(),
  }),
];

@Global()
@Module({
  providers,
  exports: [
    ProfileRepository,
    InviteLinkRepository,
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
    SystemConfigRepository,
  ],
})
export class RepositoriesModule {}
