import test from 'node:test';
import assert from 'node:assert/strict';
import { buildTools } from '../src/server.mjs';

test('tool list is empty until search providers are configured', () => {
  const oldBrave = process.env.BRAVE_SEARCH_API_KEY;
  const oldRoblox = process.env.ROBLOX_API_KEY;
  delete process.env.BRAVE_SEARCH_API_KEY;
  delete process.env.ROBLOX_API_KEY;
  assert.deepEqual(buildTools(), []);
  if (oldBrave !== undefined) process.env.BRAVE_SEARCH_API_KEY = oldBrave;
  if (oldRoblox !== undefined) process.env.ROBLOX_API_KEY = oldRoblox;
});

test('only configured search capabilities are exposed as tools', () => {
  const oldBrave = process.env.BRAVE_SEARCH_API_KEY;
  const oldRoblox = process.env.ROBLOX_API_KEY;
  process.env.BRAVE_SEARCH_API_KEY = 'test-brave';
  process.env.ROBLOX_API_KEY = 'test-roblox';
  const tools = buildTools();
  assert.equal(tools.length, 2);
  assert.deepEqual(
    tools.map((item) => item.function.name).sort(),
    ['creator_store_search', 'web_search']
  );
  if (oldBrave === undefined) delete process.env.BRAVE_SEARCH_API_KEY;
  else process.env.BRAVE_SEARCH_API_KEY = oldBrave;
  if (oldRoblox === undefined) delete process.env.ROBLOX_API_KEY;
  else process.env.ROBLOX_API_KEY = oldRoblox;
});
