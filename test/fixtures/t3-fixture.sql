-- Synthetic T3 database (only the columns src/threads.sql reads). Shared by npm test and swift test;
-- expected result in t3-fixture.expected.json, computed with "now" = 2026-06-01T00:00:00.000Z.
CREATE TABLE orchestration_v2_projection_threads (thread_id TEXT PRIMARY KEY, project_id TEXT, title TEXT, created_at TEXT, updated_at TEXT, archived_at TEXT, deleted_at TEXT, payload_json TEXT);
CREATE TABLE projection_projects (project_id TEXT PRIMARY KEY, title TEXT, deleted_at TEXT);
CREATE TABLE orchestration_v2_projection_runs (run_id TEXT PRIMARY KEY, thread_id TEXT, ordinal INTEGER, status TEXT);
CREATE TABLE orchestration_v2_projection_runtime_requests (runtime_request_id TEXT PRIMARY KEY, thread_id TEXT, status TEXT, created_at TEXT);
CREATE TABLE orchestration_v2_projection_messages (message_id TEXT PRIMARY KEY, thread_id TEXT, role TEXT, streaming INTEGER, created_at TEXT, payload_json TEXT);

INSERT INTO projection_projects VALUES ('p1', 'Projekt Zażółć', NULL), ('p2', 'Drugi', NULL);

INSERT INTO orchestration_v2_projection_threads VALUES
  ('a',          'p1',    'T a',   '2026-05-01', '2026-05-31', NULL, NULL, '{"lineage":{},"modelSelection":{"model":"m1"}}'),
  ('sub',        'p1',    'T sub', '2026-05-01', '2026-05-31', NULL, NULL, '{"lineage":{"relationshipToParent":"subagent"}}'),
  ('arch',       'p1',    'T ar',  '2026-05-01', '2026-05-31', '2026-05-20', NULL, '{"lineage":{}}'),
  ('del',        'p1',    'T del', '2026-05-01', '2026-05-31', NULL, '2026-05-20', '{"lineage":{}}'),
  ('badpayload', 'p1',    'T bad', '2026-05-01', '2026-05-31', NULL, NULL, 'not json'),
  ('orphan',     'mcp:x', 'T orp', '2026-05-01', '2026-05-31', NULL, NULL, '{"lineage":{}}'),
  ('settled',    'p1',    'T s',   '2026-05-01', '2026-05-31', NULL, NULL, '{"settledAt":"2026-05-30T10:00:00.000Z"}'),
  ('oldsettled', 'p1',    'T os',  '2026-05-01', '2026-05-31', NULL, NULL, '{"settledAt":"2026-01-01T00:00:00.000Z"}'),
  ('reopened',   'p2',    'T ro',  '2026-05-01', '2026-05-31', NULL, NULL, '{"settledAt":"2026-01-01T00:00:00.000Z","settledOverride":false}'),
  ('forced',     'p2',    'T fo',  '2026-05-01', '2026-05-31', NULL, NULL, '{"settledOverride":true}'),
  ('snoozed',    'p2',    'T sn',  '2026-05-01', '2026-05-31', NULL, NULL, '{"snoozedUntil":"2026-07-01T00:00:00Z"}'),
  ('woke',       'p2',    'T wo',  '2026-05-01', '2026-05-31', NULL, NULL, '{"snoozedUntil":"2026-05-01T00:00:00.000Z"}'),
  ('baddate',    'p2',    'T bd',  '2026-05-01', '2026-05-31', NULL, NULL, '{"settledAt":"garbage","snoozedUntil":"garbage"}'),
  ('pl',         'p2',    'T pl',  '2026-05-01', '2026-05-31', NULL, NULL, '{}');

INSERT INTO orchestration_v2_projection_runs VALUES
  ('r1', 'a', 1, 'running'), ('r2', 'a', 2, 'completed'),
  ('r3', 'snoozed', 1, 'completed'), ('r4', 'woke', 1, 'completed'),
  ('r5', 'pl', 1, 'failed'), ('r6', 'reopened', 1, 'running');

INSERT INTO orchestration_v2_projection_runtime_requests VALUES
  ('q1', 'orphan', 'pending', '2026-05-31'), ('q2', 'a', 'resolved', '2026-05-31'),
  ('q3', 'settled', 'cancelled', '2026-05-31');

INSERT INTO orchestration_v2_projection_messages VALUES
  ('m1', 'a', 'assistant', 0, '2026-05-30', '{"text":"Stare?"}'),
  ('m2', 'a', 'assistant', 0, '2026-05-31', '{"text":"Nowe."}'),
  ('m3', 'a', 'assistant', 1, '2026-05-31T12', '{"text":"Pisze?"}'),
  ('m4', 'a', 'user', 0, '2026-05-31T13', '{"text":"Pytanie?"}'),
  ('m5', 'orphan', 'assistant', 0, '2026-05-31', 'not json'),
  ('m6', 'snoozed', 'assistant', 0, '2026-05-31', '{"text":"Który?"}'),
  ('m7', 'woke', 'assistant', 0, '2026-05-31', '{"text":"Gotowe."}'),
  ('m8', 'pl', 'assistant', 0, '2026-05-31', '{"text":"Nie wyszło, potwierdź dostęp."}');
