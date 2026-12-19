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
      "memory": [
        "The game uses a warm medieval fantasy art direction.",
        "The central village square is the main navigation landmark."
      ],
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

## Automatic project memory

The agent can return a `memory` array containing up to five concise, durable facts from the current turn. The Roblox client deduplicates these notes, saves them with the current project, and includes them in later system prompts. Useful notes include gameplay rules, agreed names, art direction, important dimensions, and decisions that should survive a long conversation. The user can still add manual notes with `Remember: ...`.

The full local chat remains stored separately. Only the latest 16 chat messages are sent per request; project notes provide a compact carry-over of earlier decisions.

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

Part, WedgePart, CornerWedgePart, SpawnLocation, Model, Folder, Decal, Texture, SpecialMesh, PointLight, SpotLight, SurfaceLight, BloomEffect, ColorCorrectionEffect, SunRaysEffect, BlurEffect, DepthOfFieldEffect, Attachment, Sound, Atmosphere, and Sky.

Decal and Texture objects should be parented to generated BaseParts. Use their Color3 tint and Face properties. WedgePart and CornerWedgePart are useful for roof slopes and less box-like structures. SpecialMesh objects should be parented to generated BaseParts. Lighting effects should be parented to Lighting. Atmosphere.Offset is numeric, while SpecialMesh.Offset is a Vector3. Lighting effects should be parented to Lighting. Atmosphere.Offset is numeric; SpecialMesh.Offset is a Vector3.

## Important boundaries

- Arbitrary Lua code is never automatically executed. If the agent needs gameplay scripts, it should provide reviewed Luau source in its reply.
- The client revalidates requested classes and properties against an allow-list. This is a limited first builder, not a full Roblox Studio data-model controller.
- Generated objects are client-session objects and are not guaranteed to persist or publish. Use an approved editor-side save workflow.
- AI providers and web-search services enforce their own request, rate, and context limits. Unlimited free calls cannot be guaranteed by the client or backend.
