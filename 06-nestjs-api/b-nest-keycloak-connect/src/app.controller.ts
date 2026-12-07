import { Controller, Get } from '@nestjs/common';
import { KeycloakUser, Public, Roles } from 'nest-keycloak-connect';
import { OrdersService } from './orders/orders.service';

@Controller()
export class AppController {
  constructor(private readonly orders: OrdersService) {}

  @Public()
  @Get('health')
  health() {
    return { status: 'ok' };
  }

  // @KeycloakUser() = the decoded token claims (request.user)
  @Get('me')
  me(@KeycloakUser() user: any) {
    const { sub, preferred_username, email, azp, groups, realm_access, resource_access } = user;
    return { sub, preferred_username, email, azp, groups, realm_access, resource_access };
  }

  @Roles('realm:admin')
  @Get('admin/stats')
  stats() {
    return this.orders.stats();
  }
}
