// -----------------------------------------------------------------------------
// Tiny HTML helpers. No template engine, to keep the focus on the login flow.
// -----------------------------------------------------------------------------
import { config } from './config.js';

const escape = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
export const json = (obj) => `<pre>${escape(JSON.stringify(obj, null, 2))}</pre>`;

export const page = (body) => `<!doctype html>
<html><head><meta charset="utf-8"><title>${escape(config.appName)}</title>
<style>
  body { font-family: system-ui, sans-serif; max-width: 820px; margin: 40px auto; padding: 0 16px; }
  header { display: flex; justify-content: space-between; align-items: baseline; border-bottom: 1px solid #ddd; }
  nav a { margin-right: 14px; }
  pre { background: #f5f5f5; padding: 12px; overflow: auto; font-size: 13px; }
  small { color: #777; }
</style></head>
<body>
<header><h1>${escape(config.appName)}</h1><small>client <b>${escape(config.clientId)}</b> on :${config.port}</small></header>
${body}
</body></html>`;

export const nav = `<nav>
  <a href="/">Home</a><a href="/tokens">My tokens</a><a href="/orders">Call the API</a><a href="/refresh">Refresh now</a><a href="/logout">Logout</a>
</nav>`;

export { escape };
