import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { readThreads, readT3Runtime } from '../src/t3data.js';

function fixture() {
  const dir = mkdtempSync(join(tmpdir(), 't3db-'));
  const path = join(dir, 'statev2.sqlite');
  const db = new DatabaseSync(path);
  db.exec(`
    CREATE TABLE orchestration_v2_projection_threads (thread_id TEXT PRIMARY KEY, project_id TEXT, title TEXT, created_at TEXT, updated_at TEXT, archived_at TEXT, deleted_at TEXT, payload_json TEXT);
    CREATE TABLE projection_projects (project_id TEXT PRIMARY KEY, title TEXT, deleted_at TEXT);
    CREATE TABLE orchestration_v2_projection_runs (run_id TEXT PRIMARY KEY, thread_id TEXT, ordinal INTEGER, status TEXT);
    CREATE TABLE orchestration_v2_projection_runtime_requests (runtime_request_id TEXT PRIMARY KEY, thread_id TEXT, status TEXT, created_at TEXT);
    CREATE TABLE orchestration_v2_projection_messages (message_id TEXT PRIMARY KEY, thread_id TEXT, role TEXT, streaming INTEGER, created_at TEXT, payload_json TEXT);
  `);
  const now = new Date().toISOString();
  const addThread = (id, project, payload = {}, archived = null) =>
    db.prepare('INSERT INTO orchestration_v2_projection_threads VALUES (?,?,?,?,?,?,?,?)')
      .run(id, project, `T ${id}`, now, now, archived, null, JSON.stringify({ lineage: {}, modelSelection: { model: 'm1' }, ...payload }));
  db.exec(`INSERT INTO projection_projects VALUES ('p1','Projekt 1',NULL)`);
  addThread('a', 'p1');
  addThread('sub', 'p1', { lineage: { relationshipToParent: 'subagent' } });
  addThread('arch', 'p1', {}, now);
  addThread('orphan', 'mcp:x');
  addThread('settled', 'p1', { settledAt: now });
  addThread('oldsettled', 'p1', { settledAt: '2020-01-01T00:00:00.000Z' });
  db.exec(`INSERT INTO orchestration_v2_projection_runs VALUES ('r1','a',1,'running'),('r2','a',2,'completed')`);
  db.exec(`INSERT INTO orchestration_v2_projection_runtime_requests VALUES ('q1','orphan','pending','${now}'),('q2','a','resolved','${now}'),('q3','settled','cancelled','${now}'),('q4','oldsettled','expired','${now}')`);
  db.exec(`INSERT INTO orchestration_v2_projection_messages VALUES
    ('m1','a','assistant',0,'2026-01-01','{"text":"Stare?"}'),
    ('m2','a','assistant',0,'2026-01-02','{"text":"Nowe."}'),
    ('m3','orphan','assistant',0,'2026-01-02','{"other":1}')`);
  db.close();
  return { dir, path };
}

test('readThreads filters and maps', () => {
  const { path } = fixture();
  const byId = Object.fromEntries(readThreads(path).map((t) => [t.id, t]));
  assert.deepEqual(Object.keys(byId).sort(), ['a', 'orphan', 'settled']);
  assert.equal(byId.a.projectName, 'Projekt 1');
  assert.equal(byId.a.runStatus, 'completed');
  assert.equal(byId.a.pendingRequest, false);
  assert.equal(byId.a.lastAssistantText, 'Nowe.');
  assert.equal(byId.a.model, 'm1');
  assert.equal(byId.orphan.projectName, '(nieznany)');
  assert.equal(byId.orphan.pendingRequest, true);
  assert.equal(byId.orphan.lastAssistantText, null);
  assert.equal(byId.orphan.runStatus, null);
  assert.equal(byId.settled.settled, true);
  assert.equal(byId.settled.pendingRequest, false); // cancelled is not open
  assert.equal(byId.a.settled, false);
});

test('readT3Runtime reads origin and environment id', () => {
  const { dir } = fixture();
  writeFileSync(join(dir, 'server-runtime.json'), JSON.stringify({ origin: 'http://127.0.0.1:3773' }));
  writeFileSync(join(dir, 'environment-id'), 'env-1\n');
  assert.deepEqual(readT3Runtime(dir), { origin: 'http://127.0.0.1:3773', environmentId: 'env-1' });
});

test('readThreads waits for a locked database instead of failing', async () => {
  const { path } = fixture();
  const writer = new DatabaseSync(path);
  writer.exec('BEGIN EXCLUSIVE;');
  const released = new Promise((r) => setTimeout(() => { writer.exec('COMMIT'); r(); }, 300));
  const { Worker } = await import('node:worker_threads');
  const count = await new Promise((resolve, reject) => {
    const w = new Worker(`import('${new URL('../src/t3data.js', import.meta.url)}').then(m => require('node:worker_threads').parentPort.postMessage(m.readThreads(${JSON.stringify(path)}).length)).catch(e => require('node:worker_threads').parentPort.postMessage('ERR ' + e.message))`, { eval: true });
    w.once('message', resolve); w.once('error', reject);
  });
  await released;
  writer.close();
  assert.equal(count, 3);
});

// Shared with menubar/Tests (swift test): same DB script, same expected threads.
test('readThreads matches the shared fixture', () => {
  const dir = mkdtempSync(join(tmpdir(), 't3fx-'));
  const path = join(dir, 'statev2.sqlite');
  const db = new DatabaseSync(path);
  db.exec(readFileSync(new URL('./fixtures/t3-fixture.sql', import.meta.url), 'utf8'));
  db.close();
  const expected = JSON.parse(readFileSync(new URL('./fixtures/t3-fixture.expected.json', import.meta.url), 'utf8'));
  const got = readThreads(path, Date.parse(expected.now))
    .map(({ id, projectId, projectName, settled, snoozed, pendingRequest, runStatus, lastAssistantText, round }) =>
      ({ id, projectId, projectName, settled, snoozed, pendingRequest, runStatus, lastAssistantText, round }))
    .sort((x, y) => (x.id < y.id ? -1 : 1));
  assert.deepEqual(got, expected.threads);
});
