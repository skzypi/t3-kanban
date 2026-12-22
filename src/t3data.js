// Read-only access to T3 Code's local state. Knowledge of T3's schema lives here and in threads.sql.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

const BUSY_TIMEOUT_MS = 2000;
const DONE_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;

// The query lives in threads.sql, shared with the menu bar app (Swift).
const SQL = readFileSync(new URL('./threads.sql', import.meta.url), 'utf8');

export function readThreads(dbPath, now = Date.now()) {
  const db = new DatabaseSync(dbPath, { readOnly: true });
  try {
    db.exec(`PRAGMA busy_timeout = ${BUSY_TIMEOUT_MS}`);
    return db.prepare(SQL).all().flatMap((row) => {
      const settled = row.settledOverride === 1 || (row.settledOverride !== 0 && row.settledAt != null);
      if (settled && row.settledAt && now - Date.parse(row.settledAt) > DONE_WINDOW_MS) return [];
      return [{
        id: row.id,
        projectId: row.projectId,
        projectName: row.projectName,
        title: row.title,
        updatedAt: row.updatedAt,
        model: row.model ?? null,
        settled,
        snoozed: row.snoozedUntil != null && Date.parse(row.snoozedUntil) > now,
        pendingRequest: row.pendingRequest === 1,
        runStatus: row.runStatus ?? null,
        round: row.round,
        lastAssistantText: typeof row.lastAssistantText === 'string' ? row.lastAssistantText : null,
      }];
    });
  } finally {
    db.close();
  }
}

export function readT3Runtime(userdataDir) {
  const runtime = JSON.parse(readFileSync(join(userdataDir, 'server-runtime.json'), 'utf8'));
  const environmentId = readFileSync(join(userdataDir, 'environment-id'), 'utf8').trim();
  return { origin: runtime.origin, environmentId };
}
