import test from 'node:test';
import assert from 'node:assert/strict';
import { buildTools, handler } from '../src/server.mjs';

function captureResponse() {
  return {
    statusCode: 0,
    headers: {},
    body: '',
    setHeader(name, value) { this.headers[name] = value; },
    writeHead(statusCode, headers = {}) {
      this.statusCode = statusCode;
      Object.assign(this.headers, headers);
    },
    end(body = '') { this.body = body; },
  };
}

test('tool list is empty until search providers are configured', () => {
  const oldBrave = process.env.BRAVE_SEARCH_API_KEY;
  const oldRoblox = process.env.ROBLOX_API_KEY;
  try {
    delete process.env.BRAVE_SEARCH_API_KEY;
    delete process.env.ROBLOX_API_KEY;
    assert.deepEqual(buildTools(), []);
  } finally {
    if (oldBrave === undefined) delete process.env.BRAVE_SEARCH_API_KEY;
    else process.env.BRAVE_SEARCH_API_KEY = oldBrave;
    if (oldRoblox === undefined) delete process.env.ROBLOX_API_KEY;
    else process.env.ROBLOX_API_KEY = oldRoblox;
  }
});

test('only configured search capabilities are exposed as tools', () => {
  const oldBrave = process.env.BRAVE_SEARCH_API_KEY;
  const oldRoblox = process.env.ROBLOX_API_KEY;
  try {
    process.env.BRAVE_SEARCH_API_KEY = 'test-brave';
    process.env.ROBLOX_API_KEY = 'test-roblox';
    const tools = buildTools();
    assert.equal(tools.length, 2);
    assert.deepEqual(
      tools.map((item) => item.function.name).sort(),
      ['creator_store_search', 'web_search']
    );
  } finally {
    if (oldBrave === undefined) delete process.env.BRAVE_SEARCH_API_KEY;
    else process.env.BRAVE_SEARCH_API_KEY = oldBrave;
    if (oldRoblox === undefined) delete process.env.ROBLOX_API_KEY;
    else process.env.ROBLOX_API_KEY = oldRoblox;
  }
});

test('health endpoint reports feature readiness without exposing secrets', async () => {
  const req = { method: 'GET', url: '/health', headers: {}, socket: {} };
  const res = captureResponse();
  await handler(req, res);
  const data = JSON.parse(res.body);
  assert.equal(res.statusCode, 200);
  assert.equal(data.ok, true);
  assert.equal(data.name, 'NOVA Agent');
  assert.equal(Object.hasOwn(data, 'aiApiKey'), false);
  assert.equal(Object.hasOwn(data, 'robloxApiKey'), false);
});

test('protected routes reject a wrong NOVA access key', async () => {
  const oldKey = process.env.NOVA_API_KEY;
  try {
    process.env.NOVA_API_KEY = 'expected-test-key';
    const req = {
      method: 'POST',
      url: '/api/search/web',
      headers: { authorization: 'Bearer wrong-test-key' },
      socket: { remoteAddress: 'test-client' },
      async *[Symbol.asyncIterator]() { yield Buffer.from('{}'); },
    };
    const res = captureResponse();
    await handler(req, res);
    assert.equal(res.statusCode, 401);
    assert.match(JSON.parse(res.body).error.message, /Invalid or missing/);
  } finally {
    if (oldKey === undefined) delete process.env.NOVA_API_KEY;
    else process.env.NOVA_API_KEY = oldKey;
  }
});
