import { Module, Provider } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NotificationController } from './notification.controller';
import { NotificationService } from './notification.service';
import { NotificationRepository } from '../../repositories/notification.repository';
import { InMemoryNotificationRepository } from '../../repositories/notification.repository.memory';
import { SupabaseNotificationRepository } from '../../repositories/notification.repository.supabase';
import { AppStore } from '../../store/app.store';
import { SupabaseService } from '../../supabase/supabase.service';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';

const notificationRepositoryProvider: Provider = {
  provide: NotificationRepository,
  inject: [ConfigService, AppStore, SupabaseService],
  useFactory: (
    configService: ConfigService,
    store: AppStore,
    supabase: SupabaseService,
  ): NotificationRepository => {
    const mode = resolvePersistenceMode(configService);
    return mode === 'supabase'
      ? new SupabaseNotificationRepository(supabase)
      : new InMemoryNotificationRepository(store);
  },
};

@Module({
  controllers: [NotificationController],
  providers: [NotificationService, notificationRepositoryProvider],
  exports: [NotificationService],
})
export class NotificationModule {}
