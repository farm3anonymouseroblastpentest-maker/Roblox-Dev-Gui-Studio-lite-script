# NOVA Agent backend

The backend keeps AI-provider and search credentials off the public Roblox Lua client. It is a small Node.js service with no third-party npm dependencies.

## Deploy on Render

1. Push this repository to GitHub (already done).
2. In Render, create a new Web Service and connect this GitHub repository.
3. Set the **Root Directory** to `server`.
4. Set the build command to `npm install` (there are no external dependencies).
5. Set the start command to `npm start`.
6. Add the environment variables from [server/.env.example](../server/.env.example).
7. Deploy and open `https://YOUR-SERVICE.onrender.com/health`.
8. Copy the configured `NOVA_API_KEY` into the GUI's server access key field.

Use a long random key for NOVA_API_KEY. In production, protected endpoints reject requests when that key is missing. Do not commit real keys to GitHub. Render and other hosts can have sleeping, bandwidth, execution, or usage limits on free tiers; check the current host terms before relying on always-on operation.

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

Google currently lists Gemini 3.5 Flash-Lite with free input and output tokens on eligible Free Tier projects. That is not unlimited: requests per minute, input tokens per minute, and requests per day are capped per project and can change. Some projects may not be eligible for Free Tier. Check the active limits in AI Studio before relying on it.

Important privacy note: Google's pricing page says Free Tier content is used to improve Google's products. Do not send private credentials, player personal information, or confidential game code through a Free Tier project. The backend keeps your API key server-side, but the prompt content still goes to the provider.

## Optional web research

Set `BRAVE_SEARCH_API_KEY` to enable the `web_search` agent tool. NOVA uses Brave's LLM Context endpoint, which is designed for agents and returns extracted text chunks and source metadata rather than only short search snippets.

The agent can request standard or deep context. Standard research requests up to about 8,192 context tokens; deep requests up to about 16,384 context tokens and more source URLs. These are search-context budgets, not a guarantee that every result contains that much content. Brave requires a separate API key and plan. Check its current pricing and quota; this is not an unlimited-free-search promise.

## Optional Creator Store research

Set `ROBLOX_API_KEY` to enable `creator_store_search`. The key should have the Roblox Open Cloud `creator-store-product:read` scope. This uses Roblox's official Toolbox Service endpoint:

`GET https://apis.roblox.com/toolbox-service/v2/assets:search` with query parameters such as `searchCategoryType`, `query`, `pageNumber` or `pageToken`, `maxPageSize`, and `searchView`.

Supported categories exposed to NOVA: Model, Audio, Decal, Plugin, MeshPart, Video, and FontFamily. Search results include asset IDs and Creator Store links where the API returns enough information. The backend does not insert marketplace assets into the user's place. The developer must review the asset, creator, permissions, and purchase details before using it.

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

## Example web research request

```json
{
  "query": "Roblox Studio terrain generation best practices",
  "depth": "deep",
  "count": 8
}
```

## Limits and privacy

- A basic per-IP in-memory rate limit is included. It resets when the service restarts and is not a replacement for platform-level rate limits.
- The backend does not save chats. Project history remains in the local project JSON file on the client unless a future account-backed storage feature is added.
- The NOVA access key is bundled into the client settings and can be extracted by someone who has the script. It is a basic abuse barrier, not secure per-user identity. Use per-user authentication and stronger server-side rate controls before distributing the GUI publicly.
- Do not use Roblox session cookies or .ROBLOSECURITY tokens in this service. Use supported Open Cloud credentials.
- Free AI and search providers have limits. NOVA cannot force unlimited free inference or bypass provider quotas.
