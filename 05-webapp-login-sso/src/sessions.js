// -----------------------------------------------------------------------------
// Our app's own sessions (a cookie in the browser + data on the server).
//
// Two kinds of sessions exist in this stage:
//   - Keycloak's SSO session: a cookie on localhost:8080, shared by ALL apps of the realm
//   - this app's session:     a cookie on localhost:3001 (or 3002), only for this app
//
// For back-channel logout we must find "our sessions that belong to Keycloak session X",
// so we keep an index: Keycloak sid -> our session ids.
// -----------------------------------------------------------------------------
import session from 'express-session';
import { config } from './config.js';

// MemoryStore is fine for learning. Production: Redis or a database (sessions survive restarts
// and work with several app instances).
export const store = new session.MemoryStore();

export const sessionMiddleware = session({
  name: `sid-${config.port}`, // both apps run on "localhost": different cookie names keep them apart
  secret: config.sessionSecret, // signs the cookie so it can't be forged
  store,
  resave: false,
  saveUninitialized: false,
  cookie: {
    httpOnly: true, // JavaScript in the page can't read the cookie (protects against XSS stealing it)
    sameSite: 'lax', // sent on normal navigation (needed for the redirect back from Keycloak)
    // secure: true  // in production (HTTPS) also add this
  },
});

const bySid = new Map(); // Keycloak sid -> Set of our session ids

export function remember(keycloakSid, ourSessionId) {
  if (!bySid.has(keycloakSid)) bySid.set(keycloakSid, new Set());
  bySid.get(keycloakSid).add(ourSessionId);
}

export function destroyByKeycloakSid(keycloakSid) {
  const ids = bySid.get(keycloakSid) ?? new Set();
  for (const id of ids) store.destroy(id, () => {});
  bySid.delete(keycloakSid);
  return ids.size;
}
