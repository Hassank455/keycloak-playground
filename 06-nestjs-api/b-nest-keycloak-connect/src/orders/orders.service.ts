// The "database": an in-memory list, same as stage 4.
// Orders store the user's "sub" (stable id), never the username.
import { Injectable } from '@nestjs/common';

export interface Order {
  id: number;
  item: string;
  ownerId: string;
  createdBy?: string;
  createdAt: string;
}

@Injectable()
export class OrdersService {
  private readonly orders: Order[] = [];

  all(): Order[] {
    return this.orders;
  }

  ownedBy(sub: string): Order[] {
    return this.orders.filter((o) => o.ownerId === sub);
  }

  create(item: string, ownerId: string, createdBy?: string): Order {
    const order = { id: this.orders.length + 1, item, ownerId, createdBy, createdAt: new Date().toISOString() };
    this.orders.push(order);
    return order;
  }

  stats() {
    return { orders: this.orders.length, owners: new Set(this.orders.map((o) => o.ownerId)).size };
  }
}
