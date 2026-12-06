# Stage 5: Web app login (Authorization Code + PKCE), SSO, and logout

Until now we got tokens with the **password grant**: our script saw the user's password. Real apps never do that. In this stage the user types the password **on Keycloak's page**, and the app only gets back a short code that it trades for tokens.

We run **the same app twice** as two different Keycloak clients:

| App        | URL                     | Keycloak client | Secret              |
|------------|-------------------------|-----------------|---------------------|
| Shop Web   | http://localhost:3001   | `shop-web`      | `shop-web-secret`   |
| Shop Admin | http://localhost:3002   | `shop-admin`    | `shop-admin-secret` |

Log in to one, and you are logged in to the other without typing a password (**SSO**). Log out of one, and you are logged out of both (**single logout**). Both call the stage 4 API with the user's access token.

## What you will learn
- The **Authorization Code flow** step by step: front channel vs back channel
- **PKCE**, **state** and **nonce**: what each one protects against
- Why the redirect URI must be registered **exactly**
- Where a web app keeps tokens (on the server, not in the browser), and the session cookie
- **Session fixation** and why we regenerate the session id after login
- How **SSO** works: the Keycloak session cookie
- **RP-initiated logout** (`end_session_endpoint`) and **back-channel logout**
- Refreshing tokens on the server, and what happens when the Keycloak session is gone

## New concepts

### 1. The Authorization Code flow
```
 Browser                      Shop Web (:3001)                    Keycloak (:8080)
    |  GET /login                   |                                    |
    |------------------------------>|  make code_verifier, state, nonce  |
    |  302 to Keycloak /auth?...    |  (saved in the session)            |
    |<------------------------------|                                    |
    |  GET /auth?client_id=shop-web&redirect_uri=.../callback            |
    |      &response_type=code&code_challenge=..&state=..&nonce=..       |
    |------------------------------------------------------------------->|
    |  login page; user types the password HERE, never in our app        |
    |<------------------------------------------------------------------>|
    |  302 to http://localhost:3001/callback?code=XYZ&state=..           |
    |<-------------------------------------------------------------------|
    |  GET /callback?code=XYZ&state=..                                   |
    |------------------------------>|  POST /token  (back channel)       |
    |                               |  code + code_verifier + secret     |
    |                               |----------------------------------->|
    |                               |  access, id, refresh tokens        |
    |                               |<-----------------------------------|
    |  302 /   + session cookie     |                                    |
    |<------------------------------|                                    |
```
- **Front channel**: messages that travel through the browser (redirects). Anyone looking at the browser can see them, so only the `code` goes this way, never a token.
- **Back channel**: a direct server-to-server call (our app to Keycloak). The tokens go this way, and the app proves who it is with its **client secret**.
- The `code` is short-lived (about 1 minute) and can be used **once**.

In code this is just three calls of [`openid-client`](https://github.com/panva/openid-client) (see `src/oidc.js`): `discovery()` once at startup, `buildAuthorizationUrl()` in `/login`, `authorizationCodeGrant()` in `/callback`.

### 2. PKCE, state and nonce
Three random values, each closing a different hole:

| Value | Sent in /auth as | Checked when | Protects against |
|---|---|---|---|
| `code_verifier` (PKCE) | `code_challenge = SHA256(verifier)` | Keycloak checks it in `/token` | A stolen `code` is useless: the thief doesn't have the verifier |
| `state` | `state` | our `/callback` checks it comes back unchanged | **CSRF**: an attacker making your browser finish *their* login |
| `nonce` | `nonce` | we check the `id_token` contains it | **Replay** of an old id_token |

PKCE was made for public clients (mobile/SPA) that have no secret, but today it is recommended for **every** client (OAuth 2.1). We turned it into a rule: client attribute `pkce.code.challenge.method = S256`, so Keycloak refuses a login without it.

All three are saved in the session in `/login` and checked in `/callback`. That's why opening `/callback` directly fails with `No login in progress`.

### 3. Redirect URIs must be exact
Keycloak only sends the code to a `redirect_uri` registered on the client. If it accepted any URL, an attacker could send a victim to `.../auth?client_id=shop-web&redirect_uri=https://evil.com` and receive the code. We register exactly `http://localhost:3001/callback`. Wildcards like `http://localhost:3001/*` work but are weaker; avoid them in production.

### 4. Confidential web app, tokens on the server
Our app has a backend, so it can keep a secret: it's a **confidential** client. Only the **Standard flow** is enabled (no direct access grants: a real web app never sees the password).

The tokens are stored **in the server-side session** (`express-session`). The browser only gets a cookie with a random session id:
- `httpOnly`: JavaScript in the page can't read it (XSS can't steal it)
- `sameSite=lax`: the cookie isn't sent on cross-site POSTs (CSRF protection)
- `secure`: should be on in production (HTTPS only); off here because we use http://localhost

This pattern is often called **BFF** (Backend For Frontend). Each app uses its own cookie name (`sid-3001`, `sid-3002`) because cookies don't care about ports: both apps are `localhost`.

> `MemoryStore` loses sessions on restart and doesn't scale. In production use Redis or a database store.

### 5. Session fixation
If an attacker could plant a known session id in your browser before you log in, they'd share your session afterwards. Fix: after a successful login we call `req.session.regenerate()`, so the logged-in session always has a new id.

### 6. Two kinds of sessions, and how SSO works
There are **two** sessions:
1. **Our app's session**: cookie `sid-3001` on our app. Holds the tokens.
2. **The Keycloak session**: cookies `KEYCLOAK_SESSION` and `KEYCLOAK_IDENTITY` on `localhost:8080`, path `/realms/shop/`. Visible in the console under **Sessions**.

When Shop Admin sends you to Keycloak, the browser sends the Keycloak cookie, Keycloak sees you're already logged in and redirects straight back with a code. No form. That's **SSO**. Both apps get tokens with the **same `sid`** (Keycloak session id), you can see it on the home page.

SSO works per realm: every client in realm `shop` shares it. A user logged in to `shop` is not logged in to `master`.

### 7. Logout: RP-initiated and back-channel
Logging out of our app only deletes **our** session. The Keycloak session is still alive, so the next "Login" would log you in again with no password. A real logout has two parts:

**RP-initiated logout** (RP = relying party = our app). `/logout` destroys our session, then redirects the browser to Keycloak's `end_session_endpoint`:
```
/realms/shop/protocol/openid-connect/logout?id_token_hint=<id token>&post_logout_redirect_uri=http://localhost:3001/
```
`id_token_hint` tells Keycloak which session and client this is, so it doesn't ask "Do you want to log out?". `post_logout_redirect_uri` must be registered on the client (attribute `post.logout.redirect.uris`).

**Back-channel logout.** Keycloak ended the session, but Shop Admin still has its own session with tokens. So Keycloak calls every client of that session **server to server**:
```
POST http://<host>:3002/backchannel-logout
logout_token=<JWT signed by Keycloak>
```
The `logout_token` is a JWT with `sid`, `sub`, and `events: {"http://schemas.openid.net/event/backchannel-logout": {}}`. Our app verifies the signature (same JWKS as in stage 4), finds the local sessions with that `sid` (`src/sessions.js` keeps a `sid -> session id` index) and destroys them.

Back-channel logout also fires when an admin clicks **Sign out** on a session in the console, or when the session expires.

> **host.docker.internal:** Keycloak makes this call, not your browser. Inside the Docker container `localhost` means the container itself, so the back-channel URL is `http://host.docker.internal:3002/backchannel-logout`. Docker Desktop on Mac knows this name; on Linux the stage 1 compose file adds it with `extra_hosts`. If Keycloak runs directly on your machine, use `APP_HOST=localhost`.

There is also **front-channel logout** (Keycloak loads each app's logout URL in hidden iframes in the browser). It depends on third-party cookies, which browsers are blocking, so back-channel is the reliable choice for server apps.

### 8. Refreshing on the server
The access token lives 5 minutes. Before calling the API, `accessToken(req)` checks whether it expires within 30 s and, if so, uses the refresh token. The user never notices. If the refresh fails (`invalid_grant: Session not active`), the Keycloak session is gone, so we destroy our session and ask the user to log in again.

### 9. ID token vs access token, again
Open `/tokens` after login:
- **ID token**: `aud: shop-web`, has `nonce`, `at_hash`, name and email. It's for **our app**, to know who logged in. Never send it to an API.
- **Access token**: `aud: shop-api` (thanks to the audience mapper), `azp: shop-web` (the client that asked for it), roles. It's for **the API**.

## Setup in the console (or run the script)
The quick way, with Keycloak in Docker from stage 1:
```bash
./scripts/setup.sh            # Keycloak in Docker
APP_HOST=localhost ./scripts/setup.sh   # Keycloak running directly on your machine
```
By hand, for each app (`shop-web` on 3001, then `shop-admin` on 3002), in realm **shop**:
1. **Clients → Create client**. Client type `OpenID Connect`, Client ID `shop-web`, name `Shop Web`. **Next**.
2. **Capability config**: Client authentication **On** (confidential). Authentication flow: only **Standard flow** checked (uncheck Direct access grants). PKCE Method: **S256**. **Next**.
3. **Login settings**:
   - Root URL `http://localhost:3001`
   - Valid redirect URIs `http://localhost:3001/callback`
   - Valid post logout redirect URIs `http://localhost:3001/`
   - Web origins `http://localhost:3001`
   - **Save**.
4. Tab **Settings**, section **Logout settings**: Front channel logout **Off**, Backchannel logout URL `http://host.docker.internal:3001/backchannel-logout`, Backchannel logout session required **On**. **Save**.
5. Tab **Credentials**: copy the **Client secret**. A client made by hand gets a random secret, so put it in `CLIENT_SECRET` in your `.env.web` / `.env.admin`.
6. Tab **Client scopes → shop-web-dedicated → Configure a new mapper → Audience**: name `audience shop-api`, Included Client Audience `shop-api`, Add to access token **On**. Without it the stage 4 API answers 401.

## Run it
Keycloak (stage 1) and the stage 4 API should be running.
```bash
cd 05-webapp-login-sso
npm install
cp .env.web.example .env.web
cp .env.admin.example .env.admin
npm run dev:web      # terminal 1 -> http://localhost:3001
npm run dev:admin    # terminal 2 -> http://localhost:3002
```
Try it in the browser:
1. Open http://localhost:3001, click **Login**, log in as `hassan` / `hassan`.
2. Open http://localhost:3002 and click **Login**: no password asked. Same `sid` on both home pages.
3. **My tokens**: compare the two tokens (section 9).
4. **Call the API**: `/orders/mine` gives 200, `/orders` gives 403 (hassan has no `orders-read`). Log in as `sara` and both are 200.
5. Console → realm shop → **Sessions**: one session for hassan, with both clients in it.
6. Click **Logout** on 3001, then refresh 3002: logged out too. Terminal 2 prints `[back-channel] Keycloak ended session ...`.

> Use a private window, or log out first, to switch users: SSO will happily log you in as the last user.

Or watch every redirect with curl:
```bash
./scripts/login-flow.sh                      # hassan
USER_NAME=sara PASS=sara ./scripts/login-flow.sh
```

## Results (tested on Keycloak 26.8.2)
Output of `./scripts/login-flow.sh` (shortened):
```
== 1. Browser opens http://localhost:3001/login -> the app redirects to Keycloak
http://localhost:8080/realms/shop/protocol/openid-connect/auth
    redirect_uri=http%3A%2F%2Flocalhost%3A3001%2Fcallback scope=openid+profile+email
    code_challenge=We1EA-VQ...  code_challenge_method=S256  state=ujG08V...  nonce=j656MT...
    client_id=shop-web  response_type=code
== 3. User types hassan / ******  -> Keycloak redirects back to the app with ?code=...
   http://localhost:3001/callback?state=ujG08V...&session_state=mt-rqHHA...&iss=...&code=...
== 4. Browser follows it -> the app exchanges code + code_verifier for tokens (back channel)
   app answers: 302 -> http://localhost:3001/
== 5. Logged in on shop-web:
Hello <b>hassan</b>
== 6. SSO: open http://localhost:3002/login. Keycloak already knows us (cookie), so NO login form:
   Keycloak redirected straight back with a code: http://localhost:3002/callback?state=...
Hello <b>hassan</b>
== 7. Call the stage 4 API from shop-web (/orders)
GET http://localhost:4000/orders/mine answered 200
[]
GET http://localhost:4000/orders answered 403
{ "error": "forbidden", "message": "Needs client role shop-api: orders-read" }
== 8. Logout from shop-web -> app redirects to Keycloak end_session endpoint
   browser follows it -> Keycloak ends the SSO session and redirects to: http://localhost:3001/
== 9. shop-admin was logged out too (back-channel logout):
   yes: Keycloak POSTed a logout_token to http://localhost:3002/backchannel-logout
```
Shop Admin's log:
```
[back-channel] Keycloak ended session mt-rqHHAWNqXgjVZ6rz1F3AS, destroyed 1 local session(s)
```
Other checks:
| Action | Result |
|---|---|
| Open the callback URL a second time | `Login failed: No login in progress` (state/verifier already used) |
| `/refresh` while logged in | new access token, redirect to `/tokens` |
| Admin signs the user out (console **Sessions → Sign out**, or Admin API `POST /users/{id}/logout`) | back-channel call arrives, app shows `You are not logged in` |

## Files
```
05-webapp-login-sso/
├── package.json          start:web / start:admin (dev:* restarts on file change)
├── .env.web.example      settings for Shop Web  (port 3001, client shop-web)
├── .env.admin.example    settings for Shop Admin (port 3002, client shop-admin)
├── src/
│   ├── config.js         reads the env
│   ├── oidc.js           all Keycloak calls: discovery, login URL, code exchange, refresh, logout URL, logout_token check
│   ├── sessions.js       express-session setup + sid index for back-channel logout
│   ├── views.js          tiny HTML helpers
│   └── server.js         the routes
└── scripts/
    ├── setup.sh          creates both clients with the Admin API
    └── login-flow.sh     a "browser" made of curl, prints every step
```

## Exercises
1. **No PKCE:** in `src/oidc.js`, remove `code_challenge` from the login URL. What does Keycloak say? Then set the client's PKCE method back to empty in the console and try again.
2. **Wrong redirect:** in the console, change Valid redirect URIs to `http://localhost:3001/cb`. Click Login. Read the error page. Put it back.
3. **CSRF in action:** start a login in one browser, copy the `/callback?...` URL from Keycloak's redirect (DevTools, Network tab, "Preserve log"), and open it in a private window. Why does it fail?
4. **Logout without Keycloak:** change `/logout` to only destroy our session (no redirect). Log out and click Login again. What happens and why?
5. **Admin kill switch:** log in to both apps, then in the console **Sessions → hassan → Sign out**. Refresh both apps.
6. **Force re-login:** add a route `/login-again` that adds `prompt: 'login'` to the authorization URL. When would a real app want this? Also try `max_age: 60`.
7. **Short sessions:** Realm settings → Sessions → SSO Session Idle `2 minutes`. Log in, wait, and try `/refresh`.
8. **Consent:** on `shop-admin` turn **Consent required** on. Log in again.

## Next
Stage 6 moves the API to **NestJS**: first with our own guard (the `jose` approach from stage 4), then with `nest-keycloak-connect`, and we compare the two.
