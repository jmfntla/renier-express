import { Injectable, NotFoundException } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { scopeToCurrentTestRun } from '../common/test-run-scope';
import { AppStore } from '../store/app.store';
import { Order } from '../store/types';
import {
  CreateOrderInput,
  OrderRepository,
  UpdateOrderInput,
} from './order.repository';

@Injectable()
export class InMemoryOrderRepository extends OrderRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  list(): Promise<Order[]> {
    return Promise.resolve(this.store.listOrders());
  }

  listPage(query: {
    limit: number;
    offset: number;
    search?: string;
    senderId?: string;
  }): Promise<{ items: Order[]; total: number }> {
    const search = query.search?.trim().toLowerCase();
    // Same rule as the Postgres repository: the paged list must not count rows
    // the caller's test-run scope cannot see.
    const matches = scopeToCurrentTestRun(this.store.listOrders())
      .filter((order) => {
        if (query.senderId && order.senderId !== query.senderId) return false;
        if (!search) return true;
        return (
          order.referenceCode.toLowerCase().includes(search) ||
          order.recipientName.toLowerCase().includes(search) ||
          order.dropoffAddress.toLowerCase().includes(search)
        );
      })
      .sort((left, right) => right.createdAt.localeCompare(left.createdAt));

    return Promise.resolve({
      items: matches.slice(query.offset, query.offset + query.limit),
      total: matches.length,
    });
  }

  listForSender(senderId: string): Promise<Order[]> {
    return Promise.resolve(
      this.store.listOrders().filter((order) => order.senderId === senderId),
    );
  }

  getById(id: string): Promise<Order | undefined> {
    return Promise.resolve(this.store.getOrder(id));
  }

  create(input: CreateOrderInput): Promise<Order> {
    return Promise.resolve(this.store.createOrder(withRequestTestRunId(input)));
  }

  update(id: string, patch: UpdateOrderInput): Promise<Order> {
    const order = this.store.getOrder(id);
    if (!order) {
      throw new NotFoundException('Order not found');
    }
    const updated: Order = {
      ...order,
      ...patch,
      recipientId:
        patch.recipientId === null
          ? undefined
          : (patch.recipientId ?? order.recipientId),
      timeWindowPreference:
        patch.timeWindowPreference === null
          ? undefined
          : (patch.timeWindowPreference ?? order.timeWindowPreference),
      intradayExpiresAt:
        patch.intradayExpiresAt === null
          ? undefined
          : (patch.intradayExpiresAt ?? order.intradayExpiresAt),
      itemPhotoPath:
        patch.itemPhotoPath === null
          ? undefined
          : (patch.itemPhotoPath ?? order.itemPhotoPath),
      paymentOnDelivery:
        patch.paymentOnDelivery === null
          ? undefined
          : (patch.paymentOnDelivery ?? order.paymentOnDelivery),
      codAmount:
        patch.codAmount === null
          ? undefined
          : (patch.codAmount ?? order.codAmount),
      deliveryFeeAmount:
        patch.deliveryFeeAmount === null
          ? undefined
          : (patch.deliveryFeeAmount ?? order.deliveryFeeAmount),
      totalCollectionAmount:
        patch.totalCollectionAmount === null
          ? undefined
          : (patch.totalCollectionAmount ?? order.totalCollectionAmount),
      paymentStatus:
        patch.paymentStatus === null
          ? undefined
          : (patch.paymentStatus ?? order.paymentStatus),
      cancelledAt:
        patch.cancelledAt === null
          ? undefined
          : (patch.cancelledAt ?? order.cancelledAt),
      cancelledBy:
        patch.cancelledBy === null
          ? undefined
          : (patch.cancelledBy ?? order.cancelledBy),
      cancellationReason:
        patch.cancellationReason === null
          ? undefined
          : (patch.cancellationReason ?? order.cancellationReason),
      updatedAt: new Date().toISOString(),
    };
    return Promise.resolve(this.store.saveOrder(updated));
  }

  countForDeliveryDate(date: string): Promise<number> {
    return Promise.resolve(this.store.countOrdersForDeliveryDate(date));
  }

  countRetainable(cutoff: string): Promise<number> {
    return Promise.resolve(this.store.retentionOrders(cutoff).length);
  }

  retentionBatch(
    cutoff: string,
    excludedIds: string[] = [],
    onlyId?: string,
  ): Promise<Order[]> {
    return Promise.resolve(
      this.store
        .retentionOrders(cutoff)
        .filter(
          (row) =>
            !excludedIds.includes(row.id) && (!onlyId || row.id === onlyId),
        )
        .slice(0, 500),
    );
  }

  anonymizeBatch(ids: string[], at: string): Promise<number> {
    return Promise.resolve(this.store.anonymizeOrders(ids, at));
  }
  retentionPhotoBatch(after: string): Promise<Order[]> {
    return Promise.resolve(this.store.retentionOrderPhotos(after));
  }
  clearRetainedPhoto(id: string, path: string): Promise<boolean> {
    return Promise.resolve(this.store.clearRetentionOrderPhoto(id, path));
  }
}
