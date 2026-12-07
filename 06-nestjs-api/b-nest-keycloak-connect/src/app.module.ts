// -----------------------------------------------------------------------------
// The whole Keycloak setup lives here: one module + three global guards.
// Compare with part A, where we wrote the two guards ourselves.
// -----------------------------------------------------------------------------
import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import {
  KeycloakConnectModule,
  AuthGuard,
  ResourceGuard,
  RoleGuard,
  TokenValidation,
  PolicyEnforcementMode,
} from 'nest-keycloak-connect';
import { config } from './config';
import { AppController } from './app.controller';
import { OrdersController } from './orders/orders.controller';
import { OrdersService } from './orders/orders.service';

@Module({
  imports: [
    KeycloakConnectModule.register({
      authServerUrl: config.kcUrl,
      realm: config.realm,
      clientId: config.clientId,
      secret: config.secret,

      // An API never logs users in or redirects to Keycloak: it only checks bearer tokens.
      bearerOnly: true,

      // IMPORTANT: keycloak-connect does NOT check "aud" by default! Without this line
      // a token issued for ANY client of the realm would be accepted.
      verifyTokenAudience: config.verifyAudience, // true unless KC_VERIFY_AUDIENCE=false

      // ONLINE  -> also asks Keycloak (introspection endpoint) on EVERY request,
      //            so a logged-out token is refused at once. Costs one HTTP call per request.
      // OFFLINE -> only the local checks (signature with JWKS, exp, iss, typ, aud), like part A.
      tokenValidation: config.tokenValidation === 'offline' ? TokenValidation.OFFLINE : TokenValidation.ONLINE,

      // Only matters for @Resource/@Scopes (Authorization Services, stage 7).
      policyEnforcement: PolicyEnforcementMode.PERMISSIVE,
    }),
  ],
  controllers: [AppController, OrdersController],
  providers: [
    OrdersService,
    // In this order: authenticate (401), then Authorization Services (stage 7), then roles (403).
    { provide: APP_GUARD, useClass: AuthGuard },
    { provide: APP_GUARD, useClass: ResourceGuard },
    { provide: APP_GUARD, useClass: RoleGuard },
  ],
})
export class AppModule {}
