# Stage 3: Tokens and flows with curl

## What you will learn
No code yet, only `curl`. You will see exactly what travels between an app and Keycloak:

- The four roles of **OAuth 2.0** and what **OpenID Connect** adds
- **Grant types**: password, client credentials, refresh (authorization code comes in stage 5)
- The **three tokens**: access, ID, and refresh, and who each one is for
- **JWT anatomy**: header, payload, signature, and the claims that matter
- **Signatures and JWKS**: how an API verifies a token by itself (you'll do it with `openssl`)
- **Online vs offline validation**: introspection vs signature check
- **Sessions and logout**: what logout really kills, and what it doesn't
- **Service accounts** and the **Admin REST API**

You need Keycloak from stage 1 and the `shop` realm from stage 2 (or `../02-admin-console/scripts/import-solution.sh`). Tools: `curl`, `jq`, `openssl`.

## New concepts

### 1. OAuth 2.0 in one picture
OAuth 2.0 defines four roles. In our project:

| OAuth role | Who | In our project |
| --- | --- | --- |
| **Resource owner** | the user who owns the data | hassan |
| **Client** | the app that wants access on the user's behalf | `test-cli` (later a web app) |
| **Authorization server** | issues tokens | Keycloak, realm `shop` |
| **Resource server** | the API that holds the data and checks tokens | `shop-api` (stage 4) |

```
 user ──login──► Client ──(1) credentials──► Keycloak
                   │    ◄──(2) tokens──────────┘
                   │
                   └──(3) Authorization: Bearer <access_token>──► API ──(4) check token──► data
```

**OAuth 2.0** is about *authorization*: "this client may call this API". Its result is the **access token**.
**OpenID Connect (OIDC)** is a thin layer on top that adds *authentication*: "this is who the user is". It adds the **ID token**, the `userinfo` endpoint, and the discovery document. You switch it on by asking for `scope=openid`.

### 2. Grant types (ways to get a token)
A *grant* is a recipe for getting tokens from the token endpoint (`POST /protocol/openid-connect/token`).

| Grant | `grant_type=` | Who logs in | Use it for | Script |
| --- | --- | --- | --- | --- |
| Password | `password` | user, by sending the password to the app | tests only. Removed in OAuth 2.1 | `02` |
| Client credentials | `client_credentials` | the client itself, no user | service-to-service, cron jobs | `05` |
| Refresh token | `refresh_token` | nobody: reuse an existing session | renew an expired access token | `06` |
| Authorization code (+ PKCE) | `authorization_code` | user, on Keycloak's own page | **every real login** | stage 5 |

Why is the password grant bad? The app sees the password, can't use MFA or social login, and teaches users to type passwords into random apps. We use it here only because it fits in one curl command.

### 3. The three tokens
| | Access token | ID token | Refresh token |
| --- | --- | --- | --- |
| Purpose | call APIs | tell the **app** who logged in | get new access tokens |
| Audience (`aud`) | the API (`shop-api`) | the client (`test-cli`) | Keycloak itself |
| Send it to | APIs, in `Authorization: Bearer ...` | nobody, the app reads it | only Keycloak's token endpoint |
| Lifetime (default) | 5 min | 5 min | 30 min (tied to the session) |
| Format | signed JWT (RS256) | signed JWT (RS256) | JWT signed with a secret only Keycloak has (HS512). Treat it as opaque |

The most common beginner mistake: sending the **ID token** to an API. Don't. APIs accept **access tokens** only.

### 4. JWT anatomy
A JWT is three base64url strings joined by dots: `header.payload.signature`.

- **Header**: `alg` (how it is signed, `RS256`) and `kid` (which key signed it).
- **Payload**: the *claims*. Readable by anyone who has the token: base64 is encoding, **not encryption**. Never put secrets in a token.
- **Signature**: proves the header and payload were created by Keycloak and not changed.

The claims you will use most:

| Claim | Meaning | Who checks it |
| --- | --- | --- |
| `iss` | issuer: realm URL | API must check it |
| `aud` | audience: who the token is for | API must check it |
| `exp` / `iat` | expires at / issued at (Unix seconds) | API must check `exp` |
| `sub` | user id (stable UUID). Use it as the user key in your database | API |
| `azp` | the client that requested the token | optional |
| `sid` | Keycloak session id | optional |
| `scope` | granted scopes | optional |
| `realm_access.roles` / `resource_access.<client>.roles` | roles (stage 2) | API, for permissions |

### 5. Signatures, JWKS, and `kid`
Keycloak signs access tokens with a **private key** that never leaves Keycloak. It publishes the matching **public keys** at the **JWKS** endpoint (`/protocol/openid-connect/certs`).

An API verifies a token like this:
1. Read `kid` from the token header.
2. Find the key with that `kid` in the JWKS (download once, cache it).
3. Check the signature over `header.payload` with that public key.
4. Check `iss`, `aud`, `exp`.

Why `kid`? Keys get **rotated**. During a rotation the JWKS contains old and new keys, and `kid` says which one to use. Libraries refresh the JWKS automatically when they see an unknown `kid`.

`04-verify-signature.sh` does all four steps with `openssl`, so you can see there is no magic.

### 6. Online vs offline validation
| | Offline (signature + claims) | Online (introspection) |
| --- | --- | --- |
| How | verify with JWKS public key, locally | `POST /token/introspect` to Keycloak, per request |
| Speed | very fast, no network call | one HTTP call each time |
| Needs a client secret | no | yes (the API must be a confidential client) |
| Notices logout / disabled user | **no**, token is valid until `exp` | yes, immediately |
| Typical use | most APIs | very sensitive actions, or opaque tokens |

Short access tokens (5 min) are the compromise: offline speed, and at most a few minutes of "ghost access" after logout.

### 7. Sessions, refresh, and logout
When a user logs in, Keycloak creates a **session** (`sid`). Tokens are tied to it.

- **Access token lifespan** (5 min): how long one access token works.
- **SSO Session Idle** (30 min): the session dies if no refresh/login happens for this long. The refresh token's `exp` follows it.
- **SSO Session Max** (10 h): the session dies after this, no matter what.

All three are in **Realm settings → Sessions / Tokens**.

**Refreshing** gives a brand-new access token in the same session, and **re-reads the user's roles**. So a role change shows up at the next refresh, not instantly.

**Logout** deletes the session:
- refresh token → dead (`Session not active`)
- introspection → `active: false`
- the access token's signature → **still valid until `exp`** (`09-logout.sh` proves it)

### 8. Service accounts
With **Client credentials**, the client logs in as itself. Keycloak creates a hidden user for it, `service-account-<clientId>`, and you give that user roles like any other (tab **Service accounts roles** on the client). The token has no refresh token: the service just asks again with its secret.

### 9. The Admin REST API
Every button in the Admin Console calls `http://localhost:8080/admin/realms/...`. You get an admin token from the `master` realm through the built-in `admin-cli` client, then call the API. Use it to automate users, groups, and clients from your own backend. Reference: https://www.keycloak.org/docs-api/latest/rest-api/

## Setup (once)
`shop-api` needs **Service accounts** for the client credentials grant. In the console:
1. **Clients → shop-api → Settings → Capability config**: turn on **Service accounts roles** → Save.
2. Tab **Service accounts roles → Assign role → Filter by clients** → `shop-api` `orders-read` → Assign.
3. Tab **Credentials**: copy the **Client secret**. If it is not `shop-api-secret` (it won't be if you built the realm by hand), run `export API_SECRET=<your secret>`.

Or let the script do it: `./00-setup.sh`

## Run the scripts in order
```bash
chmod +x *.sh
./01-discovery.sh            # all endpoints of the realm
./02-password-grant.sh       # get tokens as hassan (saved in .tokens/)
./03-anatomy.sh              # take the 3 tokens apart
./04-verify-signature.sh     # offline validation with openssl
./05-client-credentials.sh   # shop-api logs in as itself
./06-refresh.sh              # new access token, same session
./07-userinfo.sh             # who owns this token?
./08-introspect.sh           # online validation
./09-logout.sh               # what logout kills, and what it doesn't
./10-admin-api.sh            # create a user, add to a group, delete
```

Results I got (Keycloak 26.8.2):
- Access token `alg: RS256`, refresh token `alg: HS512`. JWKS has two keys: one `sig` (RS256) and one `enc` (RSA-OAEP).
- ID token `aud` = `test-cli`, access token `aud` = `shop-api`.
- Client credentials token: `preferred_username: service-account-shop-api`, role `orders-read`, no refresh token.
- After refresh: same `sid`, different token.
- After logout: refresh → `Session not active`, introspection → `active: false`, signature check → still ✅ valid.
- Changing one character in the token payload → ❌ signature invalid.

## Files
| File | What it shows |
| --- | --- |
| `lib.sh` | settings (realm, clients, secret) and helpers (JWT decoding, token storage) |
| `00-setup.sh` | enable the service account on `shop-api` |
| `01` to `10` | one concept per script, see the list above |
| `.tokens/` | tokens saved between scripts (git-ignored) |

## Exercises
1. **Tamper:** edit one character in the middle part of `.tokens/access_token`, then run `./04-verify-signature.sh`. Why does it fail even though you can still decode the payload?
2. **Roles at refresh:** run `./02-password-grant.sh hassan`, then give hassan the client role `orders-read` in the console. Check `./03-anatomy.sh` (old token), then `./06-refresh.sh` and `./03-anatomy.sh` again.
3. **Disabled user:** get a token for sara, disable sara in the console, then run `./08-introspect.sh` and `./04-verify-signature.sh`. Which one notices?
4. **Lifetimes:** set Access Token Lifespan to 1 minute, get a token, wait 70 seconds, and run `./04-verify-signature.sh` and `./07-userinfo.sh`.
5. **Wrong audience:** request a token for `boss` and use `jq` to read its `aud`. Now remove the audience mapper from `test-cli` and request again. What would an API that checks `aud` do with the new token?
6. **Key rotation:** in **Realm settings → Keys → Add providers**, add a new `rsa-generated` key with a higher priority. Get a new token: which `kid` does it have? Does the old token still verify?
7. **Admin API:** extend `10-admin-api.sh` to give the new user the realm role `customer` (`POST /users/{id}/role-mappings/realm`).

## Next
In stage 4 we write our first real code: an Express API that does what `04-verify-signature.sh` does, with the `jose` library, and uses the roles from the token to allow or deny requests.
