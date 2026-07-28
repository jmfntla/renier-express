import { Global, Module, Provider } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../store/app.store';
import { SupabaseService } from '../supabase/supabase.service';
import { resolvePersistenceMode } from '../common/utils/persistence-mode';
import { ProfileRepository } from './profile.repository';
import { InMemoryProfileRepository } from './profile.repository.memory';
import { SupabaseProfileRepository } from './profile.repository.supabase';
import { InviteLinkRepository } from './invite-link.repository';
import { InMemoryInviteLinkRepository } from './invite-link.repository.memory';
import { SupabaseInviteLinkRepository } from './invite-link.repository.supabase';
import { NotificationRepository } from './notification.repository';
import { InMemoryNotificationRepository } from './notification.repository.memory';
import { SupabaseNotificationRepository } from './notification.repository.supabase';
import { AddressRepository } from './address.repository';
import { InMemoryAddressRepository } from './address.repository.memory';
import { SupabaseAddressRepository } from './address.repository.supabase';
import { OrderRepository } from './order.repository';
import { InMemoryOrderRepository } from './order.repository.memory';
import { SupabaseOrderRepository } from './order.repository.supabase';
import { StopRepository } from './stop.repository';
import { InMemoryStopRepository } from './stop.repository.memory';
import { SupabaseStopRepository } from './stop.repository.supabase';
import { OrderStatusHistoryRepository } from './order-status-history.repository';
import { InMemoryOrderStatusHistoryRepository } from './order-status-history.repository.memory';
import { SupabaseOrderStatusHistoryRepository } from './order-status-history.repository.supabase';
import { BatchRepository } from './batch.repository';
import { InMemoryBatchRepository } from './batch.repository.memory';
import { SupabaseBatchRepository } from './batch.repository.supabase';
import { RiderProfileRepository } from './rider-profile.repository';
import { InMemoryRiderProfileRepository } from './rider-profile.repository.memory';
import { SupabaseRiderProfileRepository } from './rider-profile.repository.supabase';
import { ProofOfDeliveryRepository } from './proof-of-delivery.repository';
import { InMemoryProofOfDeliveryRepository } from './proof-of-delivery.repository.memory';
import { SupabaseProofOfDeliveryRepository } from './proof-of-delivery.repository.supabase';
import { ProofOfPickupRepository } from './proof-of-pickup.repository';
import { InMemoryProofOfPickupRepository } from './proof-of-pickup.repository.memory';
import { SupabaseProofOfPickupRepository } from './proof-of-pickup.repository.supabase';
import { AiTrainingDataRepository } from './ai-training-data.repository';
import { InMemoryAiTrainingDataRepository } from './ai-training-data.repository.memory';
import { SupabaseAiTrainingDataRepository } from './ai-training-data.repository.supabase';
import { RiderLocationRepository } from './rider-location.repository';
import { InMemoryRiderLocationRepository } from './rider-location.repository.memory';
import { SupabaseRiderLocationRepository } from './rider-location.repository.supabase';
import { DeviceTokenRepository } from './device-token.repository';
import { InMemoryDeviceTokenRepository } from './device-token.repository.memory';
import { SupabaseDeviceTokenRepository } from './device-token.repository.supabase';
import { RatingRepository } from './rating.repository';
import { InMemoryRatingRepository } from './rating.repository.memory';
import { SupabaseRatingRepository } from './rating.repository.supabase';

const profileRepositoryProvider: Provider = {
  provide: ProfileRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseProfileRepository(supabase)
      : new InMemoryProfileRepository(store),
};

const inviteLinkRepositoryProvider: Provider = {
  provide: InviteLinkRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseInviteLinkRepository(supabase)
      : new InMemoryInviteLinkRepository(store),
};

const notificationRepositoryProvider: Provider = {
  provide: NotificationRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseNotificationRepository(supabase)
      : new InMemoryNotificationRepository(store),
};

const addressRepositoryProvider: Provider = {
  provide: AddressRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseAddressRepository(supabase)
      : new InMemoryAddressRepository(store),
};

const orderRepositoryProvider: Provider = {
  provide: OrderRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseOrderRepository(supabase)
      : new InMemoryOrderRepository(store),
};

const stopRepositoryProvider: Provider = {
  provide: StopRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseStopRepository(supabase)
      : new InMemoryStopRepository(store),
};

const orderStatusHistoryRepositoryProvider: Provider = {
  provide: OrderStatusHistoryRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseOrderStatusHistoryRepository(supabase)
      : new InMemoryOrderStatusHistoryRepository(store),
};

const batchRepositoryProvider: Provider = {
  provide: BatchRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseBatchRepository(supabase)
      : new InMemoryBatchRepository(store),
};

const riderProfileRepositoryProvider: Provider = {
  provide: RiderProfileRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseRiderProfileRepository(supabase)
      : new InMemoryRiderProfileRepository(store),
};

const proofOfDeliveryRepositoryProvider: Provider = {
  provide: ProofOfDeliveryRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseProofOfDeliveryRepository(supabase)
      : new InMemoryProofOfDeliveryRepository(store),
};

const proofOfPickupRepositoryProvider: Provider = {
  provide: ProofOfPickupRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseProofOfPickupRepository(supabase)
      : new InMemoryProofOfPickupRepository(store),
};

const aiTrainingDataRepositoryProvider: Provider = {
  provide: AiTrainingDataRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseAiTrainingDataRepository(supabase)
      : new InMemoryAiTrainingDataRepository(store),
};

const riderLocationRepositoryProvider: Provider = {
  provide: RiderLocationRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseRiderLocationRepository(supabase)
      : new InMemoryRiderLocationRepository(store),
};

const deviceTokenRepositoryProvider: Provider = {
  provide: DeviceTokenRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseDeviceTokenRepository(supabase)
      : new InMemoryDeviceTokenRepository(store),
};

const ratingRepositoryProvider: Provider = {
  provide: RatingRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    config: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ) =>
    resolvePersistenceMode(config) === 'supabase'
      ? new SupabaseRatingRepository(supabase)
      : new InMemoryRatingRepository(store),
};

@Global()
@Module({
  providers: [
    profileRepositoryProvider,
    inviteLinkRepositoryProvider,
    notificationRepositoryProvider,
    addressRepositoryProvider,
    orderRepositoryProvider,
    stopRepositoryProvider,
    orderStatusHistoryRepositoryProvider,
    batchRepositoryProvider,
    riderProfileRepositoryProvider,
    proofOfDeliveryRepositoryProvider,
    proofOfPickupRepositoryProvider,
    aiTrainingDataRepositoryProvider,
    riderLocationRepositoryProvider,
    deviceTokenRepositoryProvider,
    ratingRepositoryProvider,
  ],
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
  ],
})
export class RepositoriesModule {}
