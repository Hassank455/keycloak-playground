// -----------------------------------------------------------------------------
// Settings from .env.web or .env.admin. The SAME code runs as two different apps.
// -----------------------------------------------------------------------------
const port = Number(process.env.PORT ?? 3001);

export const config = {
  appName: process.env.APP_NAME ?? 'Shop Web',
  port,
  baseUrl: `http://localhost:${port}`,
  issuer: process.env.KC_ISSUER ?? 'http://localhost:8080/realms/shop',
  clientId: process.env.CLIENT_ID ?? 'shop-web',
  clientSecret: process.env.CLIENT_SECRET ?? 'shop-web-secret',
  apiUrl: process.env.API_URL ?? 'http://localhost:4000',
  sessionSecret: process.env.SESSION_SECRET ?? 'change-me',
};
