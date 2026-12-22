import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';

// The README promises that the board loads nothing from the network.
test('board files reference no external address', () => {
  const dir = new URL('../public/', import.meta.url);
  for (const name of readdirSync(dir).filter((n) => /\.(html|css|js)$/.test(n))) {
    const urls = readFileSync(new URL(name, dir), 'utf8').match(/(?:https?:)?\/\/[a-z0-9-]+(?:\.[a-z0-9-]+)+/gi) ?? [];
    assert.deepEqual(urls, [], name);
  }
});
