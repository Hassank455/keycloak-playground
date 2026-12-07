// -----------------------------------------------------------------------------
// Guard 1: AUTHENTICATION ("who are you?")  ->  401 if the token is not valid.
//
// Registered as a GLOBAL guard (APP_GUARD in app.module.ts), so EVERY route is
// protected by default and you opt OUT with @Public(). Safer than the opposite:
// forgetting a decorator gives a 401, not an open endpoint.
//
// Same checks as stage 4 (src/auth.js), only the shape changed:
// Express middleware -> Nest guard that returns true or throws.
// -----------------------------------------------------------------------------
import { Injectable, UnauthorizedException, type CanActivate, type ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { createRemoteJWKSet, jwtVerify, errors } from 'jose';
import { config } from '../config.js';
import { IS_PUBLIC } from './decorators.js';
import type { KeycloakToken } from './keycloak-token.js';

@Injectable()
export class JwtAuthGuard implements CanActivate {
  // Downloaded once, cached, re-downloaded only for an unknown "kid" (key rotation).
  private readonly jwks = createRemoteJWKSet(new URL(config.jwksUri));

  // Nest injects the Reflector because of emitDecoratorMetadata (see tsconfig.json)
  constructor(private readonly reflector: Reflector) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    // getAllAndOverride: look on the method first, then on the controller class
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [ctx.getHandler(), ctx.getClass()]);
    if (isPublic) return true;

    const req = ctx.switchToHttp().getRequest();
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    if (scheme !== 'Bearer' || !token) {
      throw new UnauthorizedException('Missing "Authorization: Bearer <token>" header');
    }

    try {
      const { payload } = await jwtVerify<KeycloakToken>(token, this.jwks, {
        issuer: config.issuer,
        audience: config.audience,
        algorithms: ['RS256'],
        clockTolerance: 5,
      });
      if (payload.typ && payload.typ !== 'Bearer') {
        throw new UnauthorizedException(`This is a ${payload.typ} token, not an access token`);
      }
      req.user = payload; // read later by RolesGuard and @CurrentUser()
      return true;
    } catch (err) {
      if (err instanceof UnauthorizedException) throw err;
      throw new UnauthorizedException(explain(err));
    }
  }
}

function explain(err: unknown): string {
  if (err instanceof errors.JWTExpired) return 'Token expired';
  if (err instanceof errors.JWTClaimValidationFailed) return `Claim "${err.claim}" is wrong: ${err.reason}`;
  if (err instanceof errors.JWSSignatureVerificationFailed) return 'Signature is invalid';
  if (err instanceof errors.JWKSNoMatchingKey) return 'No key in the JWKS matches the token "kid"';
  if (err instanceof errors.JWSInvalid || err instanceof errors.JWTInvalid) return 'Not a valid JWT';
  return err instanceof Error ? err.message : String(err);
}
