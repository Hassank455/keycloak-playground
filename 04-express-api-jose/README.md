# Stage 4: Protect an Express API with `jose`

## What you will learn
Our first real code: a small **orders API** in Express that only accepts valid Keycloak access tokens, and uses the roles inside them to allow or deny each request.

- How a **resource server** (API) validates tokens, in code
- **Middleware**: authentication first, authorization second
- **401 vs 403**
- Every claim an API must check, and why (`iss`, `aud`, `exp`, `alg`, `typ`)
- **JWKS caching** and key rotation with `jose`
- **Role-based** checks (realm roles, client roles) and **ownership** checks (`sub`)
- Why we don't use Keycloak's own Node.js adapter

You need Keycloak (stage 1), the `shop` realm (stage 2), and the service account from stage 3 (`../03-tokens-curl/00-setup.sh`). Node.js 22+.

## New concepts

### 1. The API is a resource server
In stage 3, `04-verify-signature.sh` verified a token by hand with `openssl`. An API does exactly the same for every request, just in code:

```
request ──► authenticate ──────────────► requireClientRole('orders-write') ──► route handler
            │ no/invalid token → 401       │ role missing → 403
            │ valid → req.auth = claims    │ role present → next()
```

The API **never talks to Keycloak per request**. It downloads Keycloak's public keys once (JWKS) and checks signatures locally. That's why one Keycloak can serve many APIs with millions of requests.

### 2. Middleware
In Express, a middleware is a function `(req, res, next)` that runs before the route. It either:
- calls `next()` to continue, or
- sends a response itself (`res.status(401)...`) to stop the request.

We chain two kinds:
- `authenticate`: is the token valid? Puts the claims on `req.auth`.
- `requireRealmRole(...)` / `requireClientRole(...)`: does `req.auth` contain the role?

### 3. 401 vs 403
| Status | Name | Means | Client should |
| --- | --- | --- | --- |
| **401** | Unauthorized | "I don't know who you are": token missing, invalid, or expired | get a (new) token and retry |
| **403** | Forbidden | "I know who you are, but you're not allowed" | stop, retrying won't help |

401 responses include a `WWW-Authenticate: Bearer` header, as the standard (RFC 6750) asks.

### 4. What `jwtVerify` checks, and why each check matters
| Check | Option in our code | What goes wrong without it |
| --- | --- | --- |
| Signature | the JWKS key | anyone could forge a token with `"roles":["admin"]` |
| `alg` | `algorithms: ['RS256']` | attackers can try `alg: none` or algorithm confusion attacks |
| `iss` | `issuer` | a token from **another realm** (or another Keycloak) would be accepted |
| `aud` | `audience` | a token made for **another API** in the same realm would be accepted |
| `exp` / `nbf` | always on | expired tokens would work forever |
| `typ` | our own check | ID tokens or refresh tokens could be used as access tokens |

`scripts/bad-tokens.sh` sends one broken token for each case so you can see each error.

### 5. JWKS caching and key rotation
`createRemoteJWKSet(url)` returns a function that:
1. downloads the JWKS on the first request,
2. keeps it in memory,
3. downloads it again only when a token arrives with a `kid` it doesn't know (after a key rotation in Keycloak), and at most once every 30 seconds.

So rotating keys in Keycloak needs **no restart** of your API.

### 6. Audience: why the service account got 401 at first
When I tested this stage, the **service account token was rejected** with `Claim "aud" is wrong`. Its payload had `"aud": "account"`, not `shop-api`.

Why? Keycloak adds a client to `aud` only when the token contains roles of that client **through an audience mapper or scope**. Our `test-cli` has an *Audience* mapper (stage 2), but `shop-api` didn't. Fix: give `shop-api` an Audience mapper too (see Setup). After that, its tokens say `"aud": ["shop-api", "account"]`.

This is the most common "my token is rejected" problem with Keycloak.

### 7. Roles vs ownership
Roles answer "what kind of user are you?". Some rules depend on **which** user you are: "you can see **your** orders". For that we use `sub`, the stable user id:

```js
orders.filter((o) => o.ownerId === req.auth.sub)
```

Always store `sub` in your database, never the username or email (both can change in Keycloak).

### 8. Why not the official Keycloak Node.js adapter?
Keycloak used to ship `keycloak-connect` for Node.js. Its [README](https://github.com/keycloak/keycloak-nodejs-connect) now says: *"This package is deprecated and will be removed in the future"*. `jose` is a general, well-maintained JWT library that works with any OpenID Connect provider (Keycloak, Auth0, Okta, Zitadel...), so your code isn't tied to one vendor.

We'll still meet the adapter in stage 6, through `nest-keycloak-connect`.

## Setup (once)
Give `shop-api` an Audience mapper, so its own service-account tokens are accepted:

1. **Clients → shop-api → Client scopes** tab → click **shop-api-dedicated**.
2. **Configure a new mapper → Audience**.
3. Name `audience shop-api`, Included Client Audience `shop-api`, Add to access token **ON** → Save.

Or run `./scripts/setup.sh`.

## Run it
```bash
npm install
cp .env.example .env
npm run dev          # restarts on file changes
```

In another terminal:
```bash
chmod +x scripts/*.sh
./scripts/test-matrix.sh     # every route x every user
./scripts/bad-tokens.sh      # why broken tokens are rejected
```
If you built the realm by hand, export your secret first: `export API_SECRET=<shop-api client secret>`.

Try one call yourself:
```bash
TOKEN=$(curl -s -X POST http://localhost:8080/realms/shop/protocol/openid-connect/token \
  -d grant_type=password -d client_id=test-cli -d username=lina -d password=lina | jq -r .access_token)

curl -s -X POST localhost:4000/orders -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"item":"Keyboard"}' | jq
```

## Results (tested on Keycloak 26.8.2)
`./scripts/test-matrix.sh`:

| Route | Rule | no token | hassan | sara | lina | boss | service account |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `GET /health` | public | 200 | 200 | 200 | 200 | 200 | 200 |
| `GET /me` | any valid token | 401 | 200 | 200 | 200 | 200 | 200 |
| `GET /orders/mine` | any valid token, own orders | 401 | 200 | 200 | 200 | 200 | 200 |
| `GET /orders` | client role `orders-read` | 401 | 403 | 200 | 200 | 200 | 200 |
| `POST /orders` | client role `orders-write` | 401 | 403 | 403 | 201 | 201 | 403 |
| `GET /admin/stats` | realm role `admin` | 401 | 403 | 403 | 403 | 200 | 403 |

Where each role comes from (stage 2): sara gets `orders-read` from the `support-team` group, lina gets `orders-write` from `leads` and `orders-read` from its parent group, boss gets both from the `manager` composite, and the service account has `orders-read` (stage 3 setup).

`./scripts/bad-tokens.sh`:

| Token sent | API answer |
| --- | --- |
| no header | 401 `Missing "Authorization: Bearer <token>" header` |
| `hello` | 401 `Not a valid JWT` |
| access token with one changed character | 401 `Signature is invalid` |
| ID token | 401 `Claim "aud" is wrong` (its `aud` is `test-cli`) |
| refresh token | 401 `"alg" ... value not allowed` (it's HS512, we only allow RS256) |
| valid access token | 200 |

## Files
| File | Contents |
| --- | --- |
| `src/config.js` | issuer, JWKS URL, audience, port (from `.env`) |
| `src/auth.js` | `authenticate`, `requireRealmRole`, `requireClientRole` |
| `src/server.js` | the routes |
| `scripts/setup.sh` | add the audience mapper to `shop-api` |
| `scripts/test-matrix.sh` | status code of every route for every user |
| `scripts/bad-tokens.sh` | send broken tokens and print the reason |

## Limits of this approach (on purpose)
- **Logout isn't noticed** until the access token expires (stage 3, script 09). For very sensitive routes you could add introspection.
- **Role changes** show up only in new tokens.
- No **CORS**: a browser app on another origin can't call this API yet. We add it when we build a frontend.
- Error messages are detailed to help you learn. In production, keep them vague (`invalid token`) and log the details server-side.

## Exercises
1. **Issuer:** set `KC_URL=http://127.0.0.1:8080` in `.env` and restart. Do tokens still work? Why not, if it's the same server? (Hint: compare with the token's `iss`.)
2. **New rule:** add `DELETE /orders/:id`, allowed for realm role `admin` **or** the owner of the order.
3. **Combine roles:** make `GET /orders` accept `orders-read` **or** realm role `admin` (`requireClientRole` takes several roles, but they're client roles. How would you combine both kinds?).
4. **Groups:** add a route `GET /support/tickets` that only accepts users whose `groups` claim contains `/support-team` or any sub-group of it.
5. **Introspection:** write a second middleware `authenticateOnline` that calls the introspection endpoint (stage 3, script 08) instead of checking the signature. Use it on `POST /orders`, log out lina, and compare.
6. **Key rotation:** add a new RSA key in Keycloak with higher priority while the API runs. Get a new token and call the API. Does it work without a restart? Look at the `kid`.

## Next
In stage 5 we build a **web app with a real login**: the user types the password on Keycloak's page (Authorization Code + PKCE), the app gets tokens, calls this API with them, and we see SSO between two apps.
