// -----------------------------------------------------------------------------
// Authentication + authorization middleware.
//
// authenticate      -> "who are you?"   valid token or 401 Unauthorized
// requireRealmRole  -> "may you?"       realm role in the token or 403 Forbidden
// requireClientRole -> "may you?"       client role in the token or 403 Forbidden
//
// This file is the code version of stage 3's 04-verify-signature.sh.
// -----------------------------------------------------------------------------
import { createRemoteJWKSet, jwtVerify, errors } from 'jose';
import { config } from './config.js';

// createRemoteJWKSet downloads the JWKS the first time it is needed, CACHES it,
// and downloads it again only when a token arrives with an unknown "kid"
// (that happens after a key rotation in Keycloak). So: no call to Keycloak per request.
const JWKS = createRemoteJWKSet(new URL(config.jwksUri));

/**
 * Reads "Authorization: Bearer <token>", verifies it OFFLINE, and puts the
 * claims on req.auth. Any problem -> 401.
 */
export async function authenticate(req, res, next) {
  // 1) Find the token. The header looks like:  Authorization: Bearer eyJhbGciOi...
  const [scheme, token] = (req.headers.authorization ?? '').split(' ');
  if (scheme !== 'Bearer' || !token) {
    return res
      .status(401)
      .set('WWW-Authenticate', 'Bearer') // tells the client which auth scheme we expect
      .json({ error: 'unauthorized', message: 'Missing "Authorization: Bearer <token>" header' });
  }

  try {
    // 2) Verify. jwtVerify does ALL of these in one call:
    //    - pick the public key whose kid matches the token header
    //    - check the RS256 signature
    //    - check "exp" (expired?) and "nbf" (not valid yet?)
    //    - check "iss" equals our realm and "aud" contains our client id
    const { payload } = await jwtVerify(token, JWKS, {
      issuer: config.issuer,
      audience: config.audience,
      algorithms: ['RS256'], // only accept the algorithm Keycloak uses. Never accept "none"
      clockTolerance: 5, // seconds of allowed clock difference between servers
    });

    // 3) Stage 3 showed refresh/ID tokens are JWTs too. Only access tokens may call the API.
    if (payload.typ && payload.typ !== 'Bearer') {
      return res.status(401).json({ error: 'unauthorized', message: `This is a ${payload.typ} token, not an access token` });
    }

    req.auth = payload; // the claims, available to every route after this
    next();
  } catch (err) {
    res.status(401).set('WWW-Authenticate', 'Bearer error="invalid_token"').json({
      error: 'unauthorized',
      message: explain(err),
    });
  }
}

/** Human-readable reason. Useful while learning; in production keep messages vague. */
function explain(err) {
  if (err instanceof errors.JWTExpired) return 'Token expired';
  if (err instanceof errors.JWTClaimValidationFailed) return `Claim "${err.claim}" is wrong: ${err.reason}`;
  if (err instanceof errors.JWSSignatureVerificationFailed) return 'Signature is invalid (token was changed or not signed by this realm)';
  if (err instanceof errors.JWKSNoMatchingKey) return 'No key in the JWKS matches the token "kid"';
  if (err instanceof errors.JWSInvalid || err instanceof errors.JWTInvalid) return 'Not a valid JWT';
  return err.message;
}

/**
 * Realm role check: realm_access.roles must contain ONE of the given roles.
 *   app.get('/admin', authenticate, requireRealmRole('admin'), handler)
 */
export const requireRealmRole = (...roles) => (req, res, next) => {
  const userRoles = req.auth?.realm_access?.roles ?? [];
  if (roles.some((r) => userRoles.includes(r))) return next();
  res.status(403).json({ error: 'forbidden', message: `Needs realm role: ${roles.join(' or ')}` });
};

/**
 * Client role check: resource_access[<our client>].roles must contain ONE of the given roles.
 *   app.post('/orders', authenticate, requireClientRole('orders-write'), handler)
 */
export const requireClientRole = (...roles) => (req, res, next) => {
  const userRoles = req.auth?.resource_access?.[config.audience]?.roles ?? [];
  if (roles.some((r) => userRoles.includes(r))) return next();
  res.status(403).json({ error: 'forbidden', message: `Needs client role ${config.audience}: ${roles.join(' or ')}` });
};
