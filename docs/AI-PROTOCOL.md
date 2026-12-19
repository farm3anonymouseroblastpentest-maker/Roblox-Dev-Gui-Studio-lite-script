# NOVA AI protocol (v0.2)

The client sends an OpenAI-compatible chat-completions request to the NOVA backend. The backend adds its own agent instructions and can expose search tools when their providers are configured.

## Request

- `model`: optional client model hint; `AI_MODEL` on the backend takes precedence.
- `messages`: one project system brief plus recent user/assistant chat history.
- `temperature`: optional generation temperature.

The client keeps the full local project history but sends only the latest 16 messages, together with project description and saved notes. The backend does not persist chat history.

## Final assistant response

The Roblox client expects the assistant message content to be a single JSON object. It must not be wrapped in Markdown fences.

    {
      "reply": "I created a village center and four distinct buildings.",
      "operations": [
        {
          "action": "create",
          "id": "village_center_01",
          "class": "Part",
          "parent": "Project",
          "properties": {
            "Name": "Village Square",
            "Size": [24, 1, 24],
            "Position": [0, 0, 0],
            "Anchored": true,
            "CanCollide": true,
            "Material": "Cobblestone",
            "Color": "#A69A8B"
          }
        }
      ]
    }

## Search tools

When configured, the agent can call:

- `web_search(query, depth, count)`: Brave LLM Context search, returning extracted excerpts and source URLs. `depth` can be `standard` or `deep`.
- `creator_store_search(query, category, count, pageNumber)`: Roblox Creator Store search in categories Model, Audio, Decal, Plugin, MeshPart, Video, and FontFamily.

The model must cite source URLs and must not claim that an asset was inserted unless the client actually inserted it. Search results are not guaranteed to be complete or error-free.

## Build operations

- `create`: create an allow-listed Instance and assign its stable id.
- `update`: find an object previously created by NOVA in this same project and apply changed allow-listed properties.
- `delete`: remove an object previously created by NOVA in this same project.
- `parent`: `Project`, `Workspace`, `Lighting`, or an existing generated object id.
- Vector3 values use `[x,y,z]`; colors use hex strings or normalized `[r,g,b]`.

## Allowed classes

Part, Model, Folder, PointLight, SpotLight, SurfaceLight, Attachment, Sound, Atmosphere, and Sky.

## Important boundaries

- Arbitrary Lua code is never automatically executed. If the agent needs gameplay scripts, it should provide reviewed Luau source in its reply.
- The client revalidates requested classes and properties against an allow-list. This is a limited first builder, not a full Roblox Studio data-model controller.
- Generated objects are client-session objects and are not guaranteed to persist or publish. Use an approved editor-side save workflow.
- AI providers and web-search services enforce their own request, rate, and context limits. Unlimited free calls cannot be guaranteed by the client or backend.
