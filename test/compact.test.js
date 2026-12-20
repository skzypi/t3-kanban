import { test } from 'node:test';
import assert from 'node:assert/strict';
import { COMPACT_ORDER, compactSections, projectOptions, resolveProject } from '../public/compact-model.js';

const columns = [
  { id: 'todo', label: 'To do' },
  { id: 'answer', label: 'To answer' },
  { id: 'progress', label: 'W toku' },
  { id: 'react', label: 'To react' },
  { id: 'done', label: 'Done' },
];
const card = (id, projectId, column, updatedAt, snoozed = false) => ({ id, projectId, projectName: projectId.toUpperCase(), title: id, column, updatedAt, snoozed });
const board = {
  columns,
  projects: [
    { id: 'a', name: 'Alpha', counts: { answer: 1, react: 1, progress: 0, todo: 0 } },
    { id: 'b', name: 'Beta', counts: { answer: 2, react: 0, progress: 1, todo: 1 } },
    { id: 'c', name: 'Gamma', counts: { answer: 0, react: 0, progress: 0, todo: 0 } },
  ],
  cards: [
    card('a1', 'a', 'answer', '2026-12-20T10:00:00Z'),
    card('a2', 'a', 'react', '2026-12-20T10:00:00Z'),
    card('a3', 'a', 'answer', '2026-12-20T09:00:00Z', true),
    card('b1', 'b', 'answer', '2026-12-20T08:00:00Z'),
    card('b2', 'b', 'answer', '2026-12-20T11:00:00Z'),
    card('b3', 'b', 'progress', '2026-12-20T11:00:00Z'),
    card('b4', 'b', 'todo', '2026-12-20T11:00:00Z'),
    card('c1', 'c', 'done', '2026-12-20T11:00:00Z'),
  ],
};

test('compactSections orders answer, react, progress, todo and drops done', () => {
  const s = compactSections(board, null);
  assert.deepEqual(COMPACT_ORDER, ['answer', 'react', 'progress', 'todo']);
  assert.deepEqual(s.map((x) => x.id), ['answer', 'react', 'progress', 'todo']);
  assert.deepEqual(s.map((x) => x.label), ['To answer', 'To react', 'W toku', 'To do']);
  assert.ok(!s.flatMap((x) => x.cards).some((c) => c.id === 'c1'));
});

test('compactSections hides snoozed and filters by project', () => {
  const s = compactSections(board, 'a');
  assert.deepEqual(s[0].cards.map((c) => c.id), ['a1']);
  assert.deepEqual(s[1].cards.map((c) => c.id), ['a2']);
  assert.equal(s[2].cards.length, 0);
});

test('compactSections sorts newest first', () => {
  const s = compactSections(board, null);
  assert.deepEqual(s[0].cards.map((c) => c.id), ['b2', 'a1', 'b1']);
});

test('projectOptions puts MAIN first with summed counts', () => {
  const o = projectOptions(board.projects);
  assert.deepEqual(o[0], { id: null, name: 'MAIN', answer: 3, react: 1 });
  assert.deepEqual(o.slice(1).map((p) => p.id), ['b', 'a']);
  assert.ok(!o.some((p) => p.id === 'c'));
});

test('resolveProject returns null for unknown id', () => {
  assert.equal(resolveProject(board.projects, 'gone'), null);
  assert.equal(resolveProject(board.projects, null), null);
  assert.equal(resolveProject(board.projects, 'b'), 'b');
});

test('projectOptions keeps the selected project even with no open cards', () => {
  const o = projectOptions(board.projects, 'c');
  assert.ok(o.some((p) => p.id === 'c'));
  assert.ok(!projectOptions(board.projects, 'b').some((p) => p.id === 'c'));
});
