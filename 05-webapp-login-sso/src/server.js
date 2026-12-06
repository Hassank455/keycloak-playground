// -----------------------------------------------------------------------------
// Stage 5: a server-rendered web app that logs users in with Keycloak.
//
//  /login     -> redirect to Keycloak's login page
//  /callback  -> Keycloak sends the user back with a code; we exchange it for tokens
//  /tokens    -> show the decoded tokens
//  /orders    -> call the stage 4 API with the access token (refreshing it if needed)
//  /refresh   -> force a token refresh
//  /logout    -> end our session AND the Keycloak session
//  POST /backchannel-logout -> Keycloak tells us a session ended elsewhere
// -----------------------------------------------------------------------------
import express from 'express';
import { config } from './config.js';
import { startLogin, finishLogin, refresh, logoutUrl, verifyLogoutToken } from './oidc.js';
import { sessionMiddleware, remember, destroyByKeycloakSid } from './sessions.js';
import { page, nav, json, escape } from './views.js';

const app = express();
app.use(sessionMiddleware);

const decode = (jwt) => JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());

// ---- Home ------------------------------------------------------------------------
app.get('/', (req, res) => {
  const user = req.session.user;
  if (!user) {
    return res.send(page(`<p>You are not logged in.</p><p><a href="/login"><b>Login with Keycloak</b></a></p>`));
  }
  res.send(page(`${nav}
    <p>Hello <b>${escape(user.preferred_username)}</b> (${escape(user.email ?? 'no email')})</p>
    <p><small>Keycloak session (sid): ${escape(user.sid)}<br>Our session: ${escape(req.session.id)}</small></p>`));
});

// ---- 1) Login: send the browser to Keycloak ----------------------------------------
app.get('/login', async (req, res) => {
  const { url, codeVerifier, state, nonce } = await startLogin();
  req.session.pending = { codeVerifier, state, nonce }; // remember until /callback
  res.redirect(url.href);
});

// ---- 2) Callback: exchange the code for tokens -------------------------------------
app.get('/callback', async (req, res) => {
  try {
    if (!req.session.pending) throw new Error('No login in progress (did you open /callback directly?)');
    const tokens = await finishLogin(new URL(req.originalUrl, config.baseUrl), req.session.pending);
    delete req.session.pending;

    const claims = tokens.claims(); // validated id_token claims

    // Prevent session fixation: get a brand-new session id right after login
    await new Promise((ok, fail) => req.session.regenerate((e) => (e ? fail(e) : ok())));

    req.session.user = { sub: claims.sub, sid: claims.sid, preferred_username: claims.preferred_username, email: claims.email };
    req.session.tokens = {
      access_token: tokens.access_token,
      refresh_token: tokens.refresh_token,
      id_token: tokens.id_token,
      expires_at: Date.now() + tokens.expires_in * 1000,
    };
    remember(claims.sid, req.session.id); // for back-channel logout
    res.redirect('/');
  } catch (err) {
    res.status(400).send(page(`<p>Login failed: ${escape(err.message)}</p><p><a href="/">Home</a></p>`));
  }
});

// ---- Guard for pages that need a logged-in user -------------------------------------
const requireLogin = (req, res, next) => (req.session.user ? next() : res.redirect('/login'));

/** Return a valid access token, refreshing it first if it expires within 30 s. */
async function accessToken(req) {
  const t = req.session.tokens;
  if (Date.now() < t.expires_at - 30_000) return t.access_token;
  const r = await refresh(t.refresh_token);
  req.session.tokens = {
    ...t,
    access_token: r.access_token,
    refresh_token: r.refresh_token ?? t.refresh_token,
    expires_at: Date.now() + r.expires_in * 1000,
  };
  return r.access_token;
}

// ---- 3) Look at the tokens ----------------------------------------------------------
app.get('/tokens', requireLogin, (req, res) => {
  const t = req.session.tokens;
  const access = decode(t.access_token);
  res.send(page(`${nav}
    <h2>ID token <small>(for this app: who logged in)</small></h2>${json(decode(t.id_token))}
    <h2>Access token <small>(for the API) expires in ${Math.round((t.expires_at - Date.now()) / 1000)} s</small></h2>
    ${json({ aud: access.aud, azp: access.azp, sid: access.sid, realm_access: access.realm_access, resource_access: access.resource_access })}
    <p><small>The tokens live on the SERVER, in the session. The browser only has a session cookie.</small></p>`));
});

// ---- 4) Call the stage 4 API ---------------------------------------------------------
app.get('/orders', requireLogin, async (req, res) => {
  try {
    const token = await accessToken(req);
    // Same token, two endpoints: /orders/mine needs any valid token,
    // /orders needs the client role shop-api: orders-read (sara, lina, boss have it; hassan does not).
    let html = '';
    for (const path of ['/orders/mine', '/orders']) {
      const r = await fetch(`${config.apiUrl}${path}`, { headers: { Authorization: `Bearer ${token}` } });
      html += `<p>GET ${escape(config.apiUrl + path)} answered <b>${r.status}</b></p>\n${json(await r.json())}`;
    }
    res.send(page(`${nav}${html}`));
  } catch (err) {
    res.send(page(`${nav}<p>Could not call the API: ${escape(err.message)}</p><p><small>Is stage 4 running on ${escape(config.apiUrl)}?</small></p>`));
  }
});

app.get('/refresh', requireLogin, async (req, res) => {
  try {
    req.session.tokens.expires_at = 0; // pretend it expired
    await accessToken(req);
    res.redirect('/tokens');
  } catch (err) {
    // Refresh fails when the Keycloak session is gone (logout elsewhere, idle timeout...)
    req.session.destroy(() => res.send(page(`<p>Refresh failed (${escape(err.message)}). Your Keycloak session ended. <a href="/login">Login again</a></p>`)));
  }
});

// ---- 5) Logout ------------------------------------------------------------------------
app.get('/logout', (req, res) => {
  const idToken = req.session.tokens?.id_token;
  req.session.destroy(() => res.redirect(logoutUrl(idToken).href));
});

// ---- 6) Back-channel logout (server to server, called by Keycloak) ------------------
app.post('/backchannel-logout', express.urlencoded({ extended: false }), async (req, res) => {
  try {
    const claims = await verifyLogoutToken(req.body.logout_token);
    const n = destroyByKeycloakSid(claims.sid);
    console.log(`[back-channel] Keycloak ended session ${claims.sid}, destroyed ${n} local session(s)`);
    res.sendStatus(200);
  } catch (err) {
    console.log(`[back-channel] rejected: ${err.message}`);
    res.sendStatus(400);
  }
});

app.listen(config.port, () => console.log(`${config.appName} on ${config.baseUrl} (client ${config.clientId})`));
