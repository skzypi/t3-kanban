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

for (const [label, repo, open, expected] of [
  ['plain', '/Users/a/repo', 'true', true],
  ['quote and backslash', '/Users/a"b\\c/re"po\\', 'true', true],
  ['open board off', '/Users/x y/repo', 'false', false],
  ['unexpected value defaults on', '/r', 'garbage', true],
]) {
  test(`config.json roundtrips: ${label}`, { skip: !fn && 'no function' }, () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 't3k-cfg-'));
    try {
      const cfg = path.join(dir, 'config.json');
      const code = `${fn[1]}\nwrite_config "$1" "$2" "$3" "$4"\n`;
      const r = spawnSync('zsh', ['-c', code, 'zsh', cfg, repo, process.execPath, open], { encoding: 'utf8' });
      assert.strictEqual(r.status, 0, r.stderr);
      const parsed = JSON.parse(fs.readFileSync(cfg, 'utf8'));
      assert.deepStrictEqual(parsed, { repoPath: repo, nodePath: process.execPath, openBoardOnT3Launch: expected });
      assert.deepStrictEqual(fs.readdirSync(dir), ['config.json']);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });
}
