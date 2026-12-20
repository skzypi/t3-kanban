// Persists manual column overrides for sessions in a small JSON file.
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

export function createOverrideStore(filePath) {
  const read = () => {
    try {
      const data = JSON.parse(readFileSync(filePath, 'utf8'));
      return data && typeof data === 'object' && !Array.isArray(data) ? data : {};
    } catch {
      return {};
    }
  };
  const write = (data) => {
    mkdirSync(dirname(filePath), { recursive: true });
    const tmp = `${filePath}.tmp`;
    writeFileSync(tmp, JSON.stringify(data, null, 2));
    renameSync(tmp, filePath);
  };
  return {
    get: read,
    set(threadId, column, autoColumnAtMove) {
      if (column === autoColumnAtMove) return this.remove(threadId);
      const data = read();
      data[threadId] = { column, autoColumnAtMove };
      write(data);
    },
    remove(threadId) {
      const data = read();
      if (!(threadId in data)) return;
      delete data[threadId];
      write(data);
    },
  };
}
