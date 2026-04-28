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

@Global()
@Module({
  providers: [
    profileRepositoryProvider,
    inviteLinkRepositoryProvider,
    notificationRepositoryProvider,
    addressRepositoryProvider,
  ],
  exports: [
    ProfileRepository,
    InviteLinkRepository,
    NotificationRepository,
    AddressRepository,
  ],
})
export class RepositoriesModule {}
