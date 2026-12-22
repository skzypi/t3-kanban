import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { createOverrideStore } from '../src/overrides.js';

const tmp = () => join(mkdtempSync(join(tmpdir(), 'kanban-')), 'sub', 'overrides.json');

test('missing file gives empty object', () => {
  assert.deepEqual(createOverrideStore(tmp()).get(), {});
});
test('set persists across instances', () => {
  const f = tmp();
  createOverrideStore(f).set('t1', 'todo', 'react');
  const { t1 } = createOverrideStore(f).get();
  assert.equal(t1.column, 'todo');
  assert.equal(t1.autoColumnAtMove, 'react');
  assert.equal(typeof t1.at, 'number');
});
test('set stores the round of the move', () => {
  const f = tmp();
  createOverrideStore(f).set('t1', 'done', 'react', '3:');
  assert.equal(createOverrideStore(f).get().t1.round, '3:');
});
test('corrupt file gives empty object', () => {
  const f = tmp();
  createOverrideStore(f).set('t1', 'todo', 'react');
  writeFileSync(f, '{nope');
  assert.deepEqual(createOverrideStore(f).get(), {});
});
test('set to auto column removes override', () => {
  const f = tmp();
  const s = createOverrideStore(f);
  s.set('t1', 'todo', 'react');
  s.set('t1', 'react', 'react');
  assert.deepEqual(createOverrideStore(f).get(), {});
});
test('corrupt file is kept as a backup before starting fresh', () => {
  const f = tmp();
  const s = createOverrideStore(f);
  s.set('t1', 'todo', 'react');
  writeFileSync(f, '{nope');
  assert.deepEqual(s.get(), {});
  const backups = readdirSync(dirname(f)).filter((n) => n.startsWith('overrides.json.corrupt-'));
  assert.equal(backups.length, 1);
  assert.equal(readFileSync(join(dirname(f), backups[0]), 'utf8'), '{nope');
  s.set('t2', 'todo', 'react');
  assert.deepEqual(Object.keys(createOverrideStore(f).get()), ['t2']);
});
test('prune drops only old overrides of sessions that no longer exist', () => {
  const f = tmp();
  const s = createOverrideStore(f);
  const day = 24 * 60 * 60 * 1000;
  const now = Date.now();
  mkdirSync(dirname(f), { recursive: true });
  writeFileSync(f, JSON.stringify({
    liveOld: { column: 'todo', autoColumnAtMove: 'react', at: now - 400 * day },
    goneOld: { column: 'todo', autoColumnAtMove: 'react', at: now - 400 * day },
    goneRecent: { column: 'todo', autoColumnAtMove: 'react', at: now - 5 * day },
    goneLegacy: { column: 'todo', autoColumnAtMove: 'react' },
  }));
  s.prune(['liveOld'], now);
  const after = s.get();
  assert.deepEqual(Object.keys(after).sort(), ['goneLegacy', 'goneRecent', 'liveOld']);
  assert.equal(after.goneLegacy.at, now);
  s.prune([], now + 10 * day);
  assert.deepEqual(Object.keys(s.get()).sort(), ['goneLegacy', 'goneRecent']);
  s.prune([], now + 100 * day);
  assert.deepEqual(s.get(), {});
});
