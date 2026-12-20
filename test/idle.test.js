import { test, mock } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createIdleExit } from '../src/idle.js';

test('fires once after ms without touch', () => {
  mock.timers.enable({ apis: ['setInterval', 'Date'] });
  try {
    let fired = 0;
    const idle = createIdleExit({ ms: 1000, onIdle: () => fired++ });
    mock.timers.tick(900);
    assert.equal(fired, 0);
    mock.timers.tick(1100);
    assert.equal(fired, 1);
    mock.timers.tick(5000);
    assert.equal(fired, 1);
    idle.stop();
  } finally { mock.timers.reset(); }
});

test('touch keeps it alive', () => {
  mock.timers.enable({ apis: ['setInterval', 'Date'] });
  try {
    let fired = 0;
    const idle = createIdleExit({ ms: 1000, onIdle: () => fired++ });
    for (let i = 0; i < 10; i++) { mock.timers.tick(600); idle.touch(); }
    assert.equal(fired, 0);
    idle.stop();
  } finally { mock.timers.reset(); }
});

function startServer(extraEnv) {
  const dir = mkdtempSync(join(tmpdir(), 'kanban-idle-'));
  const port = 39500 + Math.floor(Math.random() * 400);
  const child = spawn(process.execPath, ['server.js'], {
    cwd: new URL('..', import.meta.url).pathname,
    env: { ...process.env, PORT: String(port), T3_USERDATA: dir, T3K_DATA_DIR: dir, ...extraEnv },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  const exited = new Promise((resolve) => child.once('exit', (code) => resolve(code)));
  return { child, exited };
}

test('server started with T3K_IDLE_EXIT_MS exits by itself with code 0', async (t) => {
  const { child, exited } = startServer({ T3K_IDLE_EXIT_MS: '400' });
  t.after(() => child.kill());
  const code = await Promise.race([exited, new Promise((r) => setTimeout(() => r('timeout'), 4000))]);
  assert.equal(code, 0);
});

test('server without T3K_IDLE_EXIT_MS keeps running (npm start)', async (t) => {
  const { child, exited } = startServer({ T3K_IDLE_EXIT_MS: '' });
  t.after(() => child.kill());
  const result = await Promise.race([exited.then(() => 'exited'), new Promise((r) => setTimeout(() => r('alive'), 1500))]);
  assert.equal(result, 'alive');
});
