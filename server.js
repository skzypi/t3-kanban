// Local HTTP server: serves the board page and a JSON API built from T3's state.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { COLUMNS, applyOverride, autoColumn, runProblem } from './src/columns.js';
import { isAllowedRequest } from './src/guard.js';
import { createIdleExit } from './src/idle.js';
import { createOverrideStore } from './src/overrides.js';
import { readT3Runtime, readThreads } from './src/t3data.js';

const ROOT = fileURLToPath(new URL('.', import.meta.url));
const PUBLIC = join(ROOT, 'public');
const PORT = Number(process.env.PORT) || 3780;
const USERDATA = process.env.T3_USERDATA || join(homedir(), '.t3', 'userdata');
const DB = join(USERDATA, 'statev2.sqlite');
// Per-user data lives outside the code (the menu bar app passes ~/Library/Application Support/T3 Kanban/data).
const DATA_DIR = process.env.T3K_DATA_DIR || join(ROOT, 'data');
const overrides = createOverrideStore(join(DATA_DIR, 'overrides.json'));
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml', '.ttf': 'font/ttf' };
// The app's font, served from here so that the board loads nothing from the network.
const FONT = join(ROOT, 'menubar', 'Resources', 'Jost.ttf');

function buildCards() {
  const threads = readThreads(DB);
  // An empty list (fresh or unreadable DB) says nothing about which sessions are gone: skip pruning.
  if (threads.length > 0) overrides.prune(threads.map((t) => t.id));
  const ovs = overrides.get();
  return threads.map((t) => {
    const auto = autoColumn(t);
    const { column, overridden } = applyOverride(auto, ovs[t.id], t.round);
    return { id: t.id, projectId: t.projectId, projectName: t.projectName, title: t.title, updatedAt: t.updatedAt, model: t.model, column, auto, overridden, problem: runProblem(t), round: t.round, snoozed: t.snoozed };
  });
}

function buildBoard() {
  const cards = buildCards();
  const projects = new Map();
  for (const c of cards) {
    if (!projects.has(c.projectId)) projects.set(c.projectId, { id: c.projectId, name: c.projectName, counts: { answer: 0, react: 0, progress: 0, todo: 0 } });
    if (!c.snoozed && c.column in projects.get(c.projectId).counts) projects.get(c.projectId).counts[c.column]++;
  }
  return { generatedAt: new Date().toISOString(), t3: readT3Runtime(USERDATA), columns: COLUMNS, projects: [...projects.values()], cards };
}

const send = (res, status, body, type = 'application/json; charset=utf-8') => {
  res.writeHead(status, { 'content-type': type, 'cache-control': 'no-store' });
  res.end(typeof body === 'string' || Buffer.isBuffer(body) ? body : JSON.stringify(body));
};

const MAX_BODY = 10_000;
class BodyTooLarge extends Error {}

// Hard limit: reject on Content-Length up front, and stop reading as soon as the running total passes MAX_BODY.
async function readJson(req) {
  if (Number(req.headers['content-length']) > MAX_BODY) throw new BodyTooLarge('body too large');
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY) throw new BodyTooLarge('body too large');
    chunks.push(chunk);
  }
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}

const server = createServer(async (req, res) => {
  idle?.touch();
  const url = new URL(req.url, 'http://localhost');
  const allowed = isAllowedRequest({ method: req.method, host: req.headers.host, origin: req.headers.origin, contentType: req.headers['content-type'] }, PORT);
  if (!allowed) return send(res, 403, { error: 'forbidden' });
  try {
    if (req.method === 'GET' && url.pathname === '/api/board') return send(res, 200, buildBoard());
    if (req.method === 'POST' && url.pathname === '/api/override') {
      const { threadId, column } = await readJson(req);
      const card = buildCards().find((c) => c.id === threadId);
      if (!card || !COLUMNS.some((c) => c.id === column)) return send(res, 400, { error: 'unknown thread or column' });
      overrides.set(threadId, column, card.auto, card.round);
      res.writeHead(204).end();
      return;
    }
    if (req.method === 'GET') {
      const rel = normalize(url.pathname === '/' ? '/index.html' : url.pathname).replace(/^([/\\])+/, '');
      const file = rel === 'jost.ttf' ? FONT : join(PUBLIC, rel);
      if (file !== FONT && !file.startsWith(PUBLIC + sep)) return send(res, 403, { error: 'forbidden' });
      const body = await readFile(file).catch(() => null);
      if (!body) return send(res, 404, { error: 'not found' });
      return send(res, 200, body, MIME[extname(file)] || 'application/octet-stream');
    }
    send(res, 405, { error: 'method not allowed' });
  } catch (err) {
    if (err instanceof BodyTooLarge) {
      res.writeHead(413, { 'content-type': 'application/json; charset=utf-8', connection: 'close' });
      res.end(JSON.stringify({ error: 'body too large' }), () => req.destroy());
      return;
    }
    send(res, 500, { error: String(err?.message || err) });
  }
});

// Set only by the menu bar app (server on demand); unset = run until stopped.
const IDLE_EXIT_MS = Number(process.env.T3K_IDLE_EXIT_MS) || 0;
const idle = IDLE_EXIT_MS > 0
  ? createIdleExit({ ms: IDLE_EXIT_MS, onIdle: () => { console.log('T3 Kanban: idle, exiting'); server.close(); process.exit(0); } })
  : null;

server.listen(PORT, '127.0.0.1', () => console.log(`T3 Kanban: http://localhost:${PORT}`));
