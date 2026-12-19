# Roblox Dev GUI Studio Lite (NOVA)

NOVA is a mobile-friendly Roblox game-building assistant prototype with a translucent violet/cyan interface, per-project memory, a separate AI agent backend, and an optional phone-browser 3D viewer and desktop Blender companion.

## Current version: 0.5.1

### Roblox client

- Start screen with Create Project and a list of saved projects.
- New-project form requires a project name and a game description.
- Save creates the project and opens its chat; Cancel discards the unsaved draft.
- Existing projects keep their own chat history and notes.
- The AI can automatically save up to five durable decisions after a response; these project notes are sent with later prompts.
- Type "Remember: ..." in a project's chat to save a manual project note.
- Touch-friendly, draggable, minimizable glass-style window.
- Backend settings include a Test Backend button and an optional **3D Sync** toggle.
- Safe structured build operations create, update, and delete only allow-listed generated Instances, including WedgeParts, CornerWedgeParts, SpawnLocations, Decals, Textures, SpecialMeshes, and lighting effects.
- Stable object IDs are scoped by project so two projects cannot accidentally update each other's generated objects.
- When 3D Sync is enabled, generated scene objects are sent to the NOVA backend as a project snapshot after AI build turns.
- Projects and chats persist locally when the executor supports the required file APIs. Otherwise they last only for the current session.

### Mobile 3D Studio (no Blender required)

- Open `https://YOUR-SERVICE.onrender.com/mobile` in your phone browser after deploying the backend.
- Enter the same backend URL and `NOVA_API_KEY` used in the Roblox GUI. The browser viewer keeps the key in page memory only; it does not save it to browser storage.
- Connect, refresh projects, and load a synced scene. Drag to rotate and pinch to zoom.
- Export a basic GLB model or download the NOVA scene JSON backup. Use **OPEN LOCAL JSON BACKUP** to preview a saved `.nova-scene.json` file from your phone, even when the backend is unavailable. GLB import into Roblox Studio still requires a supported desktop Studio workflow.

### Desktop Blender companion

- Desktop Blender extension in `blender/nova_blender_bridge`.
- Lists NOVA projects synchronized through the backend.
- Rebuilds editable Blender objects from a saved project snapshot.
- Exports the selected project collection as GLB for Roblox Studio's 3D Importer.
- Uses the same NOVA backend URL and access key as the Roblox GUI.
- See [Blender setup guide](blender/README.md).

### Agent backend

- Dependency-free Node.js service in the server folder.
- Keeps the model provider API key on the server rather than in the public Lua script.
- OpenAI-compatible chat-completions endpoint.
- Optional Brave LLM Context research tool for extracted web content and source URLs.
- Optional official Roblox Creator Store search tool for models, audio, decals, plugins, mesh parts, videos, and font families.
- Authenticated 3D scene snapshot storage and project list/fetch APIs.
- Basic request-size, rate-limit, and client-key checks.

## Quick setup

1. In Render, choose **New → Blueprint** and connect this GitHub repository. Render reads the included `render.yaml` setup.
2. Enter your Google AI Studio API key when Render prompts for `AI_API_KEY`. The Blueprint generates `NOVA_API_KEY` automatically.
3. Deploy the service, then copy the generated `NOVA_API_KEY` from the Render service's Environment page.
4. In Roblox Studio Lite, run [src/NovaDevStudio.lua](src/NovaDevStudio.lua).
5. Open the gear icon and enter your backend URL ending in `/v1/chat/completions`, paste the generated NOVA key, save settings, and press Test Backend.
6. Turn **3D SYNC: ON**, save settings, and create a project/build.
7. Open `https://YOUR-SERVICE.onrender.com/mobile` on your phone to view the scene. Desktop Blender is optional; see [blender/README.md](blender/README.md) for its setup.

The Render free service can sleep when idle and its local filesystem is temporary. Download scene JSON backups regularly; project snapshots stored only on the service may disappear after a spin-down, restart, or redeploy.

The repository contains no real API keys. Never commit provider keys, Roblox keys, or the backend access key.

## Recommended free-tier AI starting point

The backend is preconfigured to use Google's OpenAI-compatible Gemini endpoint and `gemini-3.5-flash-lite` when no provider override is set. Google lists free input/output token access for eligible Free Tier projects, but quotas are project-specific and not unlimited. Free-tier prompts may be used by Google to improve its products, so do not submit private credentials or sensitive code. See [the backend setup guide](docs/AGENT-BACKEND.md).

## Research integrations

### Web research

Set `BRAVE_SEARCH_API_KEY` on the backend to enable the web research agent tool. NOVA uses Brave's LLM Context endpoint, which returns extracted page excerpts and source metadata for the model. It supports standard and deeper research context sizes. Brave requires its own API key and plan; availability, quota, and pricing depend on that service.

### Roblox Creator Store

Set `ROBLOX_API_KEY` with the Roblox Open Cloud `creator-store-product:read` scope to enable Creator Store search. The backend uses Roblox's Toolbox Service search endpoint and returns asset names, IDs, creators, purchase details when available, and Creator Store links.

Search results are recommendations, not automatic insertions. The developer must review each asset's creator, permissions, content, and purchase details. The current client does not automatically insert these external assets.

## 3D scene sync, preview, and limits

1. Enable **3D Sync** in the NOVA GUI settings.
2. After a successful AI build turn, the Roblox client sends the generated scene snapshot to the authenticated backend.
3. On your phone, open the backend's `/mobile` page, enter the same backend URL and NOVA access key, and load the project.
4. Drag to rotate and pinch to zoom. Export a basic GLB model or download the full NOVA scene JSON backup.
5. Desktop users can also connect the optional Blender extension to the same backend for fuller editing, then export GLB.

The phone viewer is a lightweight preview/export companion, not a complete replacement for Blender. It recreates basic parts and simple lights; Roblox-only decals, scripts, sounds, terrain voxels, Marketplace assets, and some lighting effects are not converted into full 3D geometry. Blender edits are not automatically sent back to Roblox build operations. Importing a GLB into a Roblox place still requires a supported desktop Roblox Studio workflow.

Snapshots are written to the backend filesystem under `NOVA_DATA_DIR/blender-projects`. On a hosting provider without persistent disk, files may disappear on service restart/redeploy. Do not assume that project snapshots are permanent until a persistent disk or database is configured.

## AI limits and free usage

NOVA does not bypass provider quotas, context limits, or billing. No unlimited free AI or web-search plan is promised. You can start with a provider or hosting service's available free allowance, but services can impose sleep, request, or usage limits. This is not a tool for bypassing paywalls or rate limits.

The local project file retains the full conversation history. The current client sends only the latest 16 chat messages, plus the project brief and saved notes, on each AI request to keep prompts bounded.

## Important Roblox editing limitations

The current client is a prototype. Generated objects are placed under `Workspace > NOVA AI Builds` in the current client editing session. A client-side executor script does not provide a reliable way to publish or permanently save a place. Use an editor-side workflow that you control to save changes. The client also does not run arbitrary AI-generated Luau code; generated gameplay scripts are returned as source for review and manual insertion.

Only use NOVA in your own experiences or places you have permission to edit. It is not designed to alter other people's live games.

## Development

The backend uses Node.js 20 or newer and has no third-party npm dependencies.

    cd server
    npm test
    npm start

See [docs/AI-PROTOCOL.md](docs/AI-PROTOCOL.md) for the structured build protocol and [docs/AGENT-BACKEND.md](docs/AGENT-BACKEND.md) for backend configuration.
