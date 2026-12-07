// -----------------------------------------------------------------------------
// Same routes as part A and stage 4, with the library's decorators.
//
// @Roles('orders-read')  -> CLIENT role of the client in the config (shop-api)
// @Roles('realm:admin')  -> REALM role
// @Roles('other-app:x')  -> client role of another client
// (That's why role names must not contain ':'.)
// Several roles = ANY of them, unless you add @RoleMatchingMode(RoleMatch.ALL).
// -----------------------------------------------------------------------------
import { Body, Controller, Get, Post } from '@nestjs/common';
import { KeycloakUser, Roles } from 'nest-keycloak-connect';
import { OrdersService } from './orders.service';

@Controller('orders')
export class OrdersController {
  constructor(private readonly orders: OrdersService) {}

  @Get('mine')
  mine(@KeycloakUser() user: { sub: string }) {
    return this.orders.ownedBy(user.sub);
  }

  @Get()
  @Roles('orders-read')
  all() {
    return this.orders.all();
  }

  @Post()
  @Roles('orders-write')
  create(@Body() body: { item?: string }, @KeycloakUser() user: { sub: string; preferred_username?: string }) {
    return this.orders.create(body?.item ?? 'unknown', user.sub, user.preferred_username);
  }
}
