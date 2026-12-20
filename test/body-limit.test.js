import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const PORT = 39000 + Math.floor(Math.random() * 500);

function post(body) {
  return new Promise((resolve) => {
    const req = request({ host: '127.0.0.1', port: PORT, path: '/api/override', method: 'POST',
      headers: { host: `localhost:${PORT}`, 'content-type': 'application/json', origin: `http://localhost:${PORT}` } },
    (res) => { res.resume(); res.on('end', () => resolve(res.statusCode)); res.on('error', () => resolve(res.statusCode)); });
    req.on('error', () => resolve('error'));
    req.write(body);
    req.end();
  });
}

test('oversized POST body gets 413', async (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'kanban-srv-'));
  const child = spawn(process.execPath, ['server.js'], {
    cwd: new URL('..', import.meta.url).pathname,
    env: { ...process.env, PORT: String(PORT), T3_USERDATA: dir, T3K_DATA_DIR: dir },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  t.after(() => child.kill());
  await new Promise((resolve) => child.stdout.once('data', resolve));
  assert.equal(await post('x'.repeat(1_000_000)), 413);
  assert.equal(await post(JSON.stringify({ pad: 'y'.repeat(20_000) })), 413);
});
