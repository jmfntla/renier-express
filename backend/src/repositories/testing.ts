import { Provider } from '@nestjs/common';
import { AddressRepository } from './address.repository';
import { InMemoryAddressRepository } from './address.repository.memory';
import { NotificationRepository } from './notification.repository';
import { InMemoryNotificationRepository } from './notification.repository.memory';

export const inMemoryAddressRepositoryProvider: Provider = {
  provide: AddressRepository,
  useClass: InMemoryAddressRepository,
};

export const inMemoryNotificationRepositoryProvider: Provider = {
  provide: NotificationRepository,
  useClass: InMemoryNotificationRepository,
};
