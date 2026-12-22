// Board UI: renders /api/board, handles the project picker, search, drag & drop overrides and polling.
// `?view=compact` renders the menu bar popover variant (no drag, no Done, collapsible sections).
import { COMPACT_ORDER, compactSections, matchesSearch, projectFromHash, projectOptions, resolveProject } from './compact-model.js';

const COMPACT = new URLSearchParams(location.search).get('view') === 'compact';
const PROJECT_KEY = 't3k.compactProject';
const SNOOZED_KEY = 't3k.showSnoozed';
const CLOSED_KEY = 't3k.compactClosed';
const POLL_MS = 5000;
const NOTICE_MS = 8000;
const PROBLEMS = { failed: 'błąd', interrupted: 'przerwana' };
const HINT = 'Kliknij, aby otworzyć w T3. Przeciągnij (albo Shift + ← →), aby zmienić kolumnę.\nPrzeniesienie do „Gotowe” nie zamyka sesji w T3.';
const state = {
  board: null, project: null, query: '', dragging: null, doneOpen: false, pickerOpen: false,
  showSnoozed: localStorage.getItem(SNOOZED_KEY) === '1',
  closed: new Set((localStorage.getItem(CLOSED_KEY) ?? '').split(',').filter(Boolean)),
};

const $ = (sel) => document.querySelector(sel);
const el = (tag, cls, text) => { const n = document.createElement(tag); if (cls) n.className = cls; if (text != null) n.textContent = text; return n; };
const button = (cls, text) => { const b = el('button', cls, text); b.type = 'button'; return b; };

function ago(iso) {
  const s = Math.max(0, (Date.now() - Date.parse(iso)) / 1000);
  if (s < 60) return 'teraz';
  if (s < 3600) return `${Math.floor(s / 60)} min`;
  if (s < 86400) return `${Math.floor(s / 3600)} h`;
  return `${Math.floor(s / 86400)} d`;
}

// ---- Rendering that keeps existing nodes: a refresh must not steal focus or swallow a click.

/** Makes `parent` hold exactly `nodes`, in order, touching only what differs. */
function place(parent, nodes) {
  nodes.forEach((n, i) => { if (parent.children[i] !== n) parent.insertBefore(n, parent.children[i] ?? null); });
  while (parent.children.length > nodes.length) parent.lastElementChild.remove();
}

const cardNodes = new Map(); // session id -> { key, node }
const sectionNodes = new Map(); // column id -> section

function threadURL(id) {
  const { origin, environmentId } = state.board.t3;
  return `${origin}/${encodeURIComponent(environmentId)}/${encodeURIComponent(id)}`;
}

function cardNode(c) {
  const url = threadURL(c.id);
  const key = JSON.stringify([c.title, c.projectName, ago(c.updatedAt), c.model, c.column, c.overridden, c.problem, c.snoozed, state.project, url]);
  const known = cardNodes.get(c.id);
  if (known?.key === key) return known.node;
  const node = known?.node ?? el('div');
  node.className = `card${c.snoozed ? ' snoozed' : ''}`;
  node.dataset.id = c.id;
  node.draggable = !COMPACT;
  const link = el('a', 'title', c.title);
  link.href = url;
  link.target = '_blank';
  link.rel = 'noopener';
  link.draggable = false;
  if (!COMPACT) link.title = HINT;
  const meta = el('div', 'meta');
  if (!state.project) meta.append(el('span', 'proj', c.projectName));
  meta.append(el('span', '', ago(c.updatedAt)));
  if (c.model && !COMPACT) meta.append(el('span', '', c.model.replace(/^claude-/, '')));
  if (PROBLEMS[c.problem]) meta.append(el('span', `problem ${c.problem}`, PROBLEMS[c.problem]));
  if (c.snoozed) meta.append(el('span', '', 'odłożone'));
  if (c.overridden) {
    const undo = button('undo', 'cofnij');
    undo.title = 'Karta wraca tam, gdzie wynika ze stanu sesji w T3';
    undo.onclick = () => moveCard(c.id, c.auto);
    const manual = el('span', 'manual', 'ręcznie');
    manual.append(undo);
    meta.append(manual);
  }
  node.replaceChildren(link, meta);
  node.ondragstart = (e) => { state.dragging = c.id; node.classList.add('dragging'); e.dataTransfer.setData('text/plain', c.id); };
  node.ondragend = () => { state.dragging = null; node.classList.remove('dragging'); };
  link.onkeydown = (e) => {
    const step = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
    if (COMPACT || !e.shiftKey || !step) return;
    e.preventDefault();
    const ids = state.board.columns.map((col) => col.id);
    const next = ids[ids.indexOf(c.column) + step];
    if (next === 'done') state.doneOpen = true;
    if (next) moveCard(c.id, next);
  };
  cardNodes.set(c.id, { key, node });
  return node;
}

function sectionNode(id, label, { open, onToggle }) {
  let s = sectionNodes.get(id);
  if (!s) {
    s = el('section', `col ${id}`);
    s.style.setProperty('--c', `var(--${id})`);
    const h = el('h2');
    if (onToggle) {
      const b = button('head');
      b.append(el('span', 'chev', '›'), el('span', 'label'), el('span', 'n'));
      b.onclick = onToggle;
      h.append(b);
    } else h.append(el('span', 'label'), el('span', 'n'));
    s.append(h, el('div', 'cards'));
    if (!COMPACT) {
      s.ondragover = (e) => { e.preventDefault(); s.classList.add('drop'); };
      s.ondragleave = () => s.classList.remove('drop');
      s.ondrop = (e) => { e.preventDefault(); s.classList.remove('drop'); moveCard(e.dataTransfer.getData('text/plain'), id); };
    }
    sectionNodes.set(id, s);
  }
  s.querySelector('.label').textContent = label;
  s.classList.toggle('collapsed', !open);
  s.querySelector('.head')?.setAttribute('aria-expanded', String(open));
  return s;
}

function fill(section, cards) {
  section.querySelector('.n').textContent = cards.length;
  place(section.querySelector('.cards'), cards.length ? cards.map(cardNode) : [el('div', 'empty', state.query ? 'nic nie pasuje' : '—')]);
}

/** Runs `draw`, then gives focus back if moving or rebuilding a card took it away. */
function keepingFocus(draw) {
  const before = document.activeElement;
  const cardId = before?.closest('.card')?.dataset.id;
  draw();
  if (before && before !== document.activeElement) {
    const target = before.isConnected ? before : cardNodes.get(cardId)?.node.querySelector('.title');
    target?.focus({ preventScroll: true });
  }
  const live = new Set(state.board.cards.map((c) => c.id));
  for (const id of cardNodes.keys()) if (!live.has(id)) cardNodes.delete(id);
}

function renderBoard() {
  const cards = state.board.cards
    .filter((c) => !state.project || c.projectId === state.project)
    .filter((c) => state.showSnoozed || !c.snoozed)
    .filter((c) => matchesSearch(c, state.query))
    .sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt));
  place($('#board'), state.board.columns.map((col) => {
    const done = col.id === 'done';
    const section = sectionNode(col.id, col.label, {
      open: !done || state.doneOpen,
      onToggle: done ? () => { state.doneOpen = !state.doneOpen; render(); } : null,
    });
    fill(section, cards.filter((c) => c.column === col.id));
    return section;
  }));
  renderJump(COMPACT_ORDER.map((id) => ({ id, label: state.board.columns.find((c) => c.id === id).label, cards: cards.filter((c) => c.column === id) })));
}

function renderCompact() {
  const sections = compactSections(state.board, state.project);
  place($('#board'), sections.map((sec) => {
    const section = sectionNode(sec.id, sec.label, { open: !state.closed.has(sec.id), onToggle: () => setClosed(sec.id, !state.closed.has(sec.id)) });
    fill(section, sec.cards);
    return section;
  }));
  renderJump(sections);
}

/** Counters that jump to their section (popover and phone width). */
function renderJump(sections) {
  const nav = $('#jump');
  if (!nav.children.length) {
    for (const sec of sections) {
      const b = button('');
      b.style.setProperty('--c', `var(--${sec.id})`);
      b.append(el('span', 'n'), el('span', 'label', sec.label));
      b.onclick = () => {
        if (state.closed.has(sec.id)) setClosed(sec.id, false);
        scrollTo(0, scrollY + sectionNodes.get(sec.id).getBoundingClientRect().top - $('header').offsetHeight);
      };
      nav.append(b);
    }
  }
  sections.forEach((sec, i) => {
    nav.children[i].querySelector('.n').textContent = sec.cards.length;
    nav.children[i].disabled = !sec.cards.length;
  });
}

function setClosed(id, closed) {
  if (closed) state.closed.add(id); else state.closed.delete(id);
  localStorage.setItem(CLOSED_KEY, [...state.closed].join(','));
  render();
}

// ---- Project picker

function badges(node, answer, react) {
  if (answer) node.append(el('span', 'badge answer', answer));
  if (react) node.append(el('span', 'badge react', react));
}

function selectProject(id) {
  if (COMPACT) { if (id) localStorage.setItem(PROJECT_KEY, id); else localStorage.removeItem(PROJECT_KEY); }
  else location.hash = id ? `p=${encodeURIComponent(id)}` : '';
  setPicker(false);
  $('#pickerBtn').focus();
  render();
}

function setPicker(open) {
  state.pickerOpen = open;
  $('#picker').classList.toggle('open', open);
  $('#pickerList').hidden = !open;
  $('#pickerBtn').setAttribute('aria-expanded', String(open));
  if (open) $('#pickerList .active')?.focus();
}

let pickerKey;
function renderPicker() {
  const options = projectOptions(state.board.projects, state.project);
  const key = JSON.stringify([options, state.project]);
  if (key === pickerKey) return;
  pickerKey = key;
  const current = options.find((p) => p.id === state.project) ?? options[0];
  const btn = $('#pickerBtn');
  btn.replaceChildren(el('span', 'name', current.name));
  badges(btn, current.answer, current.react);
  btn.append(el('span', 'chev', '›'));
  btn.setAttribute('aria-label', `Projekt: ${current.name}`);
  const list = $('#pickerList');
  const scroll = list.scrollTop;
  const focused = [...list.children].indexOf(document.activeElement);
  list.replaceChildren(...options.map((p) => {
    const item = button(`item${p.id === current.id ? ' active' : ''}`);
    item.setAttribute('role', 'option');
    item.setAttribute('aria-selected', String(p.id === current.id));
    item.append(el('span', 'name', p.name));
    badges(item, p.answer, p.react);
    item.onclick = () => selectProject(p.id);
    return item;
  }));
  list.scrollTop = scroll;
  list.children[focused]?.focus();
}

// ---- State

function render() {
  if (!state.board) return;
  // A link to a project that no longer has sessions shows all projects instead of an empty board.
  state.project = resolveProject(state.board.projects, COMPACT ? localStorage.getItem(PROJECT_KEY) : projectFromHash(location.hash));
  renderPicker();
  keepingFocus(COMPACT ? renderCompact : renderBoard);
  const proj = state.board.projects.find((p) => p.id === state.project);
  document.title = proj ? `${proj.name} · T3 Kanban` : 'T3 Kanban';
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
    // fetch throws TypeError when nothing listens: the app's server sleeps when no board is used.
    // This visible tab keeps polling, so the board comes back by itself once the server runs again.
    showBanner(err instanceof TypeError
      ? 'Tablica śpi (serwer wyłącza się, gdy nikt jej nie używa). Kliknij ikonę T3 Kanban w pasku menu, a strona odświeży się sama.'
      : `Nie mogę odczytać danych T3 (${err.message}). Pokazuję ostatni stan.`);
  }
}

if (COMPACT) document.body.classList.add('compact');
$('#pickerBtn').onclick = () => setPicker(!state.pickerOpen);
document.addEventListener('click', (e) => { if (state.pickerOpen && !$('#picker').contains(e.target)) setPicker(false); });
document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && state.pickerOpen) { setPicker(false); $('#pickerBtn').focus(); return; }
  if (state.pickerOpen && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) {
    const items = [...$('#pickerList').children];
    const i = items.indexOf(document.activeElement) + (e.key === 'ArrowDown' ? 1 : -1);
    e.preventDefault();
    items[Math.max(0, Math.min(items.length - 1, i))].focus();
    return;
  }
  if (e.key === '/' && !COMPACT && document.activeElement !== $('#search')) { e.preventDefault(); $('#search').focus(); }
});
$('#search').oninput = (e) => { state.query = e.target.value; render(); };
$('#search').onkeydown = (e) => { if (e.key === 'Escape') { e.target.value = ''; state.query = ''; render(); } };
$('#showSnoozed').checked = state.showSnoozed;
$('#showSnoozed').onchange = (e) => { state.showSnoozed = e.target.checked; localStorage.setItem(SNOOZED_KEY, state.showSnoozed ? '1' : '0'); render(); };
window.onhashchange = render;
refresh();
setInterval(refresh, POLL_MS);
// Hidden tab: polling pauses (see refresh); catch up as soon as it is visible again.
document.addEventListener('visibilitychange', () => { if (!document.hidden) refresh(); });
