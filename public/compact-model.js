// Pure data shaping for the board: popover sections, project list, search. No DOM here.
export const COMPACT_ORDER = ['answer', 'react', 'progress', 'todo'];

const byNewest = (a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt);
const weight = (c) => c.answer * 100 + c.react;

export function compactSections(board, projectId) {
  const cards = board.cards
    .filter((c) => !projectId || c.projectId === projectId)
    .filter((c) => !c.snoozed)
    .sort(byNewest);
  return COMPACT_ORDER.map((id) => ({
    id,
    label: board.columns.find((c) => c.id === id)?.label ?? id,
    cards: cards.filter((c) => c.column === id),
  }));
}

export function projectOptions(projects, selectedId = null) {
  const total = projects.reduce((acc, p) => ({ answer: acc.answer + p.counts.answer, react: acc.react + p.counts.react }), { answer: 0, react: 0 });
  const listed = projects
    .filter((p) => p.counts.answer + p.counts.react + p.counts.progress + p.counts.todo > 0 || p.id === selectedId)
    .map((p) => ({ id: p.id, name: p.name, answer: p.counts.answer, react: p.counts.react }))
    .sort((a, b) => weight(b) - weight(a) || a.name.localeCompare(b.name));
  return [{ id: null, name: 'Wszystkie projekty', ...total }, ...listed];
}

export function resolveProject(projects, savedId) {
  return savedId && projects.some((p) => p.id === savedId) ? savedId : null;
}

/** Project id from `#p=<id>`; null when missing or malformed. */
export function projectFromHash(hash) {
  const m = hash.match(/p=([^&]+)/);
  try { return m ? decodeURIComponent(m[1]) : null; } catch { return null; }
}

const plain = (s) => s.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replaceAll('ł', 'l');

/** Every word of the query appears in the card's title or project; case and accents do not matter. */
export function matchesSearch(card, query) {
  const text = plain(`${card.title} ${card.projectName}`);
  return plain(query).split(/\s+/).every((word) => text.includes(word));
}
