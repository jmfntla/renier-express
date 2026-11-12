import { DeletionRequestRepository } from './deletion-request.repository';
import { InMemoryDeletionRequestRepository } from './deletion-request.repository.memory';
import { ConfigService } from '@nestjs/config';
import { MailService } from '../modules/mail/mail.service';
import { LogMailTransport } from '../modules/mail/transports/log.transport';
import { Provider } from '@nestjs/common';
import { AddressRepository } from './address.repository';
import { InMemoryAddressRepository } from './address.repository.memory';
import { AuthCodeRepository } from './auth-code.repository';
import { InMemoryAuthCodeRepository } from './auth-code.repository.memory';
import { NotificationRepository } from './notification.repository';
import { InMemoryNotificationRepository } from './notification.repository.memory';
import { OrderStatusHistoryRepository } from './order-status-history.repository';
import { InMemoryOrderStatusHistoryRepository } from './order-status-history.repository.memory';
import { OrderRepository } from './order.repository';
import { InMemoryOrderRepository } from './order.repository.memory';
import { ProfileRepository } from './profile.repository';
import { InMemoryProfileRepository } from './profile.repository.memory';
import { StopRepository } from './stop.repository';
import { InMemoryStopRepository } from './stop.repository.memory';
import { BatchRepository } from './batch.repository';
import { InMemoryBatchRepository } from './batch.repository.memory';
import { RiderProfileRepository } from './rider-profile.repository';
import { InMemoryRiderProfileRepository } from './rider-profile.repository.memory';
import { ProofOfDeliveryRepository } from './proof-of-delivery.repository';
import { InMemoryProofOfDeliveryRepository } from './proof-of-delivery.repository.memory';
import { ProofOfPickupRepository } from './proof-of-pickup.repository';
import { InMemoryProofOfPickupRepository } from './proof-of-pickup.repository.memory';
import { AiTrainingDataRepository } from './ai-training-data.repository';
import { InMemoryAiTrainingDataRepository } from './ai-training-data.repository.memory';
import { RatingRepository } from './rating.repository';
import { InMemoryRatingRepository } from './rating.repository.memory';
import { RiderLocationRepository } from './rider-location.repository';
import { InMemoryRiderLocationRepository } from './rider-location.repository.memory';
import { ReferenceCodeRepository } from './reference-code.repository';
import { InMemoryReferenceCodeRepository } from './reference-code.repository.memory';
import { UnitOfWork } from './unit-of-work';
import { InMemoryUnitOfWork } from './unit-of-work.memory';
import { EncryptedArchiveRepository } from './encrypted-archive.repository';
import { InMemoryEncryptedArchiveRepository } from './encrypted-archive.repository.memory';
import { ArchiveUnlockRepository } from './archive-unlock.repository';
import { InMemoryArchiveUnlockRepository } from './archive-unlock.repository.memory';

export const inMemoryAddressRepositoryProvider: Provider = {
  provide: AddressRepository,
  useClass: InMemoryAddressRepository,
};

export const inMemoryAuthCodeRepositoryProvider: Provider = {
  provide: AuthCodeRepository,
  useClass: InMemoryAuthCodeRepository,
};

export const inMemoryNotificationRepositoryProvider: Provider = {
  provide: NotificationRepository,
  useClass: InMemoryNotificationRepository,
};

export const inMemoryOrderRepositoryProvider: Provider = {
  provide: OrderRepository,
  useClass: InMemoryOrderRepository,
};

export const inMemoryOrderStatusHistoryRepositoryProvider: Provider = {
  provide: OrderStatusHistoryRepository,
  useClass: InMemoryOrderStatusHistoryRepository,
};

export const inMemoryProfileRepositoryProvider: Provider = {
  provide: ProfileRepository,
  useClass: InMemoryProfileRepository,
};

export const inMemoryStopRepositoryProvider: Provider = {
  provide: StopRepository,
  useClass: InMemoryStopRepository,
};

export const inMemoryBatchRepositoryProvider: Provider = {
  provide: BatchRepository,
  useClass: InMemoryBatchRepository,
};

export const inMemoryRiderProfileRepositoryProvider: Provider = {
  provide: RiderProfileRepository,
  useClass: InMemoryRiderProfileRepository,
};

export const inMemoryProofOfDeliveryRepositoryProvider: Provider = {
  provide: ProofOfDeliveryRepository,
  useClass: InMemoryProofOfDeliveryRepository,
};

export const inMemoryProofOfPickupRepositoryProvider: Provider = {
  provide: ProofOfPickupRepository,
  useClass: InMemoryProofOfPickupRepository,
};

export const inMemoryAiTrainingDataRepositoryProvider: Provider = {
  provide: AiTrainingDataRepository,
  useClass: InMemoryAiTrainingDataRepository,
};

export const inMemoryRatingRepositoryProvider: Provider = {
  provide: RatingRepository,
  useClass: InMemoryRatingRepository,
};

export const inMemoryRiderLocationRepositoryProvider: Provider = {
  provide: RiderLocationRepository,
  useClass: InMemoryRiderLocationRepository,
};

export const inMemoryReferenceCodeRepositoryProvider: Provider = {
  provide: ReferenceCodeRepository,
  useClass: InMemoryReferenceCodeRepository,
};

export const inMemoryUnitOfWorkProvider: Provider = {
  provide: UnitOfWork,
  useClass: InMemoryUnitOfWork,
};

/** Mail for service tests that exercise notification dispatch. No network. */
export const logMailServiceProvider: Provider = {
  provide: MailService,
  useFactory: () =>
    new MailService(new LogMailTransport(), new ConfigService()),
};

export const inMemoryDeletionRequestRepositoryProvider: Provider = {
  provide: DeletionRequestRepository,
  useClass: InMemoryDeletionRequestRepository,
};

export const inMemoryEncryptedArchiveRepositoryProvider: Provider = {
  provide: EncryptedArchiveRepository,
  useClass: InMemoryEncryptedArchiveRepository,
};

export const inMemoryArchiveUnlockRepositoryProvider: Provider = {
  provide: ArchiveUnlockRepository,
  useClass: InMemoryArchiveUnlockRepository,
};
