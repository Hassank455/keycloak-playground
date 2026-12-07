// -----------------------------------------------------------------------------
// Guard 2: AUTHORIZATION ("may you?")  ->  403 if a required role is missing.
//
// Runs AFTER JwtAuthGuard (global guards run in the order they are registered),
// so request.user is already the verified token.
// A route with no @RealmRoles/@ClientRoles only needs a valid token.
// -----------------------------------------------------------------------------
import { Injectable, ForbiddenException, type CanActivate, type ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { config } from '../config.js';
import { CLIENT_ROLES, IS_PUBLIC, REALM_ROLES } from './decorators.js';
import type { KeycloakToken } from './keycloak-token.js';

@Injectable()
export class RolesGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}

  canActivate(ctx: ExecutionContext): boolean {
    const targets = [ctx.getHandler(), ctx.getClass()];
    if (this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, targets)) return true;

    const realmRoles = this.reflector.getAllAndOverride<string[]>(REALM_ROLES, targets);
    const clientRoles = this.reflector.getAllAndOverride<string[]>(CLIENT_ROLES, targets);
    const user: KeycloakToken = ctx.switchToHttp().getRequest().user;

    if (realmRoles?.length) {
      const has = user.realm_access?.roles ?? [];
      if (!realmRoles.some((r) => has.includes(r))) {
        throw new ForbiddenException(`Needs realm role: ${realmRoles.join(' or ')}`);
      }
    }
    if (clientRoles?.length) {
      const has = user.resource_access?.[config.audience]?.roles ?? [];
      if (!clientRoles.some((r) => has.includes(r))) {
        throw new ForbiddenException(`Needs client role ${config.audience}: ${clientRoles.join(' or ')}`);
      }
    }
    return true;
  }
}
