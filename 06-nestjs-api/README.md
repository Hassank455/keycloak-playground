# Stage 6: NestJS API, two ways

We rebuild the stage 4 orders API in **NestJS**, twice:

| Part | Folder | NestJS | How tokens are checked | Port |
|---|---|---|---|---|
| A | [`a-jose-guard`](a-jose-guard) | 12 (ESM) | **our own guards** with `jose` (stage 4 logic, Nest style) | 4001 |
| B | [`b-nest-keycloak-connect`](b-nest-keycloak-connect) | 11 | the **`nest-keycloak-connect`** library (wraps `keycloak-connect`) | 4002 |

Same routes, same rules, same results as stage 4. Then a script shows where the two behave differently.

## What you will learn
- NestJS building blocks for auth: **guards**, **custom decorators**, the **Reflector**, **global guards** (`APP_GUARD`)
- "Secure by default": every route needs a token unless marked `@Public()`
- How `nest-keycloak-connect` is configured, and what its three guards do
- `@Roles('orders-read')` vs `@Roles('realm:admin')`
- A dangerous default: **`keycloak-connect` doesn't check the audience** unless you ask
- **Online** (introspection) vs **offline** (JWKS) validation in practice: logout and cost
- How to choose between writing your own guard and using a library

## Versions (checked December 2026)
- NestJS **12.6** is the latest. Since v12 Nest is **ESM** (`"type": "module"`, imports end in `.js`).
- `nest-keycloak-connect` **1.10.1** (stable) supports Nest < 11. **2.0.0-alpha.3** (`next` tag) supports Nest 11, **not 12** (its peer dependency is `<12.0.0`).
- `keycloak-connect` 26.1.1, the official Node adapter it wraps, is **deprecated** by the Keycloak team.

So part B has to stay on **NestJS 11**. That is a real cost of depending on an adapter library: you upgrade when *it* upgrades. Part A depends only on `jose` and runs on the latest Nest.

## New concepts

### 1. Guards: Nest's "may this request continue?"
A guard is a class with `canActivate(context)`. Return `true` to continue, throw to stop:
- `UnauthorizedException` -> **401** (who are you?)
- `ForbiddenException` (or return `false`) -> **403** (you may not)

In stage 4 this was Express middleware. In Nest the request goes through **middleware -> guards -> interceptors -> pipes -> handler**. Guards are the right place for auth because they know *which handler* will run, so they can read its decorators.

### 2. Decorators are just metadata
`@Public()`, `@ClientRoles('orders-read')` don't *do* anything. They attach metadata to the method (`SetMetadata(key, value)`). The guard reads it:
```ts
this.reflector.getAllAndOverride<string[]>(CLIENT_ROLES, [ctx.getHandler(), ctx.getClass()]);
```
`getAllAndOverride` looks at the method first, then the controller class, so a method can override a class-level rule.

`@CurrentUser()` is a **param decorator**: it pulls `request.user` (put there by the guard) into a handler parameter. Part B's `@KeycloakUser()` is the same idea.

### 3. Global guards and "secure by default"
```ts
providers: [
  { provide: APP_GUARD, useClass: JwtAuthGuard }, // 1st: 401
  { provide: APP_GUARD, useClass: RolesGuard },   // 2nd: 403
]
```
Global guards run on **every** route, in this order. New routes are protected automatically; you opt out with `@Public()`. The opposite (adding `@UseGuards()` on each controller) fails *open*: forget it once, and the route is public.

### 4. Part A: our own guards (`a-jose-guard/src/auth/`)
| File | Role |
|---|---|
| `decorators.ts` | `@Public()`, `@RealmRoles()`, `@ClientRoles()`, `@CurrentUser()` |
| `jwt-auth.guard.ts` | `jwtVerify` with JWKS, `iss`, `aud`, `RS256`, `typ` check. Same as stage 4 `authenticate` |
| `roles.guard.ts` | reads the role metadata, checks `realm_access` / `resource_access[shop-api]` |
| `keycloak-token.ts` | a TypeScript type for the claims |

About 120 lines in total, and you understand every one.

### 5. Part B: `nest-keycloak-connect` (`b-nest-keycloak-connect/src/app.module.ts`)
```ts
KeycloakConnectModule.register({
  authServerUrl: 'http://localhost:8080',
  realm: 'shop',
  clientId: 'shop-api',
  secret: 'shop-api-secret',
  bearerOnly: true,             // an API: never redirect to a login page
  verifyTokenAudience: true,    // see concept 7!
  tokenValidation: TokenValidation.ONLINE,
  policyEnforcement: PolicyEnforcementMode.PERMISSIVE,
})
```
and three global guards:
- **`AuthGuard`**: 401 if no valid token. Puts the claims on `request.user` (`@KeycloakUser()`) and the raw JWT on `request.accessToken` (`@AccessToken()`).
- **`ResourceGuard`**: for `@Resource()` / `@Scopes()`, which ask Keycloak **Authorization Services** for a decision. We use it in **stage 7**. With `PERMISSIVE`, routes without `@Resource` pass.
- **`RoleGuard`**: 403 if `@Roles()` doesn't match.

### 6. Role names in `@Roles()`
| You write | It checks |
|---|---|
| `@Roles('orders-read')` | client role `orders-read` of **the client in the config** (`shop-api`) |
| `@Roles('realm:admin')` | **realm** role `admin` |
| `@Roles('other-app:x')` | client role `x` of client `other-app` |
| `@Roles('a', 'b')` | **any** of them. Add `@RoleMatchingMode(RoleMatch.ALL)` for all |

The `:` is a separator, so **role names must not contain `:`** (that's why stage 2 uses `orders-read`, not `orders:read`).

### 7. The audience trap
`keycloak-connect` checks the signature, `exp`, `iss` and `typ`, but checks `aud` **only if `verifyTokenAudience: true`**. The default is `false`.

Without it, *any* token from the realm is accepted, for example a token that `admin-cli` got for the Admin API. Try it:
```bash
cd b-nest-keycloak-connect
KC_VERIFY_AUDIENCE=false npm start
# in another terminal: ../scripts/compare.sh   -> step 2 shows B answering 200 with azp "admin-cli"
```
Lesson: whatever library you use, check what it actually verifies. Part A makes every check visible in one `jwtVerify` call.

### 8. Online vs offline validation, for real
| | Part A (offline) | Part B, `ONLINE` (default) | Part B, `OFFLINE` |
|---|---|---|---|
| How | signature with cached JWKS | local checks **+ introspection call** to Keycloak | local checks only |
| Calls to Keycloak | none per request | **one per request** | none per request |
| Token of a logged-out user | accepted until `exp` | **refused at once** | accepted until `exp` |
| If Keycloak is down | still works | **every request 401** (tested) | still works |

The usual answer: offline with **short-lived access tokens** (5 min), and online only for very sensitive routes. Stage 3 (script 08) showed the introspection call by hand; part B makes it on every request.

### 9. Error messages
Part A returns the reason (`Claim "aud" is wrong`, `Token expired`). Part B always returns a bare `Unauthorized` and logs the reason as a warning:
```
WARN [AuthGuard] Cannot validate access token: Error: Grant validation failed. Reason: invalid token (wrong audience)
```
Vague answers are good for production. Note that B logs a malformed token (`not.a.jwt`) as `invalid token (expired)`, which can mislead you while debugging.

### 10. So which one?
| Write your own guard (A) | Use `nest-keycloak-connect` (B) |
|---|---|
| Small, you see every check | Less code to write |
| Works with any OIDC provider | Keycloak only |
| Upgrade Nest whenever you want | Waits for the library (no Nest 12 yet) |
| No dependency on a deprecated adapter | Built on `keycloak-connect` (deprecated) |
| Authorization Services: you call the API yourself | `@Resource` / `@Scopes` built in (stage 7) |

For a plain resource server, A is the safer long-term choice. B is handy if you want Keycloak Authorization Services with little code. We will see that in stage 7.

## Setup
Nothing new in Keycloak. Part A uses the realm from stage 2 and the audience mappers from stage 4 (`04-express-api-jose/scripts/setup.sh`). Part B uses the `shop-api` client's **secret** for introspection: put yours in `KC_CLIENT_SECRET` if you didn't use `shop-api-secret`.

## Run it
```bash
cd 06-nestjs-api/a-jose-guard
npm install && cp .env.example .env
npm run dev                 # http://localhost:4001  (or npm start)

cd ../b-nest-keycloak-connect
npm install && cp .env.example .env
npm run dev                 # http://localhost:4002
```
Then:
```bash
cd 06-nestjs-api
API=http://localhost:4001 ../04-express-api-jose/scripts/test-matrix.sh
API=http://localhost:4002 ../04-express-api-jose/scripts/test-matrix.sh
./scripts/compare.sh
```

## Results (tested on Keycloak 26.8.2)
`test-matrix.sh` gives the **same table** for stage 4, part A and part B:
```
route             none     hassan   sara     lina     boss     service
GET /health       200      200      200      200      200      200
GET /me           401      200      200      200      200      200
GET /orders/mine  401      200      200      200      200      200
GET /orders       401      403      200      200      200      200
POST /orders      401      403      403      201      201      403
GET /admin/stats  401      403      403      403      200      403
```
`compare.sh`:
```
== 1. Error messages
A: {"message":"Not a valid JWT","error":"Unauthorized","statusCode":401}   -> HTTP 401
B: {"message":"Unauthorized","statusCode":401}   -> HTTP 401
== 2. A token made for another client (admin-cli, aud = admin realm URL)
A: {"message":"Claim \"aud\" is wrong: check_failed","error":"Unauthorized","statusCode":401}   -> HTTP 401
B: {"message":"Unauthorized","statusCode":401}   -> HTTP 401
== 3. Logout: the user logs out, the old access token is still unexpired
before logout  A: 200   B: 200
after logout   A: 200   B: 401
== 4. Cost: 50 requests each
A: 307 ms
B: 604 ms
```
With `KC_TOKEN_VALIDATION=offline KC_VERIFY_AUDIENCE=false` on B: step 2 gives **B 200** (`"azp":"admin-cli"`), step 3 gives **B 200** after logout, and step 4 is about as fast as A.

## Files
```
06-nestjs-api/
├── scripts/compare.sh          A vs B side by side
├── a-jose-guard/               NestJS 12, ESM
│   ├── package.json  tsconfig.json  nest-cli.json  .env.example
│   └── src/
│       ├── main.ts  config.ts  app.module.ts  app.controller.ts
│       ├── auth/  decorators.ts  jwt-auth.guard.ts  roles.guard.ts  keycloak-token.ts
│       └── orders/  orders.controller.ts  orders.service.ts
└── b-nest-keycloak-connect/    NestJS 11, CommonJS
    ├── package.json  tsconfig.json  nest-cli.json  .env.example
    └── src/
        ├── main.ts  config.ts  app.module.ts  app.controller.ts
        └── orders/  orders.controller.ts  orders.service.ts
```

## Exercises
1. **Opt out by mistake:** in part A remove `{ provide: APP_GUARD, useClass: JwtAuthGuard }`. Which routes break, and how? (Hint: `RolesGuard` reads `request.user`.)
2. **Class-level rule:** put `@ClientRoles('orders-read')` on the `OrdersController` class. What happens to `/orders/mine`? Fix it so `mine` still works for everyone.
3. **ALL roles:** in part B, make `POST /orders` need `orders-write` **and** realm role `customer` (`@RoleMatchingMode(RoleMatch.ALL)`). Who still gets 201?
4. **Web app -> Nest:** in stage 5, set `API_URL=http://localhost:4001` in `.env.web` and use **Call the API**. Then try 4002, log out in another tab, and call again.
5. **Keycloak down:** stop Keycloak. Call A and B (online) with a valid token. Explain the difference.
6. **Online in A:** add a `@Online()` decorator to part A that makes `JwtAuthGuard` also call the introspection endpoint for that route only. Use it on `POST /orders`.
7. **Groups:** add `@Groups('/support-team')` to part A that checks the `groups` claim, including sub-groups.

## Next
Stage 7: **Authorization Services**. Instead of roles hard-coded in the API, Keycloak decides: resources, scopes, policies and permissions, and part B's `@Resource` / `@Scopes` come to life.
