// Settings from the environment (.env is loaded by `node --env-file-if-exists=.env`).
export const config = {
  port: Number(process.env.PORT ?? 4002),
  kcUrl: process.env.KC_URL ?? 'http://localhost:8080',
  realm: process.env.KC_REALM ?? 'shop',
  clientId: process.env.KC_CLIENT_ID ?? 'shop-api',
  secret: process.env.KC_CLIENT_SECRET ?? 'shop-api-secret',
  // Only to SEE the problem in the README exercise. Keep it true.
  verifyAudience: process.env.KC_VERIFY_AUDIENCE !== 'false',
  tokenValidation: (process.env.KC_TOKEN_VALIDATION ?? 'online') as 'online' | 'offline',
};
