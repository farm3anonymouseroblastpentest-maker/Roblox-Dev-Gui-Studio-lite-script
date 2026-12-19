# NOVA AI protocol (v0.1)

The client sends an OpenAI-compatible request with a configured model, temperature, and messages. Messages include:

- System: NOVA agent instructions, project brief, and saved notes.
- Recent conversation: the latest 16 chat entries in that project.

The assistant content must be one valid JSON object. It must not be wrapped in Markdown fences.

Example response:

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

## Operations

- create: create an allow-listed Instance and assign its stable id.
- update: find an object previously created by NOVA with that id and apply changed allow-listed properties.
- delete: remove an object previously created by NOVA with that id.
- parent: Project, Workspace, Lighting, or an existing generated object id.
- Vector3 values use [x,y,z]; colors use hex strings or normalized [r,g,b].

## Allowed classes

Part, Model, Folder, PointLight, SpotLight, SurfaceLight, Attachment, Sound, Atmosphere, and Sky.

## Important boundaries

- The client sends the last 16 chat messages plus the project description and saved notes. The local project file retains the full history; it is not all included in every provider request.
- Arbitrary Lua code is never automatically executed. If the agent needs gameplay scripts, it should provide reviewed Luau source in its reply.
- The current client does not include web browsing or Roblox Marketplace search. Those features require a backend agent that actually has web/marketplace search tools and returns sourced findings; a normal chat-completions endpoint alone cannot provide live research.
- AI providers enforce their own request, rate, and context limits. Unlimited free model calls cannot be guaranteed by the client.
