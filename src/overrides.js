// Persists manual column overrides for sessions in a small JSON file.
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

export function createOverrideStore(filePath) {
  const read = () => {
    let text;
    try {
      text = readFileSync(filePath, 'utf8');
    } catch {
      return {}; // missing or unreadable: nothing to preserve
    }
    try {
      const data = JSON.parse(text);
      if (data && typeof data === 'object' && !Array.isArray(data)) return data;
    } catch { /* fall through to backup */ }
    // Corrupt: keep a copy so the next write does not destroy the user's data.
    try { renameSync(filePath, `${filePath}.corrupt-${Date.now()}`); } catch { /* best effort */ }
    return {};
  };
  const write = (data) => {
    mkdirSync(dirname(filePath), { recursive: true });
    const tmp = `${filePath}.tmp`;
    writeFileSync(tmp, JSON.stringify(data, null, 2));
    renameSync(tmp, filePath);
  };
  return {
    get: read,
    set(threadId, column, autoColumnAtMove, round) {
      if (column === autoColumnAtMove) return this.remove(threadId);
      const data = read();
      data[threadId] = { column, autoColumnAtMove, round, at: Date.now() };
      write(data);
    },
    // Drops overrides of sessions that are NOT in liveIds AND were last set more than maxAgeMs ago.
    // A live session's override is never dropped. The age guard matters because the live list omits
    // archived and long-settled sessions, which may come back; entries without a timestamp (older
    // versions) are stamped now and become eligible only after maxAgeMs.
    prune(liveIds, now = Date.now(), maxAgeMs = 90 * 24 * 60 * 60 * 1000) {
      const live = new Set(liveIds);
      const data = read();
      let changed = false;
      for (const [id, entry] of Object.entries(data)) {
        if (live.has(id)) continue;
        if (!entry || typeof entry !== 'object' || typeof entry.at !== 'number') {
          if (entry && typeof entry === 'object') { entry.at = now; } else { delete data[id]; }
          changed = true;
        } else if (now - entry.at > maxAgeMs) {
          delete data[id];
          changed = true;
        }
      }
      if (changed) write(data);
    },
    remove(threadId) {
      const data = read();
      if (!(threadId in data)) return;
      delete data[threadId];
      write(data);
    },
  };
}
