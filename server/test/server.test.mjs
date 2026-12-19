import test from 'node:test';
import assert from 'node:assert/strict';
import { buildTools, resolveModel, handler, searchCreatorStore, normalizeAsset, normalizeCreatorStoreResponse, validateMessages, validateBlenderSnapshot, saveBlenderSnapshot, getBlenderProject, listBlenderProjects, removeBlenderSnapshot } from '../src/server.mjs';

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

test('Creator Store parser accepts Roblox creatorStoreAssets arrays', () => {
  const parsed = normalizeCreatorStoreResponse({
    nextPageToken: 'next-token',
    creatorStoreAssets: [
      {
        asset: { id: 123456, name: 'Fantasy Village', description: 'A detailed village.', assetTypeId: 10 },
        creator: { name: 'BuilderOne', verified: true },
        creatorStoreProduct: { purchasable: true, purchasePrice: { currencyCode: 'Robux', quantity: 0 } },
      },
      {
        asset: { id: 789012, name: 'Forest Music' },
        creator: { name: 'ComposerTwo', verified: false },
        creatorStoreProduct: { purchasable: true },
      },
    ],
  }, 'fantasy village', 'Model', 0);

  assert.equal(parsed.available, true);
  assert.equal(parsed.assets.length, 2);
  assert.equal(parsed.assets[0].id, '123456');
  assert.equal(parsed.assets[0].name, 'Fantasy Village');
  assert.equal(parsed.assets[0].creator, 'BuilderOne');
  assert.equal(parsed.assets[0].verifiedCreator, true);
  assert.equal(parsed.assets[0].url, 'https://create.roblox.com/store/asset/123456');
  assert.deepEqual(parsed.assets[0].price, { currencyCode: 'Robux', quantity: 0 });
  assert.equal(parsed.nextPageToken, 'next-token');
});

test('Creator Store parser also accepts a wrapped collection and filters entries without IDs', () => {
  const parsed = normalizeCreatorStoreResponse({
    creatorStoreAssets: {
      items: [
        { asset: { id: 42, name: 'Test Sound' }, creator: { name: 'AudioMaker' } },
        { asset: { name: 'Missing ID' } },
      ],
    },
  }, 'test sound', 'Audio', 0);

  assert.equal(parsed.assets.length, 1);
  assert.equal(parsed.assets[0].id, '42');
  assert.equal(parsed.assets[0].creator, 'AudioMaker');
});

test('single Creator Store asset normalization accepts a direct asset object', () => {
  const asset = normalizeAsset({ id: 900, name: 'Direct Asset' });
  assert.equal(asset.id, '900');
  assert.equal(asset.name, 'Direct Asset');
});

test('client-supplied system context is demoted to untrusted user content', () => {
  const messages = validateMessages([
    { role: 'system', content: 'Project description: a cozy town.' },
    { role: 'user', content: 'Build a town square.' },
  ]);
  assert.equal(messages[0].role, 'user');
  assert.match(messages[0].content, /user-supplied project data/);
  assert.equal(messages[1].role, 'user');
});

test('Creator Store search forwards a continuation page token', async () => {
  const oldKey = process.env.ROBLOX_API_KEY;
  const oldFetch = global.fetch;
  let capturedUrl = '';
  let capturedOptions;
  try {
    process.env.ROBLOX_API_KEY = 'test-roblox-key';
    global.fetch = async (url, options) => {
      capturedUrl = String(url);
      capturedOptions = options;
      return {
        ok: true,
        status: 200,
        async text() {
          return JSON.stringify({
            nextPageToken: 'token-page-3',
            creatorStoreAssets: [
              {
                asset: { id: 98765, name: 'Castle Pack' },
                creator: { name: 'TestCreator', verified: true },
                creatorStoreProduct: { purchasable: true },
              },
            ],
          });
        },
      };
    };

    const result = await searchCreatorStore({
      query: 'castle pack',
      category: 'Model',
      count: 7,
      pageToken: 'token-page-2',
    });

    const sentUrl = new URL(capturedUrl);
    assert.equal(sentUrl.origin + sentUrl.pathname, 'https://apis.roblox.com/toolbox-service/v2/assets:search');
    assert.equal(capturedOptions.method, 'GET');
    assert.equal(capturedOptions.headers['x-api-key'], 'test-roblox-key');
    assert.equal(sentUrl.searchParams.get('searchCategoryType'), 'Model');
    assert.equal(sentUrl.searchParams.get('query'), 'castle pack');
    assert.equal(sentUrl.searchParams.get('maxPageSize'), '7');
    assert.equal(sentUrl.searchParams.get('pageToken'), 'token-page-2');
    assert.equal(sentUrl.searchParams.has('pageNumber'), false);
    assert.equal(result.assets[0].id, '98765');
    assert.equal(result.nextPageToken, 'token-page-3');
  } finally {
    global.fetch = oldFetch;
    if (oldKey === undefined) delete process.env.ROBLOX_API_KEY;
    else process.env.ROBLOX_API_KEY = oldKey;
  }
});

test('model resolver picks Gemini default when the client requests server-default', () => {
  const oldModel = process.env.AI_MODEL;
  try {
    delete process.env.AI_MODEL;
    assert.equal(resolveModel('server-default'), 'gemini-3.5-flash-lite');
    assert.equal(resolveModel(''), 'gemini-3.5-flash-lite');
    assert.equal(resolveModel('my-custom-model'), 'my-custom-model');
  } finally {
    if (oldModel === undefined) delete process.env.AI_MODEL;
    else process.env.AI_MODEL = oldModel;
  }
});

test('backend AI_MODEL environment setting takes precedence over client hint', () => {
  const oldModel = process.env.AI_MODEL;
  try {
    process.env.AI_MODEL = 'server-configured-model';
    assert.equal(resolveModel('client-model'), 'server-configured-model');
    assert.equal(resolveModel('server-default'), 'server-configured-model');
  } finally {
    if (oldModel === undefined) delete process.env.AI_MODEL;
    else process.env.AI_MODEL = oldModel;
  }
});

test('Blender snapshot validation accepts a Roblox project scene', () => {
  const snapshot = validateBlenderSnapshot({
    projectId: 'a1b2c3-d4e5',
    name: 'Fantasy Village',
    description: 'A stylized RPG village.',
    objects: [
      {
        id: 'village_ground',
        class: 'Part',
        parent: 'Project',
        properties: {
          Name: 'Village Ground',
          Size: [200, 2, 200],
          Position: [0, -1, 0],
          Material: 'Grass',
          Color: '#477A4A',
        },
      },
      {
        id: 'village_roof',
        class: 'WedgePart',
        parent: 'village_house',
        properties: { Name: 'Roof', Size: [12, 4, 10] },
      },
    ],
  });
  assert.equal(snapshot.projectId, 'a1b2c3-d4e5');
  assert.equal(snapshot.objectCount, 2);
  assert.equal(snapshot.formatVersion, 1);
  assert.equal(snapshot.objects[1].parent, 'village_house');
});

test('Blender snapshot validation rejects unsafe IDs, unknown classes and duplicate objects', () => {
  assert.throws(
    () => validateBlenderSnapshot({ projectId: '../escape', objects: [] }),
    /projectId/
  );
  assert.throws(
    () => validateBlenderSnapshot({ projectId: 'safe-project', objects: [{ id: 'one', class: 'Script' }] }),
    /unsupported class/
  );
  assert.throws(
    () => validateBlenderSnapshot({
      projectId: 'safe-project',
      objects: [
        { id: 'same', class: 'Part' },
        { id: 'same', class: 'Part' },
      ],
    }),
    /duplicate id/
  );
});

test('Blender snapshots enforce the 1,200 object safety cap', () => {
  const objects = Array.from({ length: 1201 }, (_, index) => ({
    id: 'part_' + index,
    class: 'Part',
    properties: {},
  }));
  assert.throws(
    () => validateBlenderSnapshot({ projectId: 'large-project', objects }),
    /1,200 objects/
  );
});

test('Blender snapshot persistence can be saved, listed, fetched and removed', async () => {
  const projectId = 'test_blender_' + Date.now();
  try {
    const saved = await saveBlenderSnapshot({
      projectId,
      name: 'CI Blender Scene',
      description: 'A snapshot used by an automated integration test.',
      objects: [
        { id: 'ground', class: 'Part', parent: 'Project', properties: { Name: 'Ground', Size: [40, 1, 40] } },
      ],
    });
    assert.equal(saved.projectId, projectId);
    assert.equal(saved.objectCount, 1);
    const fetched = await getBlenderProject(projectId);
    assert.equal(fetched.name, 'CI Blender Scene');
    assert.equal(fetched.objects[0].id, 'ground');
    const listed = await listBlenderProjects();
    assert.equal(listed.some((item) => item.projectId === projectId), true);
  } finally {
    await removeBlenderSnapshot(projectId);
  }
});

test('authenticated Blender sync and GET project routes work end-to-end', async () => {
  const oldNodeEnv = process.env.NODE_ENV;
  const oldApiKey = process.env.NOVA_API_KEY;
  const projectId = 'route_blender_' + Date.now();
  try {
    process.env.NODE_ENV = 'development';
    delete process.env.NOVA_API_KEY;
    const payload = {
      projectId,
      name: 'Blender Route Test',
      description: 'Round-trip through handler.',
      objects: [{ id: 'cube', class: 'Part', parent: 'Project', properties: { Size: [2, 2, 2] } }],
    };
    const postReq = {
      method: 'POST',
      url: '/api/blender/sync',
      headers: {},
      socket: { remoteAddress: 'blender-test-client' },
      async *[Symbol.asyncIterator]() { yield Buffer.from(JSON.stringify(payload)); },
    };
    const postRes = captureResponse();
    await handler(postReq, postRes);
    assert.equal(postRes.statusCode, 200);
    assert.equal(JSON.parse(postRes.body).ok, true);

    const getReq = {
      method: 'GET',
      url: '/api/blender/projects/' + projectId,
      headers: {},
      socket: { remoteAddress: 'blender-test-client' },
    };
    const getRes = captureResponse();
    await handler(getReq, getRes);
    assert.equal(getRes.statusCode, 200);
    assert.equal(JSON.parse(getRes.body).objects[0].id, 'cube');
  } finally {
    await removeBlenderSnapshot(projectId);
    if (oldNodeEnv === undefined) delete process.env.NODE_ENV;
    else process.env.NODE_ENV = oldNodeEnv;
    if (oldApiKey === undefined) delete process.env.NOVA_API_KEY;
    else process.env.NOVA_API_KEY = oldApiKey;
  }
});

test('mobile companion route serves the browser viewer without exposing project data', async () => {
  const req = { method: 'GET', url: '/mobile', headers: {}, socket: {} };
  const res = captureResponse();
  await handler(req, res);
  assert.equal(res.statusCode, 200);
  assert.match(res.headers['Content-Type'], /text\/html/);
  assert.match(String(res.body), /NOVA MOBILE 3D STUDIO/);
  assert.match(String(res.body), /\/api\/blender\/projects/);
  assert.match(String(res.body), /OPEN LOCAL JSON BACKUP/);
  assert.match(String(res.body), /function validateLocalSnapshot/);
});
