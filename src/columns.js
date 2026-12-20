// Pure column logic: decides which kanban column a T3 session belongs to.
// Statuses and phrases live in column-rules.json, shared with the menu bar app (Swift).
import { readFileSync } from 'node:fs';

const RULES = JSON.parse(readFileSync(new URL('./column-rules.json', import.meta.url), 'utf8'));
const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

export const COLUMNS = [
  { id: 'todo', label: 'To do' },
  { id: 'answer', label: 'To answer' },
  { id: 'progress', label: 'W toku' },
  { id: 'react', label: 'To react' },
  { id: 'done', label: 'Done' },
];

const ACTIVE = new Set(RULES.activeRunStatuses);
const FINISHED = new Set(RULES.finishedRunStatuses);

export function endsWithQuestion(text) {
  if (typeof text !== 'string') return false;
  const trimmed = text.replace(/[\s*_`)\]"'”»]+$/u, '');
  return trimmed.endsWith('?');
}

// Call-to-action phrases agents use when they wait for the user's reply (Polish, English).
// Note: JS \b is ASCII-only, so "żpotwierdź" matches; the Swift port reproduces this on purpose.
const CALL_TO_ACTION = new RegExp(`\\b(?:${RULES.replyPhrasesPl.map(escape).join('|')})|\\?`, 'iu');
const CALL_TO_ACTION_EN = new RegExp(`\\b(?:${RULES.replyPhrasesEn.map(escape).join('|')})\\b`, 'i');
const TAIL_CHARS = RULES.tailChars;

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
