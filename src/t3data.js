// Read-only access to T3 Code's local state. All knowledge of T3's schema lives here.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

const BUSY_TIMEOUT_MS = 2000;
const DONE_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;

// A request is open only while T3 marks it 'pending' (the same value T3's own recovery index uses).
// Real DBs hold only 'resolved' today; matching the one open value means unknown future terminal
// statuses (cancelled, expired, ...) can never leave a card stuck in "answer".
const SQL = `
SELECT
  t.thread_id AS id,
  t.project_id AS projectId,
  COALESCE(p.title, '(nieznany)') AS projectName,
  t.title AS title,
  t.updated_at AS updatedAt,
  json_extract(t.payload_json, '$.modelSelection.model') AS model,
  json_extract(t.payload_json, '$.settledAt') AS settledAt,
  json_extract(t.payload_json, '$.settledOverride') AS settledOverride,
  json_extract(t.payload_json, '$.snoozedUntil') AS snoozedUntil,
  (SELECT r.status FROM orchestration_v2_projection_runs r
     WHERE r.thread_id = t.thread_id ORDER BY r.ordinal DESC LIMIT 1) AS runStatus,
  EXISTS (SELECT 1 FROM orchestration_v2_projection_runtime_requests q
     WHERE q.thread_id = t.thread_id AND q.status = 'pending') AS pendingRequest,
  (SELECT CASE WHEN json_valid(m.payload_json) THEN json_extract(m.payload_json, '$.text') END
     FROM orchestration_v2_projection_messages m
     WHERE m.thread_id = t.thread_id AND m.role = 'assistant' AND m.streaming = 0
     ORDER BY m.created_at DESC LIMIT 1) AS lastAssistantText
FROM orchestration_v2_projection_threads t
LEFT JOIN projection_projects p ON p.project_id = t.project_id
WHERE t.deleted_at IS NULL
  AND t.archived_at IS NULL
  AND json_valid(t.payload_json)
  AND json_extract(t.payload_json, '$.lineage.relationshipToParent') IS NOT 'subagent'
`;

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
