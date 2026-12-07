// -----------------------------------------------------------------------------
// Same routes and rules as stage 4, now declared with decorators:
//
// GET  /orders/mine  any valid token (ownership by "sub")
// GET  /orders       client role orders-read
// POST /orders       client role orders-write
// GET  /admin/stats  realm role admin   (in AppController)
// -----------------------------------------------------------------------------
import { Body, Controller, Get, Post } from '@nestjs/common';
import { ClientRoles, CurrentUser } from '../auth/decorators.js';
import type { KeycloakToken } from '../auth/keycloak-token.js';
import { OrdersService } from './orders.service.js';

@Controller('orders')
export class OrdersController {
  constructor(private readonly orders: OrdersService) {}

  @Get('mine')
  mine(@CurrentUser() user: KeycloakToken) {
    return this.orders.ownedBy(user.sub);
  }

  @Get()
  @ClientRoles('orders-read')
  all() {
    return this.orders.all();
  }

  @Post()
  @ClientRoles('orders-write')
  create(@Body() body: { item?: string }, @CurrentUser() user: KeycloakToken) {
    return this.orders.create(body?.item ?? 'unknown', user.sub, user.preferred_username);
  }
}
