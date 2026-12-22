// Board UI: renders /api/board, handles tabs, drag & drop overrides and polling.
// `?view=compact` renders the menu bar popover variant (no drag, no Done).
import { compactSections, projectOptions, resolveProject } from './compact-model.js';

const COMPACT = new URLSearchParams(location.search).get('view') === 'compact';
const PROJECT_KEY = 't3k.compactProject';
const POLL_MS = 5000;
const NOTICE_MS = 8000;
const COLORS = { todo: 'var(--todo)', answer: 'var(--answer)', progress: 'var(--progress)', react: 'var(--react)', done: 'var(--done)' };
const state = { board: null, project: null, showSnoozed: false, doneOpen: false, dragging: null };

const $ = (sel) => document.querySelector(sel);
const el = (tag, cls, text) => { const n = document.createElement(tag); if (cls) n.className = cls; if (text != null) n.textContent = text; return n; };

function ago(iso) {
  const s = Math.max(0, (Date.now() - Date.parse(iso)) / 1000);
  if (s < 60) return 'teraz';
  if (s < 3600) return `${Math.floor(s / 60)} min`;
  if (s < 86400) return `${Math.floor(s / 3600)} h`;
  return `${Math.floor(s / 86400)} d`;
}

function readHash() {
  const m = location.hash.match(/p=([^&]+)/);
  state.project = m ? decodeURIComponent(m[1]) : null;
}

function renderTabs() {
  const nav = $('#tabs');
  nav.replaceChildren();
  const projects = state.board.projects
    .filter((p) => p.counts.answer + p.counts.react + p.counts.progress + p.counts.todo > 0 || p.id === state.project)
    .sort((a, b) => (b.counts.answer * 100 + b.counts.react) - (a.counts.answer * 100 + a.counts.react) || a.name.localeCompare(b.name));
  const total = projects.reduce((acc, p) => ({ answer: acc.answer + p.counts.answer, react: acc.react + p.counts.react }), { answer: 0, react: 0 });
  const tab = (id, name, counts) => {
    const b = el('button', id === state.project ? 'active' : '', name);
    if (counts.answer) b.append(el('span', 'badge answer', counts.answer));
    if (counts.react) b.append(el('span', 'badge react', counts.react));
    b.onclick = () => { location.hash = id ? `p=${encodeURIComponent(id)}` : ''; };
    nav.append(b);
  };
  tab(null, 'MAIN', total);
  projects.forEach((p) => tab(p.id, p.name, p.counts));
}

function openThread(id) {
  const { origin, environmentId } = state.board.t3;
  window.open(`${origin}/${encodeURIComponent(environmentId)}/${encodeURIComponent(id)}`, '_blank');
}

function renderCard(c) {
  const card = el('div', `card${c.snoozed ? ' snoozed' : ''}`);
  card.style.setProperty('--c', COLORS[c.column]);
  card.draggable = !COMPACT;
  if (!COMPACT) card.title = 'Kliknij, aby otworzyć w T3. Przeciągnij, aby zmienić kolumnę.';
  card.append(el('div', 'title', c.title));
  const meta = el('div', 'meta');
  if (!state.project) meta.append(el('span', 'proj', c.projectName));
  meta.append(el('span', '', ago(c.updatedAt)));
  if (c.model && !COMPACT) meta.append(el('span', '', c.model.replace(/^claude-/, '')));
  if (c.problem) meta.append(el('span', `problem ${c.problem}`, c.problem === 'failed' ? 'błąd' : 'przerwana'));
  if (c.overridden) meta.append(el('span', 'manual', 'ręcznie'));
  if (c.snoozed) meta.append(el('span', '', 'odłożone'));
  card.append(meta);
  card.onclick = () => openThread(c.id);
  card.ondragstart = (e) => { state.dragging = c.id; card.classList.add('dragging'); e.dataTransfer.setData('text/plain', c.id); };
  card.ondragend = () => { state.dragging = null; card.classList.remove('dragging'); };
  return card;
}

async function moveCard(id, column) {
  const card = state.board.cards.find((c) => c.id === id);
  if (!card || card.column === column) return;
  card.column = column;
  card.overridden = column !== card.auto;
  render();
  try {
    const res = await fetch('/api/override', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ threadId: id, column }) });
    if (!res.ok) throw new Error((await res.json()).error);
  } catch (err) { showNotice(`Nie zapisano przeniesienia, karta wraca na miejsce (${err instanceof TypeError ? 'tablica śpi' : err.message}).`); }
  refresh();
}

function renderBoard() {
  const main = $('#board');
  main.replaceChildren();
  const cards = state.board.cards
    .filter((c) => !state.project || c.projectId === state.project)
    .filter((c) => state.showSnoozed || !c.snoozed)
    .sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt));
  for (const col of state.board.columns) {
    const items = cards.filter((c) => c.column === col.id);
    const section = el('section', `col ${col.id}${col.id === 'done' && !state.doneOpen ? ' collapsed' : ''}`);
    section.style.setProperty('--c', COLORS[col.id]);
    const h = el('h2');
    const label = el('span', '', col.label);
    if (col.id === 'done') { label.prepend(el('span', 'chev', '›')); h.onclick = () => { state.doneOpen = !state.doneOpen; render(); }; h.title = 'Kliknij, aby rozwinąć/zwinąć'; }
    h.append(label, el('span', 'n', items.length));
    const list = el('div', 'cards');
    if (!items.length) list.append(el('div', 'empty', '—'));
    items.forEach((c) => list.append(renderCard(c)));
    section.append(h, list);
    section.ondragover = (e) => { e.preventDefault(); section.classList.add('drop'); };
    section.ondragleave = () => section.classList.remove('drop');
    section.ondrop = (e) => { e.preventDefault(); section.classList.remove('drop'); moveCard(e.dataTransfer.getData('text/plain'), col.id); };
    main.append(section);
  }
}

function badges(node, answer, react) {
  if (answer) node.append(el('span', 'badge answer', answer));
  if (react) node.append(el('span', 'badge react', react));
}

function selectProject(id) {
  if (id) localStorage.setItem(PROJECT_KEY, id); else localStorage.removeItem(PROJECT_KEY);
  setPicker(false);
  render();
}

function setPicker(open) {
  state.pickerOpen = open;
  $('#picker').classList.toggle('open', open);
  $('#pickerList').hidden = !open;
  $('#pickerBtn').setAttribute('aria-expanded', String(open));
}

function renderPicker() {
  const options = projectOptions(state.board.projects, state.project);
  const current = options.find((p) => p.id === state.project) ?? options[0];
  const btn = $('#pickerBtn');
  btn.replaceChildren(el('span', 'name', current.name));
  badges(btn, current.answer, current.react);
  btn.append(el('span', 'chev', '›'));
  const list = $('#pickerList');
  const scroll = list.scrollTop;
  list.replaceChildren(...options.map((p) => {
    const item = el('button', `item${p.id === current.id ? ' active' : ''}`);
    item.type = 'button';
    item.setAttribute('role', 'option');
    item.append(el('span', 'name', p.name));
    badges(item, p.answer, p.react);
    item.onclick = () => selectProject(p.id);
    return item;
  }));
  list.scrollTop = scroll;
}

function renderCompact() {
  state.project = resolveProject(state.board.projects, localStorage.getItem(PROJECT_KEY));
  renderPicker();
  const main = $('#board');
  main.replaceChildren();
  for (const sec of compactSections(state.board, state.project)) {
    const section = el('section', `col ${sec.id}`);
    section.style.setProperty('--c', COLORS[sec.id]);
    const h = el('h2');
    h.append(el('span', '', sec.label), el('span', 'n', sec.cards.length));
    const list = el('div', 'cards');
    if (!sec.cards.length) list.append(el('div', 'empty', '—'));
    sec.cards.forEach((c) => list.append(renderCard(c)));
    section.append(h, list);
    main.append(section);
  }
}

function render() {
  if (!state.board) return;
  if (COMPACT) return renderCompact();
  renderTabs();
  renderBoard();
  const proj = state.board.projects.find((p) => p.id === state.project);
  document.title = proj ? `${proj.name} · T3 Kanban` : 'T3 Kanban';
}

function showBanner(msg) { const b = $('#banner'); b.textContent = msg; b.hidden = !msg; }

// A one-off message. Separate from the banner, which every refresh clears.
let noticeTimer;
function showNotice(msg) {
  const n = $('#notice');
  n.textContent = msg;
  n.hidden = false;
  clearTimeout(noticeTimer);
  noticeTimer = setTimeout(() => { n.hidden = true; }, NOTICE_MS);
}

async function refresh() {
  if (state.dragging || document.hidden) return;
  try {
    const res = await fetch('/api/board', { cache: 'no-store' });
    const data = await res.json();
    if (!res.ok) throw new Error(data.error || res.status);
    state.board = data;
    showBanner('');
    render();
  } catch (err) {
    // fetch throws TypeError when nothing listens: the app's server sleeps after 10 idle minutes.
    // This visible tab keeps polling, so the board comes back by itself once the server runs again.
    showBanner(err instanceof TypeError
      ? 'Tablica śpi (serwer wyłącza się po 10 min bez otwartej tablicy). Kliknij ikonę T3 Kanban w pasku menu, a strona odświeży się sama.'
      : `Nie mogę odczytać danych T3 (${err.message}). Pokazuję ostatni stan.`);
  }
}

if (COMPACT) {
  document.body.classList.add('compact');
  $('#pickerBtn').onclick = (e) => { e.stopPropagation(); setPicker(!state.pickerOpen); };
  document.addEventListener('click', (e) => { if (state.pickerOpen && !$('#picker').contains(e.target)) setPicker(false); });
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') setPicker(false); });
}
$('#showSnoozed').onchange = (e) => { state.showSnoozed = e.target.checked; render(); };
window.onhashchange = () => { readHash(); render(); };
readHash();
refresh();
setInterval(refresh, POLL_MS);
// Hidden tab: polling pauses (see refresh); catch up as soon as it is visible again.
document.addEventListener('visibilitychange', () => { if (!document.hidden) refresh(); });
