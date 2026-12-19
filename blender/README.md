# NOVA Blender Bridge

The companion extension connects desktop Blender to the same NOVA Agent backend used by the Roblox GUI. Phone users can use the browser-based viewer at `/mobile` instead; Blender is optional.

## What it does

1. NOVA's Roblox client optionally syncs a project scene snapshot to the backend.
2. Blender connects to that backend using the same NOVA server URL and access key.
3. The extension lists available NOVA projects and fetches the selected scene.
4. It reconstructs editable Blender objects and organizes them into a collection named `NOVA :: Project Name`.
5. Export the selected project collection as a GLB file.
6. Import the GLB into Roblox Studio using the official 3D Importer.

## Install in Blender 4.2+

This repository contains a Blender Extension package folder at `blender/nova_blender_bridge`.

1. Open the repository's [GitHub Actions builds](https://github.com/farm3anonymouseroblastpentest-maker/Roblox-Dev-Gui-Studio-lite-script/actions) on a desktop computer.
2. Open the latest successful **NOVA backend and Blender checks** run and download its `NOVA-Blender-Bridge-0.1.1` artifact.
3. Extract the downloaded artifact ZIP. Inside it is the installable `NOVA-Blender-Bridge-0.1.1.zip` extension package.
4. In Blender, open **Edit → Preferences → Get Extensions**.
5. Use the menu in the top-right of the Extensions view and choose **Install from Disk**.
6. Select the inner extension ZIP, install **NOVA Blender Bridge**, and enable it.
7. In the 3D Viewport, press **N** to open the sidebar and choose the **NOVA** tab.

You can also create the extension ZIP yourself by zipping the contents of `blender/nova_blender_bridge`; the extension ZIP root must contain `blender_manifest.toml` and `__init__.py`.

The backend URL and access key are stored in Blender's user preferences rather than in each `.blend` project file.

## Connect

1. Deploy the NOVA backend as described in [the backend guide](../../docs/AGENT-BACKEND.md).
2. In the NOVA Roblox GUI, open Settings, enable **Blender Sync**, and save.
3. Build something in a project so the client sends its scene snapshot to the backend.
4. In Blender's NOVA panel, enter the backend base URL, e.g. `https://your-service.onrender.com`.
5. Enter the same `NOVA_API_KEY` value used in the Roblox GUI.
6. Click **Test NOVA Connection**, then **Refresh Projects**, choose the project, and click **Sync Selected Project**.

The Blender add-on uses a password field for the access key and stores it in Blender's user preferences, not in the `.blend` file. The snapshot endpoint is authenticated; do not publish or share the key.

## Export to Roblox

1. Sync the project in Blender.
2. Edit the meshes, materials, scale, and lighting as needed.
3. Click **Export NOVA Project as GLB**.
4. In Roblox Studio, use **File → Import** (or the Studio Importer) and select the GLB.
5. Review the import preview and settings before importing it into your place.

Roblox's official Importer supports GLB/glTF and multi-object hierarchies. The Roblox Creator Hub's Blender guidance recommends checking the forward/up axes and scale when exporting; this extension uses Blender's glTF Y-up export conversion.

## What transfers today

- Parts, wedge parts, corner-wedge parts, and spawn locations become editable Blender mesh objects.
- Model and Folder instances become Blender Empty parent objects.
- Point, spot, and surface lights become Blender lights.
- Bloom uses a Blender compositor Fog Glow node; color correction and atmosphere map to basic Blender scene/world settings.
- Roblox-only Decal, Texture, SpecialMesh, Sound, and Sky properties are retained as custom metadata on the relevant Blender object or scene. They are not yet downloaded or recreated as full equivalent Blender materials/audio/skybox assets.
- Gameplay scripts, terrain voxels, characters/rigging, physics, and marketplace asset downloads are not transferred by this first bridge.

## Important notes

- Blender is desktop software. It does not run inside the Roblox mobile Studio Lite UI or on an ordinary Android phone. Use the backend's `/mobile` browser viewer for phone preview and basic GLB export.
- Blender does not automatically stay connected to a closed Roblox session. The bridge uses snapshots sent by the Roblox client to the NOVA backend.
- Without a persistent disk mounted to the backend, snapshots may be lost when the backend restarts or redeploys. Configure `NOVA_DATA_DIR` to a persistent storage mount if your host plan provides one.
- The bridge is an early integration. Always save a copy of your `.blend` project before syncing a snapshot; syncing replaces the previous collection with the same NOVA project collection name.
