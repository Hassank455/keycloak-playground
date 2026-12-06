// -----------------------------------------------------------------------------
// Everything that talks to Keycloak, using openid-client (a certified OIDC library).
// -----------------------------------------------------------------------------
import * as client from 'openid-client';
import { createRemoteJWKSet, jwtVerify } from 'jose';
import { config } from './config.js';

// 1) DISCOVERY: read <issuer>/.well-known/openid-configuration once at startup.
//    From now on openid-client knows the authorization, token, logout... endpoints.
//    allowInsecureRequests: only because Keycloak runs on plain http on our laptop.
export const oidc = await client.discovery(
  new URL(config.issuer),
  config.clientId,
  config.clientSecret, // confidential client: the secret is sent when exchanging the code
  undefined,
  { execute: [client.allowInsecureRequests] },
);

const REDIRECT_URI = `${config.baseUrl}/callback`;

/**
 * 2) Build the URL of Keycloak's login page.
 * PKCE: we invent a random code_verifier, send only its SHA-256 hash (code_challenge) now,
 * and the verifier itself later. A stolen "code" is useless without the verifier.
 * state: random value we check on return, so nobody can inject their own login response (CSRF).
 * nonce: random value Keycloak copies into the id_token, so an old id_token can't be replayed.
 */
export async function startLogin() {
  const codeVerifier = client.randomPKCECodeVerifier();
  const codeChallenge = await client.calculatePKCECodeChallenge(codeVerifier);
  const state = client.randomState();
  const nonce = client.randomNonce();

  const url = client.buildAuthorizationUrl(oidc, {
    redirect_uri: REDIRECT_URI,
    scope: 'openid profile email', // openid = OIDC login (gives an id_token)
    code_challenge: codeChallenge,
    code_challenge_method: 'S256',
    state,
    nonce,
  });

  // The caller stores these in the session until Keycloak sends the user back.
  return { url, codeVerifier, state, nonce };
}

/**
 * 3) Back from Keycloak: /callback?code=...&state=...
 * openid-client checks state, sends code + code_verifier + client_secret to the token
 * endpoint, and validates the id_token (signature, iss, aud, exp, nonce).
 */
export async function finishLogin(currentUrl, { codeVerifier, state, nonce }) {
  return client.authorizationCodeGrant(oidc, currentUrl, {
    pkceCodeVerifier: codeVerifier,
    expectedState: state,
    expectedNonce: nonce,
  });
}

/** 4) Use the refresh token to get a fresh access token (no user interaction). */
export function refresh(refreshToken) {
  return client.refreshTokenGrant(oidc, refreshToken);
}

/** 5) URL that ends the session AT KEYCLOAK (RP-initiated logout), then comes back to us. */
export function logoutUrl(idToken) {
  return client.buildEndSessionUrl(oidc, {
    post_logout_redirect_uri: `${config.baseUrl}/`,
    ...(idToken ? { id_token_hint: idToken } : {}), // lets Keycloak log out without asking "are you sure?"
  });
}

/**
 * 6) Back-channel logout: Keycloak POSTs a "logout_token" (a signed JWT) to our server
 * when the user's session ends somewhere else. We verify it like any other token.
 */
const JWKS = createRemoteJWKSet(new URL(oidc.serverMetadata().jwks_uri));

export async function verifyLogoutToken(logoutToken) {
  const { payload } = await jwtVerify(logoutToken, JWKS, {
    issuer: oidc.serverMetadata().issuer,
    audience: config.clientId, // a logout token is addressed to OUR client
  });
  // The spec requires this "events" member, so a normal id/access token can't be used as a logout token
  if (!payload.events?.['http://schemas.openid.net/event/backchannel-logout']) {
    throw new Error('not a logout token');
  }
  return payload; // contains "sid" (session id) and/or "sub" (user id)
}
