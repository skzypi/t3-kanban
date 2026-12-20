// Pure column logic: decides which kanban column a T3 session belongs to.

export const COLUMNS = [
  { id: 'todo', label: 'To do' },
  { id: 'answer', label: 'To answer' },
  { id: 'progress', label: 'W toku' },
  { id: 'react', label: 'To react' },
  { id: 'done', label: 'Done' },
];

const ACTIVE = new Set(['queued', 'preparing', 'starting', 'running', 'waiting']);
const FINISHED = new Set(['completed', 'failed', 'interrupted', 'cancelled', 'rolled_back']);

export function endsWithQuestion(text) {
  if (typeof text !== 'string') return false;
  const trimmed = text.replace(/[\s*_`)\]"'”»]+$/u, '');
  return trimmed.endsWith('?');
}

// Call-to-action phrases agents use when they wait for the user's reply (Polish, English).
const CALL_TO_ACTION = /\b(odpisz|napisz|wpisz|odpowiedz|wybierz|zdecyduj|potwierdź|daj znać|wklej|zatwierdź)|\?/iu;
const CALL_TO_ACTION_EN = /\b(reply|let me know|confirm|pick|choose|decide|approve|paste|which one|which option)\b/i;
const TAIL_CHARS = 400;

export function asksForReply(text) {
  if (typeof text !== 'string') return false;
  const tail = text.slice(-TAIL_CHARS);
  return endsWithQuestion(text) || CALL_TO_ACTION.test(tail) || CALL_TO_ACTION_EN.test(tail);
}

export function autoColumn({ settled, pendingRequest, runStatus, lastAssistantText }) {
  if (settled) return 'done';
  if (pendingRequest) return 'answer';
  if (ACTIVE.has(runStatus)) return 'progress';
  if (FINISHED.has(runStatus)) return asksForReply(lastAssistantText) ? 'answer' : 'react';
  return 'todo';
}

export function applyOverride(auto, ov) {
  if (ov && ov.autoColumnAtMove === auto && COLUMNS.some((c) => c.id === ov.column)) {
    return { column: ov.column, overridden: ov.column !== auto };
  }
  return { column: auto, overridden: false };
}
