// -----------------------------------------------------------------------------
// Our own decorators. In NestJS a decorator like @Public() just attaches
// METADATA to a route; a guard reads it later with the Reflector.
//
//   @Public()                    no token needed
//   @RealmRoles('admin')         realm_access.roles must contain one of them
//   @ClientRoles('orders-read')  resource_access[shop-api].roles must contain one of them
//   @CurrentUser()               injects the verified token claims into a handler parameter
// -----------------------------------------------------------------------------
import { SetMetadata, createParamDecorator, type ExecutionContext } from '@nestjs/common';
import type { KeycloakToken } from './keycloak-token.js';

export const IS_PUBLIC = 'isPublic';
export const REALM_ROLES = 'realmRoles';
export const CLIENT_ROLES = 'clientRoles';

export const Public = () => SetMetadata(IS_PUBLIC, true);
export const RealmRoles = (...roles: string[]) => SetMetadata(REALM_ROLES, roles);
export const ClientRoles = (...roles: string[]) => SetMetadata(CLIENT_ROLES, roles);

/** The guard stores the claims on request.user; this reads them back. */
export const CurrentUser = createParamDecorator(
  (_data: unknown, ctx: ExecutionContext): KeycloakToken => ctx.switchToHttp().getRequest().user,
);
