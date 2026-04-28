import { Provider } from '@nestjs/common';
import { NotificationRepository } from './notification.repository';
import { InMemoryNotificationRepository } from './notification.repository.memory';

export const inMemoryNotificationRepositoryProvider: Provider = {
  provide: NotificationRepository,
  useClass: InMemoryNotificationRepository,
};
