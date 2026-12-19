# NOVA Agent backend

The backend keeps AI-provider and search credentials off the public Roblox Lua client. It is a small Node.js service with no third-party npm dependencies.

## Deploy on Render

A Render Blueprint is included at the repository root as `render.yaml`. It configures a free Node web service in Singapore, uses the `server` folder as the service root, sets `/health` as its health check, generates a strong `NOVA_API_KEY`, and prompts for your private `AI_API_KEY`.

1. Sign in to Render in your phone browser and connect your GitHub account if you have not already.
2. From the Render Dashboard, choose **New → Blueprint**.
3. Select `farm3anonymouseroblastpentest-maker/Roblox-Dev-Gui-Studio-lite-script` and let Render read the repository's `render.yaml`.
4. Enter your Google AI Studio API key when prompted for `AI_API_KEY`. Keep it private; do not paste it into the Lua script or commit it to GitHub.
5. Apply the Blueprint and wait for the service's first deploy to finish.
6. Open the new service's **Environment** page and copy the generated `NOVA_API_KEY`.
7. Open `https://YOUR-SERVICE.onrender.com/health` to confirm the backend is online. Then enter the backend URL and generated NOVA key in the Roblox GUI and in the mobile browser viewer.

The Blueprint uses Render's Free plan for a hobby/test setup. Free web services spin down after 15 minutes without inbound traffic and can take about a minute to wake. Their filesystem is ephemeral, and local project snapshots are lost when the service spins down, restarts, or redeploys. Keep using **Download JSON** in the mobile viewer to back up scenes. Free web services do not support persistent disks; reliable server-side snapshot storage needs a different persistent datastore or a paid service with a disk.

For a manual setup instead, create a Node Web Service with root directory `server`, build command `npm install`, start command `npm start`, and the same environment values shown in [server/.env.example](../server/.env.example).

## Required AI settings

- `AI_API_KEY`: key for your chosen AI provider.
- `AI_BASE_URL`: full OpenAI-compatible chat-completions endpoint.
- `AI_MODEL`: provider model name.

The AI provider key stays on the backend. The client only sends the NOVA server access key. If a provider does not support OpenAI-compatible chat completions and function/tool calling, use a compatible adapter or another provider.

## Free-friendly AI setup (Gemini)

The repository's recommended starting configuration uses Google's OpenAI-compatible Gemini endpoint:

- `AI_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai/chat/completions`
- `AI_MODEL=gemini-3.5-flash-lite`
- `AI_API_KEY=` your key from Google AI Studio

Gemini documents OpenAI-compatible chat completions and function calling, which NOVA needs for its optional research tools:
- [OpenAI compatibility](https://ai.google.dev/gemini-api/docs/openai)
- [Current model list](https://ai.google.dev/gemini-api/docs/models)
- [Pricing and free tier](https://ai.google.dev/gemini-api/docs/pricing)
- [Rate limits](https://ai.google.dev/gemini-api/docs/rate-limits)

Google lists free input and output tokens for some models on eligible Free Tier projects. That is not unlimited: requests per minute, input tokens per minute, and requests per day are capped per project and can change. Some projects may not be eligible for Free Tier. Check the active limits in AI Studio before relying on it.

Important privacy note: Google's pricing page says Free Tier content is used to improve Google's products. Do not send private credentials, player personal information, or confidential game code through a Free Tier project. The backend keeps your API key server-side, but the prompt content still goes to the provider.

## Optional web research

Set `BRAVE_SEARCH_API_KEY` to enable the `web_search` agent tool. NOVA uses Brave's LLM Context endpoint, which is designed for agents and returns extracted text chunks and source metadata rather than only short search snippets.

The agent can request standard or deep context. Standard research requests up to about 8,192 context tokens; deep requests up to about 16,384 context tokens and more source URLs. These are search-context budgets, not a guarantee that every result contains that much content. Brave requires a separate API key and plan. Check its current pricing and quota; this is not an unlimited-free-search promise.

## Optional Creator Store research

Set `ROBLOX_API_KEY` to enable `creator_store_search`. The key should have the Roblox Open Cloud `creator-store-product:read` scope. This uses Roblox's official Toolbox Service endpoint:

`GET https://apis.roblox.com/toolbox-service/v2/assets:search` with query parameters such as `searchCategoryType`, `query`, `pageNumber` or `pageToken`, `maxPageSize`, and `searchView`.

Supported categories exposed to NOVA: Model, Audio, Decal, Plugin, MeshPart, Video, and FontFamily. Search results include asset IDs and Creator Store links where the API returns enough information. The backend does not insert marketplace assets into the user's place. The developer must review the asset, creator, permissions, and purchase details before using it.

## Mobile 3D viewer and Blender companion

The backend serves a phone-friendly 3D viewer at `/mobile`, and the repository also includes a desktop Blender extension in `blender/nova_blender_bridge`. The browser viewer uses the existing authenticated snapshot API, so Blender is optional.

### Configure

- Set `NOVA_DATA_DIR` to a writable folder. The default is `./data`; for a host with persistent disk, point it at the mounted disk path (for example `/var/data` if that is the path configured by your host).
- Without a persistent disk, the backend still stores snapshots on its local filesystem, but the hosting provider may erase that data on restart or redeploy.
- Use the same `NOVA_API_KEY` in the Roblox GUI and the optional browser viewer or Blender add-on.

### API routes

- `POST /api/blender/sync`: accepts a bounded JSON scene snapshot containing `projectId`, `name`, `description`, and up to 1,200 allow-listed object records.
- `GET /api/blender/projects`: lists available synced project snapshots.
- `GET /api/blender/projects/:projectId`: returns the selected project scene.

All three routes require `Authorization: Bearer NOVA_API_KEY`. The client sends a snapshot after an AI turn only when **3D Sync** is enabled in the Roblox GUI settings.

The backend validates project IDs, object IDs, object classes, object counts, request size, and property map sizes. It writes snapshots to `NOVA_DATA_DIR/blender-projects` using a temporary file and atomic rename.

### Data flow

1. NOVA's Roblox client applies its allow-listed build operations in the current editing session.
2. When **3D Sync** is enabled, the client sends the project's scene snapshot to the authenticated backend after a successful AI build turn.
3. For phone preview, open `https://YOUR-SERVICE.onrender.com/mobile`, enter the backend URL and access key, then connect and load the project.
4. The browser viewer provides touch rotation, zoom, a basic GLB export, and a full scene JSON backup. Use **OPEN LOCAL JSON BACKUP** to inspect a previously downloaded scene JSON without connecting to the backend. Desktop users can instead use the Blender extension to rebuild an editable Blender collection.
5. Import exported GLB into Roblox Studio using the [official 3D Importer](https://create.roblox.com/docs/studio/importer). That import step requires a supported desktop Studio workflow.

The mobile viewer is a lightweight companion, not a complete Blender replacement. It recreates basic parts and simple lights; Roblox-specific decals, scripts, sounds, terrain, Marketplace assets, and some visual effects are not converted into full native geometry. Edits made in the mobile viewer or Blender are not automatically written back to the live Roblox session.

See [blender/README.md](../blender/README.md) for desktop Blender setup.

## Other endpoints

- `GET /health`: service and feature-configuration status; does not expose secrets.
- `POST /v1/chat/completions`: OpenAI-compatible endpoint used by the Roblox client.
- `POST /api/search/web`: direct web-search test.
- `POST /api/search/creator-store`: direct Creator Store search test.

Protected POST requests and Blender bridge project reads require `Authorization: Bearer NOVA_API_KEY`.

## Limits and privacy

- A basic per-IP in-memory rate limit is included. It resets when the service restarts and is not a replacement for platform-level rate limits.
- The backend does not save chats. Project history remains in the local project JSON file on the client unless a future account-backed storage feature is added.
- Blender scene snapshots may be stored on the backend filesystem. Protect your hosting account and configure a persistent disk only if you need snapshot durability.
- The NOVA access key is bundled into the client settings and can be extracted by someone who has the script. It is a basic abuse barrier, not secure per-user identity. Use per-user authentication and stronger server-side rate controls before distributing the GUI publicly.
- Do not use Roblox session cookies or .ROBLOSECURITY tokens in this service. Use supported Open Cloud credentials.
- Free AI and search providers have limits. NOVA cannot force unlimited free inference or bypass provider quotas.
