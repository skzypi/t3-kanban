-- The one query that reads T3's database. Run by src/t3data.js (Node) and by the menu bar app
-- (menubar/Sources/KanbanCore/T3Database.swift); both open the database read only.
-- A request is open only while T3 marks it 'pending' (the same value T3's own recovery index uses).
-- Real DBs hold only 'resolved' today; matching the one open value means unknown future terminal
-- statuses (cancelled, expired, ...) can never leave a card stuck in "answer".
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
  -- Changes with every new run and every new open request; a manual move is valid for one round.
  COALESCE((SELECT MAX(r.ordinal) FROM orchestration_v2_projection_runs r WHERE r.thread_id = t.thread_id), 0) || ':' ||
    COALESCE((SELECT q.runtime_request_id FROM orchestration_v2_projection_runtime_requests q
     WHERE q.thread_id = t.thread_id AND q.status = 'pending'
     ORDER BY q.created_at DESC, q.runtime_request_id LIMIT 1), '') AS round,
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
