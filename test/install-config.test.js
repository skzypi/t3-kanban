// TASK-2002: the installer must write valid JSON even when paths contain " or \.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const script = fs.readFileSync(path.join(__dirname, '..', 'menubar', 'install.sh'), 'utf8');
const fn = script.match(/# BEGIN write_config\n([\s\S]*?)# END write_config/);

test('write_config is present in menubar/install.sh', () => {
  assert.ok(fn, 'write_config block not found');
});

// Runs write_config FILE REPO NODE; `existing` (string) is written to FILE first, null = no file.
function run(repo, existing) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 't3k-cfg-'));
  try {
    const cfg = path.join(dir, 'config.json');
    if (existing !== null) fs.writeFileSync(cfg, existing);
    const code = `${fn[1]}\nwrite_config "$1" "$2" "$3"\n`;
    const r = spawnSync('zsh', ['-c', code, 'zsh', cfg, repo, process.execPath], { encoding: 'utf8' });
    assert.strictEqual(r.status, 0, r.stderr);
    assert.deepStrictEqual(fs.readdirSync(dir), ['config.json']);
    return JSON.parse(fs.readFileSync(cfg, 'utf8'));
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const old = (open) => JSON.stringify({ repoPath: '/old', nodePath: '/old/node', openBoardOnT3Launch: open });

for (const [label, repo, existing, expected] of [
  ['plain, no file', '/opt/a/repo', null, true],
  ['quote and backslash', '/opt/a"b\\c/re"po\\', old(true), true],
  ['open board off is kept', '/opt/x y/repo', old(false), false],
  ['unexpected value defaults on', '/r', old('garbage'), true],
  ['corrupt file is replaced', '/r', '{', true],
]) {
  test(`config.json roundtrips: ${label}`, { skip: !fn && 'no function' }, () => {
    assert.deepStrictEqual(run(repo, existing), { repoPath: repo, nodePath: process.execPath, openBoardOnT3Launch: expected });
  });
}

// TASK-2007: settings saved by the app must survive a reinstall.
test('config.json keeps settings and unknown keys on update', { skip: !fn && 'no function' }, () => {
  const existing = JSON.stringify({
    repoPath: '/old', nodePath: '/old/node', openBoardOnT3Launch: false,
    fullBoardIn: 'browser', iconStyle: 'dot', idleExitMinutes: 30, future: 'x',
  });
  assert.deepStrictEqual(run('/new repo', existing), {
    repoPath: '/new repo', nodePath: process.execPath, openBoardOnT3Launch: false,
    fullBoardIn: 'browser', iconStyle: 'dot', idleExitMinutes: 30, future: 'x',
  });
});

test('config.json that is not an object is replaced', { skip: !fn && 'no function' }, () => {
  assert.deepStrictEqual(run('/r', '[1,2]'), { repoPath: '/r', nodePath: process.execPath, openBoardOnT3Launch: true });
});
