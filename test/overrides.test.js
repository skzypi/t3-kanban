import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createOverrideStore } from '../src/overrides.js';

const tmp = () => join(mkdtempSync(join(tmpdir(), 'kanban-')), 'sub', 'overrides.json');

test('missing file gives empty object', () => {
  assert.deepEqual(createOverrideStore(tmp()).get(), {});
});
test('set persists across instances', () => {
  const f = tmp();
  createOverrideStore(f).set('t1', 'todo', 'react');
  assert.deepEqual(createOverrideStore(f).get(), { t1: { column: 'todo', autoColumnAtMove: 'react' } });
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
