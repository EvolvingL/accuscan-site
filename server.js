/**
 * AccuScan — static marketing site server.
 * Mirrors the AccuQuote hosting setup: a tiny Express server that serves the
 * landing page and static assets from the repo root. No backend, no secrets.
 */
import express from 'express';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = __dirname;
const PORT = process.env.PORT || 3000;

const app = express();

// Lightweight security headers (matches the intent of render.yaml headers).
app.use((req, res, next) => {
  res.setHeader('X-Frame-Options', 'SAMEORIGIN');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  next();
});

// Health check for Render.
app.get('/healthz', (req, res) => res.status(200).send('ok'));

// Home.
app.get('/', (req, res) => res.sendFile(join(ROOT, 'index.html')));

// Static assets (images, etc.) served from the repo root.
app.use(express.static(ROOT, { extensions: ['html'], maxAge: '1h' }));

// Single-page fallback — any unmatched route returns the landing page.
app.get('*', (req, res) => res.sendFile(join(ROOT, 'index.html')));

app.listen(PORT, () => {
  console.log(`AccuScan site listening on :${PORT}`);
});
