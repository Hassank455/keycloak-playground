import { Controller, Get } from '@nestjs/common';
import { Public, RealmRoles, CurrentUser } from './auth/decorators.js';
import type { KeycloakToken } from './auth/keycloak-token.js';
import { OrdersService } from './orders/orders.service.js';

@Controller()
export class AppController {
  constructor(private readonly orders: OrdersService) {}

  @Public() // the only route without a token
  @Get('health')
  health() {
    return { status: 'ok' };
  }

  @Get('me')
  me(@CurrentUser() user: KeycloakToken) {
    const { sub, preferred_username, email, azp, groups, realm_access, resource_access } = user;
    return { sub, preferred_username, email, azp, groups, realm_access, resource_access };
  }

  @RealmRoles('admin')
  @Get('admin/stats')
  stats() {
    return this.orders.stats();
  }
}
