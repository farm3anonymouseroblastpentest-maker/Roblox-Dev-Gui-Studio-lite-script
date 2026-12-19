# Roblox Dev GUI Studio Lite (NOVA)

A mobile-friendly, glass-style Roblox building assistant GUI intended for the user's own Roblox Studio Lite editing session.

## Current version: 0.1.0

### Included in this first foundation

- Start screen with Create Project and a list of existing projects.
- New-project form with a required name and description.
- Save creates the project and opens its AI chat. Cancel discards the draft.
- Per-project conversation history and project notes.
- Type "Remember: ..." in a project's chat to save a durable project note.
- Translucent violet/cyan interface with draggable, minimizable window.
- Configurable OpenAI-compatible chat-completions endpoint.
- Structured build operations for a safe allow-list of Roblox Instances (Parts, Models, Folders, lights, Atmosphere, Sky, Sound, etc.).
- Incremental create, update, and delete operations, so follow-up prompts can improve the same generated objects.
- Optional local file persistence using executor file APIs. Without those APIs, projects are session-only.

## Install / run

1. Open src/NovaDevStudio.lua.
2. Copy the whole file into your compatible executor / Studio Lite script runner.
3. Run it in the client session where you are editing your own experience.
4. Press Create Project, enter a project name and a detailed game description, then press Save Project.
5. Open the gear icon and configure your AI endpoint, model, and optional API key.
6. Return to the project's chat and describe the first build.

The project is intended for building experiences you own or have permission to edit. It is not intended to exploit or modify other people's live games.

## AI connection

This script does not bundle an AI provider, a private API key, or a hosted agent service. Configure a full OpenAI-compatible URL ending in /v1/chat/completions, a model name, and (when required) your own key.

A free provider or free-tier proxy may work, but no provider can be promised to offer unlimited free inference. Free services can change quotas, throttle requests, or require an account. The app keeps the full local project chat, while sending only the most recent 16 messages plus the project brief and saved notes as model context. Model context/token limits still apply.

Use a private proxy if you do not want an API key inside the executor's local settings file. Never commit API keys to this public repository.

## Persistence and workspace limits

- Project metadata, chat, and notes are saved to RobloxDevGuiStudioLite/projects.json when the executor provides readfile, writefile, isfile, and makefolder.
- AI settings are saved separately in RobloxDevGuiStudioLite/settings.json; that file may contain an API key.
- If the file APIs are missing, the script remains usable for the current session but cannot guarantee persistence after closing.
- Generated objects are added under Workspace > NOVA AI Builds > [project] in the current editing session. This client-side script does not publish the experience or guarantee that changes persist after leaving Studio Lite. Save/publish using the editor's own supported workflow.

## Safety by design

The agent returns JSON operations rather than executable code. The script validates each requested class and property against an allow-list before creating or changing generated objects. It does not run arbitrary AI-generated Lua. Gameplay scripts can be drafted in the assistant's reply and then reviewed and added through the editor by the developer.

## Roadmap

1. Backend agent proxy with optional provider adapters and request retries.
2. Web research and Roblox Creator Marketplace search through a real backend search tool.
3. Better long-term memory summaries and project export/import.
4. More scene primitives, terrain workflows, UI generation, and reviewed Luau script insertion.
5. Build validation, undo snapshots, and asset attribution.

See docs/AI-PROTOCOL.md for the agent response format.
