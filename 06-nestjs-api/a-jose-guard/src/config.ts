// Settings from the environment (.env is loaded by `node --env-file-if-exists=.env`).
const kcUrl = process.env.KC_URL ?? 'http://localhost:8080';
const realm = process.env.KC_REALM ?? 'shop';

export const config = {
  port: Number(process.env.PORT ?? 4001),
  issuer: `${kcUrl}/realms/${realm}`, // must equal the "iss" claim exactly
  jwksUri: `${kcUrl}/realms/${realm}/protocol/openid-connect/certs`,
  audience: process.env.KC_AUDIENCE ?? 'shop-api', // must be in the "aud" claim
};
