import { test } from 'node:test';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { autoColumn, applyOverride, runProblem } from '../src/columns.js';

const base = { settled: false, pendingRequest: false, runStatus: null, lastAssistantText: null };

test('settled wins over everything', () => {
  assert.equal(autoColumn({ ...base, settled: true, runStatus: 'running' }), 'done');
});
test('pending request -> answer', () => {
  assert.equal(autoColumn({ ...base, pendingRequest: true, runStatus: 'running' }), 'answer');
});
test('running -> progress', () => {
  assert.equal(autoColumn({ ...base, runStatus: 'running' }), 'progress');
});
test('completed with question -> answer', () => {
  assert.equal(autoColumn({ ...base, runStatus: 'completed', lastAssistantText: 'Który wariant wybierasz?**' }), 'answer');
});
test('completed without question -> react', () => {
  assert.equal(autoColumn({ ...base, runStatus: 'completed', lastAssistantText: 'Gotowe.' }), 'react');
});
test('failed -> react', () => {
  assert.equal(autoColumn({ ...base, runStatus: 'failed' }), 'react');
});
test('no run -> todo', () => {
  assert.equal(autoColumn(base), 'todo');
});
test('completed with null text -> react', () => {
  assert.equal(autoColumn({ ...base, runStatus: 'completed' }), 'react');
});
test('question at the end, markdown around it', async () => {
  const { asksForReply } = await import('../src/columns.js');
  assert.equal(asksForReply('Co dalej? `'), true);
  assert.equal(asksForReply('(czy tak?)\n'), true);
  assert.equal(asksForReply('Nie.'), false);
  assert.equal(asksForReply(null), false);
});
test('runProblem: only finished runs that did not succeed', () => {
  const p = (runStatus, extra) => runProblem({ ...base, runStatus, ...extra });
  assert.equal(p('failed'), 'failed');
  assert.equal(p('interrupted'), 'interrupted');
  assert.equal(p('cancelled'), 'interrupted');
  for (const s of ['completed', 'rolled_back', 'running', null]) assert.equal(p(s), null, String(s));
  assert.equal(p('failed', { settled: true }), null);
});
test('override holds while auto column unchanged', () => {
  assert.deepEqual(applyOverride('react', { column: 'todo', autoColumnAtMove: 'react' }), { column: 'todo', overridden: true });
});
test('override drops when auto column changed', () => {
  assert.deepEqual(applyOverride('answer', { column: 'todo', autoColumnAtMove: 'react' }), { column: 'answer', overridden: false });
});
test('no override -> auto', () => {
  assert.deepEqual(applyOverride('react', undefined), { column: 'react', overridden: false });
});

test('call to action near the end -> answer', () => {
  const run = (text) => autoColumn({ ...base, runStatus: 'completed', lastAssistantText: text });
  assert.equal(run('Opcje A i B.\nOdpisz np. `DBL: A, FN098` albo `DBL: B`.'), 'answer');
  assert.equal(run('Lista.\n- **c)** Niczego nie ruszam.\nNapisz „gotowe”, gdy skończysz.'), 'answer');
  assert.equal(run('Czy robimy push?\n\nPełna strona: [link](/x.html)'), 'answer');
  assert.equal(run('Zrobione, testy przechodzą. Commit abc123.'), 'react');
});

test('english call-to-action -> answer', async () => {
  const { asksForReply } = await import('../src/columns.js');
  for (const t of ['Let me know which one you prefer.', 'Please confirm the plan.', 'Reply with A or B.', 'Pick one of the options below.']) {
    assert.equal(asksForReply(t), true, t);
  }
  assert.equal(asksForReply('Done. All tests pass.'), false);
  assert.equal(asksForReply('I replaced the picker.'), false);
});

// Shared with menubar/Tests (swift test): both implementations must give the same answers.
const cases = JSON.parse(readFileSync(new URL('./fixtures/columns-cases.json', import.meta.url), 'utf8'));
const caseText = (input) => input.textParts ? input.textParts.map(([unit, n]) => unit.repeat(n)).join('') : input.text;

test('shared fixture: autoColumn', () => {
  for (const c of cases.autoColumn) {
    const { settled, pendingRequest, runStatus } = c.input;
    assert.equal(autoColumn({ settled, pendingRequest, runStatus, lastAssistantText: caseText(c.input) }), c.expected, c.name);
  }
});
test('shared fixture: applyOverride', () => {
  for (const c of cases.applyOverride) assert.equal(applyOverride(c.auto, c.override, c.round).column, c.expected, c.name);
});
