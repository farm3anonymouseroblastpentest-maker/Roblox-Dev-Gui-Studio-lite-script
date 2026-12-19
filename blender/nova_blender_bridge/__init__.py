bl_info = {
    "name": "NOVA Blender Bridge",
    "author": "NOVA Dev Studio contributors",
    "version": (0, 1, 1),
    "blender": (4, 2, 0),
    "location": "View3D > Sidebar > NOVA",
    "description": "Fetch NOVA Roblox project scenes, edit them in Blender, and export GLB for Roblox Studio",
    "category": "Import-Export",
}

import bpy
import json
import math
import os
import re
import urllib.error
import urllib.request
from mathutils import Vector

_PROJECT_ITEMS = [("", "No projects loaded", "Press Refresh Projects")]
_COLLECTION_PREFIX = "NOVA :: "
_MAX_TIMEOUT = 25
_PREFS_ID = __package__ or "nova_blender_bridge"

def _preferences(context):
    addon = context.preferences.addons.get(_PREFS_ID)
    if addon is None:
        raise RuntimeError("NOVA Blender Bridge preferences are unavailable. Enable the extension first.")
    return addon.preferences

def _api_root(preferences):
    value = (preferences.server_url or "").strip().rstrip("/")
    value = re.sub(r"/v1/chat/completions/?$", "", value)
    value = re.sub(r"/api/chat/?$", "", value)
    return value

def _request(context, route, method="GET", payload=None):
    preferences = _preferences(context)
    root = _api_root(preferences)
    if not root.startswith("https://") and not root.startswith("http://"):
        raise RuntimeError("Enter a complete NOVA backend URL beginning with https://.")
    url = root + route
    headers = {"Accept": "application/json"}
    key = (preferences.access_key or "").strip()
    if key:
        headers["Authorization"] = "Bearer " + key
    data = None
    if payload is not None:
        data = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=_MAX_TIMEOUT) as response:
            raw = response.read()
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", "replace")[:700]
        raise RuntimeError("NOVA backend returned HTTP %s: %s" % (error.code, detail))
    except Exception as error:
        raise RuntimeError("Could not reach NOVA backend: %s" % error)
    try:
        result = json.loads(raw.decode("utf-8"))
    except Exception:
        raise RuntimeError("NOVA backend returned invalid JSON.")
    if not isinstance(result, dict):
        raise RuntimeError("NOVA backend response was not a JSON object.")
    return result

def _project_items(self, context):
    return _PROJECT_ITEMS or [("", "No projects loaded", "Press Refresh Projects")]

def _v3(value, default=(0.0, 0.0, 0.0)):
    if not isinstance(value, (list, tuple)) or len(value) < 3:
        return Vector(default)
    try:
        return Vector((float(value[0]), float(value[1]), float(value[2])))
    except Exception:
        return Vector(default)

def _roblox_to_blender(value):
    x, y, z = _v3(value)
    # Roblox: X right, Y up, Z forward. Blender: Z up, -Y forward.
    return Vector((x, -z, y))

def _color(value, default=(0.65, 0.65, 0.68)):
    if isinstance(value, str):
        text = value.strip().lstrip("#")
        if len(text) == 6:
            try:
                return (
                    int(text[0:2], 16) / 255.0,
                    int(text[2:4], 16) / 255.0,
                    int(text[4:6], 16) / 255.0,
                )
            except ValueError:
                return default
    if isinstance(value, (list, tuple)) and len(value) >= 3:
        try:
            return tuple(max(0.0, min(1.0, float(v))) for v in value[:3])
        except (TypeError, ValueError):
            return default
    return default

def _part_dimensions(properties):
    size = _v3(properties.get("Size"), (4.0, 1.0, 2.0))
    return Vector((max(0.02, abs(size.x)), max(0.02, abs(size.z)), max(0.02, abs(size.y))))

def _roblox_rotation(properties):
    rotation = _v3(properties.get("Orientation"), (0.0, 0.0, 0.0))
    # Axis conversion: Roblox X/Y/Z -> Blender X/Z/-Y.
    return (
        math.radians(rotation.x),
        math.radians(-rotation.z),
        math.radians(rotation.y),
    )

def _new_material(name, properties):
    color = _color(properties.get("Color", properties.get("Color3")))
    transparency = max(0.0, min(1.0, float(properties.get("Transparency", 0.0) or 0.0)))
    material_name = "NOVA Material :: " + str(properties.get("Material", "Plastic")) + " :: " + str(name)
    material = bpy.data.materials.get(material_name)
    if material is None:
        material = bpy.data.materials.new(material_name)
    material.diffuse_color = (*color, 1.0 - transparency)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get("Principled BSDF") if material.node_tree else None
    if bsdf:
        if "Base Color" in bsdf.inputs:
            bsdf.inputs["Base Color"].default_value = (*color, 1.0 - transparency)
        if "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = 1.0 - transparency
        material_kind = str(properties.get("Material", "Plastic"))
        if "Roughness" in bsdf.inputs:
            bsdf.inputs["Roughness"].default_value = 0.18 if material_kind in {"Glass", "Ice"} else 0.42
        if "Metallic" in bsdf.inputs:
            bsdf.inputs["Metallic"].default_value = 0.75 if material_kind in {"Metal", "DiamondPlate", "CorrodedMetal"} else 0.0
        if material_kind == "Neon":
            emission = bsdf.inputs.get("Emission Color") or bsdf.inputs.get("Emission")
            if emission:
                emission.default_value = (*color, 1.0)
            strength = bsdf.inputs.get("Emission Strength")
            if strength:
                strength.default_value = 2.0
    if transparency > 0.0:
        try:
            material.surface_render_method = "DITHERED"
        except Exception:
            try:
                material.blend_method = "BLEND"
            except Exception:
                pass
    return material

def _make_wedge_mesh(name, dimensions, corner=False):
    sx, sy, sz = dimensions.x / 2.0, dimensions.y / 2.0, dimensions.z / 2.0
    if not corner:
        points = [
            (-sx, -sy, -sz), (-sx, -sy, sz), (-sx, sy, -sz),
            (sx, -sy, -sz), (sx, -sy, sz), (sx, sy, -sz),
        ]
        faces = [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (0, 3, 5, 2), (1, 2, 5, 4)]
    else:
        points = [
            (-sx, -sy, -sz), (-sx, -sy, sz), (-sx, sy, -sz),
            (sx, -sy, -sz), (sx, -sy, sz),
        ]
        faces = [(0, 2, 1), (0, 1, 4, 3), (0, 3, 4, 1), (0, 3, 2), (1, 2, 4)]
    # Local Roblox coordinate vertices mapped into Blender coordinates.
    vertices = [(x, -z, y) for x, y, z in points]
    mesh = bpy.data.meshes.new(name + " Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.clear()
    mesh.update()
    return mesh

def _new_mesh_object(name, class_name, properties):
    dimensions = _part_dimensions(properties)
    position = _roblox_to_blender(properties.get("Position"))
    rotation = _roblox_rotation(properties)
    shape = str(properties.get("Shape", "Block"))

    if class_name in {"WedgePart", "CornerWedgePart"}:
        mesh = _make_wedge_mesh(name, dimensions, class_name == "CornerWedgePart")
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
    elif shape == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.0, location=position)
        obj = bpy.context.object
        obj.name = name
        obj.dimensions = dimensions
    elif shape == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.0, depth=1.0, location=position)
        obj = bpy.context.object
        obj.name = name
        obj.dimensions = dimensions
        # Roblox cylinder parts use their local X axis as the cylinder axis.
        obj.rotation_euler = (rotation[0], rotation[1], rotation[2] + math.radians(90.0))
    else:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=position)
        obj = bpy.context.object
        obj.name = name
        obj.dimensions = dimensions

    if class_name in {"WedgePart", "CornerWedgePart"}:
        obj.location = position
        obj.rotation_euler = rotation
        obj.dimensions = dimensions
    elif shape != "Cylinder":
        obj.rotation_euler = rotation

    if class_name == "SpawnLocation":
        obj["nova_spawn_location"] = True
    obj["nova_class"] = class_name
    obj["nova_material"] = str(properties.get("Material", "Plastic"))
    return obj

def _new_container(name, class_name):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "CUBE" if class_name == "Model" else "PLAIN_AXES"
    obj.empty_display_size = 0.5
    bpy.context.scene.collection.objects.link(obj)
    obj["nova_class"] = class_name
    return obj

def _new_light(name, class_name, properties):
    kind = "POINT"
    if class_name == "SpotLight":
        kind = "SPOT"
    elif class_name == "SurfaceLight":
        kind = "AREA"
    data = bpy.data.lights.new(name=name, type=kind)
    data.color = _color(properties.get("Color"), (1.0, 1.0, 1.0))
    data.energy = max(0.0, float(properties.get("Brightness", 1.0) or 0.0)) * 100.0
    data.use_shadow = bool(properties.get("Shadows", True))
    if kind == "POINT":
        data.shadow_soft_size = max(0.01, float(properties.get("Range", 8.0) or 8.0) / 10.0)
    elif kind == "SPOT":
        data.spot_size = math.radians(max(1.0, min(179.0, float(properties.get("Angle", 45.0) or 45.0))))
        data.spot_blend = 0.25
    else:
        data.shape = "DISK"
        data.size = max(0.1, float(properties.get("Range", 8.0) or 8.0))
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj["nova_class"] = class_name
    return obj

def _set_bloom(scene, properties):
    scene.use_nodes = True
    tree = scene.node_tree
    if not tree:
        return
    nodes = tree.nodes
    render_layers = nodes.get("Render Layers")
    composite = nodes.get("Composite")
    if render_layers is None:
        render_layers = nodes.new("CompositorNodeRLayers")
    if composite is None:
        composite = nodes.new("CompositorNodeComposite")
    for link in list(tree.links):
        if link.to_node == composite and link.to_socket.name == "Image":
            tree.links.remove(link)
    glare = nodes.new("CompositorNodeGlare")
    glare.name = "NOVA Bloom"
    glare.label = "NOVA Bloom / Fog Glow"
    try:
        glare.glare_type = "FOG_GLOW"
    except Exception:
        pass
    if hasattr(glare, "threshold"):
        glare.threshold = max(0.0, float(properties.get("Threshold", 0.8) or 0.8))
    if hasattr(glare, "size"):
        glare.size = max(6, min(9, int(float(properties.get("Size", 24) or 24) / 5)))
    tree.links.new(render_layers.outputs.get("Image"), glare.inputs.get("Image"))
    tree.links.new(glare.outputs.get("Image"), composite.inputs.get("Image"))

def _apply_lighting_effect(scene, item):
    class_name = item.get("class")
    props = item.get("properties") or {}
    scene["nova_" + str(class_name)] = json.dumps(props, sort_keys=True)
    if class_name == "BloomEffect":
        _set_bloom(scene, props)
    elif class_name == "ColorCorrectionEffect":
        brightness = float(props.get("Brightness", 0.0) or 0.0)
        contrast = float(props.get("Contrast", 0.0) or 0.0)
        scene.view_settings.exposure = max(-10.0, min(10.0, brightness))
        scene.view_settings.gamma = max(0.1, min(3.0, 1.0 + contrast * 0.25))
    elif class_name == "Atmosphere":
        world = scene.world or bpy.data.worlds.new("NOVA Atmosphere")
        scene.world = world
        world.use_nodes = True
        background = world.node_tree.nodes.get("Background") if world.node_tree else None
        if background:
            background.inputs["Color"].default_value = (*_color(props.get("Color")), 1.0)
            background.inputs["Strength"].default_value = max(0.0, float(props.get("Density", 0.3) or 0.3))
    elif class_name == "Sky":
        scene.world = scene.world or bpy.data.worlds.new("NOVA Sky")
        scene.world["nova_skybox"] = json.dumps(props, sort_keys=True)

def _link_to_project_collection(obj, collection):
    # Keep the synced scene self-contained so re-syncing can replace it cleanly.
    for existing in list(obj.users_collection):
        existing.objects.unlink(obj)
    collection.objects.link(obj)

def _remove_old_collection(name):
    collection = bpy.data.collections.get(name)
    if collection is None:
        return
    objects = list(collection.all_objects)
    bpy.data.collections.remove(collection, do_unlink=True)
    for obj in objects:
        if obj.name in bpy.data.objects and obj.users == 0:
            bpy.data.objects.remove(obj, do_unlink=True)

def _build_snapshot(snapshot):
    if int(snapshot.get("formatVersion", 1)) != 1:
        raise RuntimeError("This NOVA snapshot format is not supported by this Blender add-on.")
    project_name = str(snapshot.get("name") or "Untitled Project")
    project_id = str(snapshot.get("projectId") or "project")
    collection_name = _COLLECTION_PREFIX + project_name[:70] + " [" + project_id[:12] + "]"
    _remove_old_collection(collection_name)
    collection = bpy.data.collections.new(collection_name)
    bpy.context.scene.collection.children.link(collection)
    objects = snapshot.get("objects") or []
    if not isinstance(objects, list):
        raise RuntimeError("Snapshot objects must be a list.")

    scene = bpy.context.scene
    object_by_id = {}
    items_by_id = {}
    for item in objects:
        if isinstance(item, dict) and isinstance(item.get("id"), str):
            items_by_id[item["id"]] = item

    priority = {
        "Model": 0, "Folder": 0,
        "Part": 1, "WedgePart": 1, "CornerWedgePart": 1, "SpawnLocation": 1,
        "PointLight": 2, "SpotLight": 2, "SurfaceLight": 2, "Attachment": 2,
        "Sound": 3, "Decal": 4, "Texture": 4, "SpecialMesh": 4,
        "BloomEffect": 5, "ColorCorrectionEffect": 5, "SunRaysEffect": 5,
        "BlurEffect": 5, "DepthOfFieldEffect": 5, "Atmosphere": 5, "Sky": 5,
    }
    ordered = sorted(objects, key=lambda item: priority.get(item.get("class"), 9))
    for item in ordered:
        if not isinstance(item, dict):
            continue
        object_id = str(item.get("id", ""))
        class_name = str(item.get("class", ""))
        props = item.get("properties") or {}
        name = str(props.get("Name") or class_name or "NOVA Object")[:120]
        obj = None

        if class_name in {"Model", "Folder"}:
            obj = _new_container(name, class_name)
        elif class_name in {"Part", "WedgePart", "CornerWedgePart", "SpawnLocation"}:
            obj = _new_mesh_object(name, class_name, props)
            material = _new_material(name, props)
            if obj.data and hasattr(obj.data, "materials"):
                obj.data.materials.append(material)
            obj.location = _roblox_to_blender(props.get("Position"))
            if str(props.get("Shape", "Block")) != "Cylinder":
                obj.rotation_euler = _roblox_rotation(props)
        elif class_name in {"PointLight", "SpotLight", "SurfaceLight"}:
            obj = _new_light(name, class_name, props)
        elif class_name == "Attachment":
            obj = bpy.data.objects.new(name, None)
            obj.empty_display_type = "SPHERE"
            obj.empty_display_size = 0.12
            obj.location = _roblox_to_blender(props.get("Position"))
            bpy.context.scene.collection.objects.link(obj)
        elif class_name in {"BloomEffect", "ColorCorrectionEffect", "SunRaysEffect", "BlurEffect", "DepthOfFieldEffect", "Atmosphere", "Sky"}:
            _apply_lighting_effect(scene, item)
        elif class_name in {"Decal", "Texture"}:
            parent_id = item.get("parent")
            target = object_by_id.get(parent_id)
            if target:
                target["nova_" + class_name.lower()] = json.dumps(props, sort_keys=True)
        elif class_name == "SpecialMesh":
            parent_id = item.get("parent")
            target = object_by_id.get(parent_id)
            if target:
                target["nova_special_mesh"] = json.dumps(props, sort_keys=True)
        elif class_name == "Sound":
            parent_id = item.get("parent")
            target = object_by_id.get(parent_id)
            if target:
                target["nova_sound"] = json.dumps(props, sort_keys=True)

        if obj is not None:
            obj["nova_object_id"] = object_id
            obj["nova_project_id"] = str(snapshot.get("projectId", ""))
            obj["nova_class"] = class_name
            _link_to_project_collection(obj, collection)
            object_by_id[object_id] = obj

    # Restore hierarchy after object creation while preserving world-space transforms.
    for item in ordered:
        if not isinstance(item, dict):
            continue
        child = object_by_id.get(item.get("id"))
        parent_id = item.get("parent")
        parent = object_by_id.get(parent_id)
        if child and parent and child != parent:
            class_name = item.get("class")
            props = item.get("properties") or {}
            if class_name == "Attachment":
                # Roblox Attachment.Position is local to its parent BasePart.
                child.parent = parent
                child.location = _roblox_to_blender(props.get("Position"))
                child.rotation_euler = _roblox_rotation(props)
            elif class_name in {"PointLight", "SpotLight", "SurfaceLight"}:
                # Roblox lights are positioned by the BasePart they are parented to.
                child.parent = parent
                child.location = (0.0, 0.0, 0.0)
            else:
                # BasePart.Position is world-space, so preserve it through parenting.
                world_matrix = child.matrix_world.copy()
                child.parent = parent
                child.matrix_world = world_matrix

    # Store project metadata on the collection for later round-tripping/export.
    collection["nova_project_id"] = str(snapshot.get("projectId", ""))
    collection["nova_project_description"] = str(snapshot.get("description", ""))[:3000]
    collection["nova_object_count"] = len(objects)
    bpy.context.view_layer.objects.active = next(iter(collection.objects), None)
    for obj in bpy.context.selected_objects:
        obj.select_set(False)
    for obj in collection.objects:
        obj.select_set(True)
    return len(object_by_id), collection_name

class NOVA_AddonPreferences(bpy.types.AddonPreferences):
    bl_idname = _PREFS_ID

    server_url: bpy.props.StringProperty(
        name="NOVA Backend URL",
        description="Base URL of your deployed NOVA backend, without a route suffix",
        default="https://your-service.onrender.com",
    )
    access_key: bpy.props.StringProperty(
        name="NOVA Access Key",
        description="The NOVA_API_KEY configured on your backend",
        subtype="PASSWORD",
    )

    def draw(self, context):
        layout = self.layout
        layout.prop(self, "server_url")
        layout.prop(self, "access_key")


class NOVA_OT_test_connection(bpy.types.Operator):
    bl_idname = "nova.test_connection"
    bl_label = "Test NOVA Connection"
    bl_description = "Check that the NOVA backend is reachable and authorized"
    bl_options = {"REGISTER"}

    def execute(self, context):
        scene = context.scene
        try:
            result = _request(context, "/health")
            self.report({"INFO"}, "NOVA backend online (v%s)" % result.get("version", "?"))
            return {"FINISHED"}
        except Exception as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}

class NOVA_OT_refresh_projects(bpy.types.Operator):
    bl_idname = "nova.refresh_projects"
    bl_label = "Refresh Projects"
    bl_description = "Load projects available from the NOVA backend"

    def execute(self, context):
        global _PROJECT_ITEMS
        try:
            result = _request(context, "/api/blender/projects")
            projects = result.get("projects") or []
            _PROJECT_ITEMS = [
                (str(item["projectId"]), str(item.get("name") or "Untitled")[:60],
                 "%s objects · %s" % (item.get("objectCount", 0), item.get("projectId", "")))
                for item in projects if item.get("projectId")
            ]
            if not _PROJECT_ITEMS:
                _PROJECT_ITEMS = [("", "No projects available", "Enable Blender sync in NOVA and build something first")]
            context.scene.nova_project_id = _PROJECT_ITEMS[0][0]
            self.report({"INFO"}, "Loaded %d NOVA project(s)" % len(projects))
            return {"FINISHED"}
        except Exception as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}

class NOVA_OT_sync_project(bpy.types.Operator):
    bl_idname = "nova.sync_project"
    bl_label = "Sync Selected Project"
    bl_description = "Fetch a NOVA project snapshot and build it as editable Blender objects"

    def execute(self, context):
        scene = context.scene
        project_id = scene.nova_project_id
        if not project_id:
            self.report({"ERROR"}, "Refresh projects and choose a project first.")
            return {"CANCELLED"}
        try:
            snapshot = _request(context, "/api/blender/projects/" + project_id)
            count, collection_name = _build_snapshot(snapshot)
            self.report({"INFO"}, "Synced %d object(s) into %s" % (count, collection_name))
            return {"FINISHED"}
        except Exception as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}

class NOVA_OT_export_glb(bpy.types.Operator):
    bl_idname = "nova.export_glb"
    bl_label = "Export NOVA Project as GLB"
    bl_description = "Export the selected NOVA project collection for Roblox Studio Importer"
    bl_options = {"REGISTER"}

    filepath: bpy.props.StringProperty(subtype="FILE_PATH", default="//nova_roblox_project.glb")

    def invoke(self, context, event):
        project_id = context.scene.nova_project_id or "project"
        self.filepath = bpy.path.abspath("//nova_" + project_id[:32] + ".glb")
        context.window_manager.fileselect_add(self)
        return {"RUNNING_MODAL"}

    def execute(self, context):
        project_id = context.scene.nova_project_id
        target_collection = None
        for collection in bpy.data.collections:
            if collection.get("nova_project_id") == project_id:
                target_collection = collection
                break
        if target_collection is None:
            self.report({"ERROR"}, "Sync the selected NOVA project before exporting.")
            return {"CANCELLED"}
        selected_before = list(context.selected_objects)
        try:
            bpy.ops.object.select_all(action="DESELECT")
            for obj in target_collection.all_objects:
                obj.select_set(True)
            if target_collection.all_objects:
                context.view_layer.objects.active = target_collection.all_objects[0]
            bpy.ops.export_scene.gltf(
                filepath=self.filepath,
                export_format="GLB",
                use_selection=True,
                export_yup=True,
            )
            self.report({"INFO"}, "Exported GLB: %s" % self.filepath)
            return {"FINISHED"}
        except Exception as error:
            self.report({"ERROR"}, "GLB export failed: %s" % error)
            return {"CANCELLED"}
        finally:
            bpy.ops.object.select_all(action="DESELECT")
            for obj in selected_before:
                if obj.name in bpy.data.objects:
                    obj.select_set(True)

class NOVA_PT_bridge_panel(bpy.types.Panel):
    bl_label = "NOVA Blender Bridge"
    bl_idname = "NOVA_PT_bridge_panel"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "NOVA"

    def draw(self, context):
        layout = self.layout
        scene = context.scene
        box = layout.box()
        box.label(text="Backend Connection", icon="LINKED")
        preferences = _preferences(context)
        box.prop(preferences, "server_url", text="Server URL")
        box.prop(preferences, "access_key", text="Access Key")
        row = box.row(align=True)
        row.operator("nova.test_connection", icon="CHECKMARK")
        row.operator("nova.refresh_projects", icon="FILE_REFRESH")
        layout.separator()
        layout.label(text="Project")
        layout.prop(scene, "nova_project_id", text="")
        layout.operator("nova.sync_project", icon="IMPORT")
        layout.separator()
        layout.label(text="Roblox Export")
        layout.operator("nova.export_glb", icon="EXPORT")
        layout.label(text="GLB can be imported using Roblox Studio's 3D Importer.", icon="INFO")

_CLASSES = (
    NOVA_AddonPreferences,
    NOVA_OT_test_connection,
    NOVA_OT_refresh_projects,
    NOVA_OT_sync_project,
    NOVA_OT_export_glb,
    NOVA_PT_bridge_panel,
)

def register():
    for cls in _CLASSES:
        bpy.utils.register_class(cls)
    bpy.types.Scene.nova_project_id = bpy.props.EnumProperty(
        name="NOVA Project",
        description="A project synchronized from NOVA",
        items=_project_items,
    )

def unregister():
    for prop in ("nova_project_id",):
        if hasattr(bpy.types.Scene, prop):
            delattr(bpy.types.Scene, prop)
    for cls in reversed(_CLASSES):
        bpy.utils.unregister_class(cls)

if __name__ == "__main__":
    register()
