// -----------------------------------------------------------------------------
// Stage 4: a small "orders" API protected by Keycloak tokens.
//
// Route              Who may call it
// GET  /health       anyone (no token)
// GET  /me           any valid token
// GET  /orders/mine  any valid token, sees only their own orders (uses "sub")
// GET  /orders       client role orders-read   (sara via group, lina, boss via composite, service account)
// POST /orders       client role orders-write  (lina via sub-group, boss via composite)
// GET  /admin/stats  realm role admin          (boss)
// -----------------------------------------------------------------------------
import express from 'express';
import { config } from './config.js';
import { authenticate, requireRealmRole, requireClientRole } from './auth.js';

const app = express();
app.use(express.json());

// In-memory "database". In a real app, orders would store the user's "sub" (stable id),
// never their username (usernames and emails can change).
const orders = [];

// --- public --------------------------------------------------------------------
app.get('/health', (req, res) => res.json({ status: 'ok' }));

// --- any logged-in user ----------------------------------------------------------
app.get('/me', authenticate, (req, res) => {
  const { sub, preferred_username, email, azp, realm_access, resource_access, groups } = req.auth;
  res.json({ sub, preferred_username, email, azp, groups, realm_access, resource_access });
});

app.get('/orders/mine', authenticate, (req, res) => {
  // Ownership check: authorization based on WHO you are, not only on roles.
  res.json(orders.filter((o) => o.ownerId === req.auth.sub));
});

// --- role based ------------------------------------------------------------------
app.get('/orders', authenticate, requireClientRole('orders-read'), (req, res) => {
  res.json(orders);
});

app.post('/orders', authenticate, requireClientRole('orders-write'), (req, res) => {
  const order = {
    id: orders.length + 1,
    item: req.body?.item ?? 'unknown',
    ownerId: req.auth.sub, // the user id from the token
    createdBy: req.auth.preferred_username, // only for display
    createdAt: new Date().toISOString(),
  };
  orders.push(order);
  res.status(201).json(order);
});

app.get('/admin/stats', authenticate, requireRealmRole('admin'), (req, res) => {
  res.json({ orders: orders.length, owners: new Set(orders.map((o) => o.ownerId)).size });
});

app.listen(config.port, () => {
  console.log(`Orders API on http://localhost:${config.port}`);
  console.log(`Accepting tokens from ${config.issuer} with aud=${config.audience}`);
});
