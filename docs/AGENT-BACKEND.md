# NOVA Agent backend

The backend keeps AI-provider and search credentials off the public Roblox Lua client. It is a small Node.js service with no third-party npm dependencies.

## Deploy on Render

1. Push this repository to GitHub (already done).
2. In Render, create a new Web Service and connect this GitHub repository.
3. Set the **Root Directory** to `server`.
4. Set the build command to `npm install` (there are no external dependencies).
5. Set the start command to `npm start`.
6. Add the environment variables from `.env.example`.
7. Deploy and open `https://YOUR-SERVICE.onrender.com/health`.
8. Copy the generated `NOVA_API_KEY` into the GUI's server access key field.

Use a long random key for NOVA_API_KEY. In production, protected endpoints reject requests when that key is missing. Do not commit any real keys to GitHub.

## Required AI settings

- `AI_API_KEY`: key for your chosen AI provider.
- `AI_BASE_URL`: full OpenAI-compatible chat-completions endpoint.
- `AI_MODEL`: provider model name.

The AI provider key stays on the backend. The client only sends the NOVA server access key. If a provider does not support OpenAI-compatible chat completions and function/tool calling, use a compatible adapter or another provider.

## Optional web research

Set `BRAVE_SEARCH_API_KEY` to enable the `web_search` agent tool. The backend calls Brave Search's web endpoint and returns titles, URLs, and snippets. The model is instructed to cite URLs it used. This is a separate service and may have pricing, quota, or rate limits; it is not an unlimited-free-search promise.

## Optional Creator Store research

Set `ROBLOX_API_KEY` to enable `creator_store_search`. The key should have the Roblox Open Cloud `creator-store-product:read` scope. This uses Roblox's official Toolbox Service endpoint:

`POST https://apis.roblox.com/toolbox-service/v2/assets:search`

Supported categories exposed to NOVA: Model, Audio, Decal, Plugin, MeshPart, Video, and FontFamily. Search results are recommendations only. The backend does not insert marketplace assets into the user's place. The developer must review the asset, creator, permissions, and purchase details before using it.

## Endpoints

- `GET /health`: service and feature-configuration status; does not expose secrets.
- `POST /v1/chat/completions`: OpenAI-compatible endpoint used by the Roblox client. Supports agent tool-calls when search providers are configured.
- `POST /api/search/web`: direct web-search test.
- `POST /api/search/creator-store`: direct Creator Store search test.

Protected POST requests require `Authorization: Bearer NOVA_API_KEY`.

## Example Creator Store request

```json
{
  "query": "fantasy village house",
  "category": "Model",
  "count": 8,
  "pageNumber": 0
}
```

## Limits and privacy

- A basic per-IP in-memory rate limit is included. It resets when the service restarts and is not a replacement for platform-level rate limits.
- The backend does not save chats. Project history remains in the local project JSON file on the client unless a future account-backed storage feature is added.
- Do not use a shared/public backend key as a permanent identity system. It can be extracted from a client script; use per-user authentication and stronger server-side rate controls before distributing the GUI publicly.
- Free AI and search providers have limits. NOVA cannot force unlimited free usage or bypass provider quotas.
