// Pure column logic: decides which kanban column a T3 session belongs to.
// Statuses and phrases live in column-rules.json, shared with the menu bar app (Swift).
import { readFileSync } from 'node:fs';

const RULES = JSON.parse(readFileSync(new URL('./column-rules.json', import.meta.url), 'utf8'));
const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

export const COLUMNS = [
  { id: 'todo', label: 'Do zrobienia' },
  { id: 'answer', label: 'Do odpowiedzi' },
  { id: 'progress', label: 'W toku' },
  { id: 'react', label: 'Do reakcji' },
  { id: 'done', label: 'Gotowe' },
];

const ACTIVE = new Set(RULES.activeRunStatuses);
const FINISHED = new Set(RULES.finishedRunStatuses);

// Does the end of the agent's last message ask the user for something? Any match counts:
// askWords as whole words anywhere, askClauseStart only where an order can start ("Pick one", "please confirm",
// not "I can confirm"), askPatterns as they are. The Swift port builds the same expressions.
const NOT_IN_WORD = ['(?<![\\p{L}\\p{N}_])', '(?![\\p{L}\\p{N}_])'];
const CLAUSE_START = '(?:^[\\s>*_#\\-\\d.)`"„“]*|[.!?:;,…–—)][\\s*_`"„“]+|(?<![\\p{L}\\p{N}_])(?:please|then) [*_`]*)';
const alt = (words) => words.map(escape).join('|');
const ASKS = [
  `${NOT_IN_WORD[0]}(?:${alt(RULES.askWords)})${NOT_IN_WORD[1]}`,
  `${CLAUSE_START}(?:${alt(RULES.askClauseStart)})${NOT_IN_WORD[1]}`,
  ...RULES.askPatterns,
].map((source) => new RegExp(source, 'imu'));

// Links and code blocks are not prose: their "?" and words must not count, nor use up the tail.
const NOT_PROSE = [[/```[\s\S]*?```/g, ''], [/\]\([^)\n]{0,2000}\)/g, ']'], [/https?:\/\/\S*[^\s?.,;:!)]/g, '']];

export function asksForReply(text) {
  if (typeof text !== 'string') return false;
  const prose = NOT_PROSE.reduce((s, [re, to]) => s.replace(re, to), text);
  const tail = prose.slice(-RULES.tailChars);
  return ASKS.some((re) => re.test(tail));
}

export function autoColumn({ settled, pendingRequest, runStatus, lastAssistantText }) {
  if (settled) return 'done';
  if (pendingRequest) return 'answer';
  if (ACTIVE.has(runStatus)) return 'progress';
  if (FINISHED.has(runStatus)) return asksForReply(lastAssistantText) ? 'answer' : 'react';
  return 'todo';
}

// How the last run ended, when it did not succeed: 'failed', 'interrupted' (also cancelled) or null.
export function runProblem({ settled, runStatus }) {
  if (settled) return null;
  if (runStatus === 'failed') return 'failed';
  return runStatus === 'interrupted' || runStatus === 'cancelled' ? 'interrupted' : null;
}

// A manual move lasts for one round of the session: until the automatic column changes, or a new run
// or a new T3 request starts. Moves saved by older versions have no round and follow the column only.
export function applyOverride(auto, ov, round) {
  const valid = ov && ov.autoColumnAtMove === auto && (ov.round === undefined || ov.round === round);
  if (valid && COLUMNS.some((c) => c.id === ov.column)) return { column: ov.column, overridden: ov.column !== auto };
  return { column: auto, overridden: false };
}
