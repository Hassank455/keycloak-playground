// -----------------------------------------------------------------------------
// All settings in one place, read from environment variables (.env).
// -----------------------------------------------------------------------------
const KC_URL = process.env.KC_URL ?? 'http://localhost:8080';
const KC_REALM = process.env.KC_REALM ?? 'shop';

export const config = {
  port: Number(process.env.PORT ?? 4000),

  // The issuer is the realm URL. It must match the "iss" claim of every token EXACTLY
  // (same scheme, host, port). If Keycloak runs behind another hostname, use that one.
  issuer: `${KC_URL}/realms/${KC_REALM}`,

  // Where Keycloak publishes its public signing keys (the JWKS from stage 3, script 04).
  jwksUri: `${KC_URL}/realms/${KC_REALM}/protocol/openid-connect/certs`,

  // Our API's client id. Tokens must list it in "aud", otherwise they were made for someone else.
  audience: process.env.KC_AUDIENCE ?? 'shop-api',
};
