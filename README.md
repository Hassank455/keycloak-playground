# keycloak-playground

Learning Keycloak step by step: from realms and tokens to Node.js/NestJS integration, federation, and secrets management with OpenBao.

Each stage is its own folder with a README that explains the new concepts, commented code, and exercises.

## Stages

### Level 1: Fundamentals
- [x] [01-keycloak-postgres](01-keycloak-postgres): run Keycloak with PostgreSQL, import/export a realm
- [x] [02-admin-console](02-admin-console): Admin Console: realms, users, roles, groups, clients, client scopes, mappers
- [x] [03-tokens-curl](03-tokens-curl): Tokens with curl: password, client credentials, refresh, introspect, logout, Admin API

### Level 2: Integrating applications
- [x] [04-express-api-jose](04-express-api-jose): Protect an Express API by verifying JWTs (`jose`)
- [x] [05-webapp-login-sso](05-webapp-login-sso): Web app with real login (Authorization Code + PKCE), SSO, and logout
- [x] [06-nestjs-api](06-nestjs-api): NestJS with and without `nest-keycloak-connect`
- [ ] 07: Authorization Services: resources, scopes, policies

### Level 3: Advanced features
- [ ] 08: Security: OTP, passkeys, password policies, brute-force protection, emails
- [ ] 09: Identity brokering: login with Google/GitHub, a second Keycloak as an IdP
- [ ] 10: Customization: themes and an Event Listener SPI
- [ ] 11: User federation: LDAP and a legacy database via a Java SPI

### Level 4: OpenBao and production
- [ ] 12: Keycloak + OpenBao: OIDC login, JWT auth for services, dynamic database secrets
- [ ] 13: Production: `start --optimized`, TLS, reverse proxy, clustering, metrics, backups

## Requirements
- Docker and Docker Compose
- `curl` and `jq`
- Node.js 22 (from stage 4)

⚠️ Every password and secret in this repo is for learning only. Never use them in production.
