"""Batch-import, split, normalize, decimate, and export new 3D assets from /home/justin/Documents/3dmodels
into godot/assets/models/ for DungeonFPS.

Run with:
    blender --background --python godot/tools/import_new_assets.py
"""

import os
import sys
import math

# Ensure user site-packages (numpy) is visible to Blender's embedded Python
USER_SITE = "/home/justin/.local/lib/python3.14/site-packages"
if os.path.isdir(USER_SITE) and USER_SITE not in sys.path:
    sys.path.append(USER_SITE)

import bpy
import mathutils

SRC_ROOT = "/home/justin/Documents/3dmodels"
DST_MODELS = "/home/justin/Documents/dungeonfps/godot/assets/models"
DST_PICKUPS = os.path.join(DST_MODELS, "pickups")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(rel_path):
    clear_scene()
    fp = os.path.join(SRC_ROOT, rel_path)
    bpy.ops.import_scene.gltf(filepath=fp)
    return fp


def keep_only_meshes(predicate):
    """Remove all mesh objects not matching predicate(obj.name), then clean unused empties."""
    keep = []
    for obj in list(bpy.data.objects):
        if obj.type == "MESH":
            if predicate(obj.name):
                keep.append(obj)
            else:
                bpy.data.objects.remove(obj, do_unlink=True)
    # Apply world transforms and unparent kept meshes so hierarchy offsets don't fight normalization
    bpy.ops.object.select_all(action="DESELECT")
    for obj in keep:
        mat = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mat
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    return keep


def tri_count(objs):
    total = 0
    for obj in objs:
        if obj.type == "MESH":
            total += sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    return total


def decimate_objects(objs, target_tris):
    cur = tri_count(objs)
    if cur <= target_tris or cur == 0:
        return
    ratio = max(0.005, min(0.95, float(target_tris) / float(cur)))
    for obj in objs:
        if obj.type != "MESH":
            continue
        t = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
        if t < 250:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new(name="Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)


def world_bounds(objs):
    mn = [1e18, 1e18, 1e18]
    mx = [-1e18, -1e18, -1e18]
    for obj in objs:
        if obj.type != "MESH":
            continue
        for b in obj.bound_box:
            p = obj.matrix_world @ mathutils.Vector(b)
            for i in range(3):
                if p[i] < mn[i]:
                    mn[i] = p[i]
                if p[i] > mx[i]:
                    mx[i] = p[i]
    return mathutils.Vector(mn), mathutils.Vector(mx)


def transform_and_normalize(objs, rot_euler=(0.0, 0.0, 0.0), target_size=None, uniform_axis=None,
                            align_x="center", align_y="center", align_z="min"):
    """Rotate, scale, and align a set of meshes cleanly, baking transforms into vertices."""
    # 1. Apply rotation around current bounds center
    if any(abs(a) > 1e-6 for a in rot_euler):
        mn, mx = world_bounds(objs)
        ctr = (mn + mx) * 0.5
        rot_m = mathutils.Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        t_to = mathutils.Matrix.Translation(-ctr)
        t_back = mathutils.Matrix.Translation(ctr)
        m = t_back @ rot_m @ t_to
        for obj in objs:
            obj.matrix_world = m @ obj.matrix_world

    # 2. Scale
    mn, mx = world_bounds(objs)
    sz = mx - mn
    sx = sy = sz_s = 1.0
    if uniform_axis is not None and target_size is not None:
        # target_size is a float for the specified axis (0=X, 1=Y, 2=Z) or max dimension (-1)
        cur_dim = max(sz.x, sz.y, sz.z) if uniform_axis == -1 else sz[uniform_axis]
        if cur_dim > 1e-6:
            s = target_size / cur_dim
            sx = sy = sz_s = s
    elif target_size is not None:
        # Non-uniform (tx, ty, tz); None component keeps uniform scale from first specified axis
        svals = [None, None, None]
        for i in range(3):
            if target_size[i] is not None and sz[i] > 1e-6:
                svals[i] = target_size[i] / sz[i]
        fallback = next((v for v in svals if v is not None), 1.0)
        sx, sy, sz_s = [v if v is not None else fallback for v in svals]

    if abs(sx - 1.0) > 1e-5 or abs(sy - 1.0) > 1e-5 or abs(sz_s - 1.0) > 1e-5:
        ctr = (mn + mx) * 0.5
        sc_m = mathutils.Matrix.Diagonal((sx, sy, sz_s, 1.0))
        m = mathutils.Matrix.Translation(ctr) @ sc_m @ mathutils.Matrix.Translation(-ctr)
        for obj in objs:
            obj.matrix_world = m @ obj.matrix_world

    # 3. Align
    mn, mx = world_bounds(objs)
    ctr = (mn + mx) * 0.5
    aligns = [align_x, align_y, align_z]
    shift = [0.0, 0.0, 0.0]
    for i, a in enumerate(aligns):
        if a == "center":
            shift[i] = -ctr[i]
        elif a == "min":
            shift[i] = -mn[i]
        elif a == "max":
            shift[i] = -mx[i]
        elif isinstance(a, (int, float)):
            shift[i] = float(a) - ctr[i]
    t_m = mathutils.Matrix.Translation(shift)
    for obj in objs:
        obj.matrix_world = t_m @ obj.matrix_world

    # 4. Bake transforms into mesh data
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    if objs:
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def set_material_emissive(mat_name_substr, color, strength=3.0):
    for mat in bpy.data.materials:
        if mat_name_substr.lower() in mat.name.lower() and mat.use_nodes:
            for n in mat.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED":
                    if "Emission Color" in n.inputs:
                        n.inputs["Emission Color"].default_value = (*color, 1.0)
                    if "Emission Strength" in n.inputs:
                        n.inputs["Emission Strength"].default_value = strength


def tune_pbr_scalars(metallic=None, roughness=None):
    for mat in bpy.data.materials:
        if mat.use_nodes:
            for n in mat.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED":
                    if metallic is not None and not n.inputs["Metallic"].is_linked:
                        n.inputs["Metallic"].default_value = metallic
                    if roughness is not None and not n.inputs["Roughness"].is_linked:
                        n.inputs["Roughness"].default_value = roughness


def export_glb(objs, out_path):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    mn, mx = world_bounds(objs)
    sz = [round(mx[i] - mn[i], 3) for i in range(3)]
    tris = tri_count(objs)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    kb = os.path.getsize(out_path) / 1024.0
    print(f"EXPORTED {os.path.basename(out_path):26s} | {tris:5,} tris | {kb:7.1f} KB | blender_sz(X,Y,Z)={sz}")


def main():
    # 1. Sci-Fi Health Pack -> pickups/pickup_health.glb
    import_glb("elements/health_pack_asset_-_sci_fi.glb")
    objs = keep_only_meshes(lambda n: True)
    transform_and_normalize(objs, target_size=0.46, uniform_axis=-1, align_x="center", align_y="center", align_z="center")
    export_glb(objs, os.path.join(DST_PICKUPS, "pickup_health.glb"))

    # 2. Military Armor -> pickups/pickup_armor.glb (decimate 21K -> ~2.5K)
    import_glb("elements/military_armor_3d_model.glb")
    objs = keep_only_meshes(lambda n: True)
    decimate_objects(objs, 2500)
    tune_pbr_scalars(metallic=0.22, roughness=0.52)
    transform_and_normalize(objs, target_size=0.46, uniform_axis=2, align_x="center", align_y="center", align_z="center")
    export_glb(objs, os.path.join(DST_PICKUPS, "pickup_armor.glb"))

    # 3. Power Generator -> power_generator.glb
    import_glb("elements/generator.glb")
    objs = keep_only_meshes(lambda n: True)
    # Original sz=[0.597, 0.724, 0.513]; rotate 90deg Z so longer horizontal axis is X
    transform_and_normalize(objs, rot_euler=(0.0, 0.0, math.pi * 0.5),
                            target_size=1.72, uniform_axis=0, align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "power_generator.glb"))

    # 4. Control Panel -> facility_console.glb
    import_glb("elements/simple_control_panel.glb")
    objs = keep_only_meshes(lambda n: True)
    # Original sz=[1.004, 4.339, 2.892]; rotate 90deg Z so wide face (4.339) is along X
    transform_and_normalize(objs, rot_euler=(0.0, 0.0, math.pi * 0.5),
                            target_size=(1.60, None, 1.32), align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "facility_console.glb"))

    # 5. Industrial On/Off Switch -> industrial_switch.glb
    # Rotate 180deg Z so front face + lever point toward Blender -Y (= Godot +Z, facing the player).
    # Keep SwitchLever as its own mesh with origin at the hinge pivot so Godot can animate OFF -> ON!
    import_glb("elements/simple_industrial_onoff_switch.glb")
    objs = keep_only_meshes(lambda n: True)
    transform_and_normalize(objs, rot_euler=(0.0, 0.0, math.pi),
                            target_size=0.46, uniform_axis=2, align_x="center", align_y="max", align_z="center")
    panel_obj = next((o for o in objs if "panel" in o.name.lower()), None)
    lever_obj = next((o for o in objs if "switch" in o.name.lower()), None)
    if panel_obj:
        panel_obj.name = "SwitchPanel"
    if lever_obj:
        lever_obj.name = "SwitchLever"
        # Place lever origin at the hinge center (X=0, Y=front of panel ~-0.05, Z=0) so rotation.x flips cleanly
        hinge = mathutils.Vector((0.0, -0.05, 0.0))
        lever_obj.data.transform(mathutils.Matrix.Translation(-hinge))
        lever_obj.location = hinge
    export_glb(objs, os.path.join(DST_MODELS, "industrial_switch.glb"))

    # 6. Stylized Gothic Wall Torch -> wall_sconce.glb (decimate 341K -> ~2.6K)
    # Existing wall_sconce in Godot: X in [-0.22,0.22], Y in [-0.41,0.17], Z in [-0.56,0.0].
    # In Blender (Z-up -> Godot Y-up, Blender +Y -> Godot -Z): align_y="min" puts back at Blender Y=0, extending into +Y (Godot -Z)!
    import_glb("elements/stylized_gothic_wall_torch.glb")
    objs = keep_only_meshes(lambda n: True)
    decimate_objects(objs, 2600)
    transform_and_normalize(objs, target_size=0.68, uniform_axis=2, align_x="center", align_y="min", align_z="center")
    export_glb(objs, os.path.join(DST_MODELS, "wall_sconce.glb"))

    # 7. Concrete Wall Protection Barrier -> concrete_barrier.glb (decimate 240K -> ~3.2K)
    import_glb("walls/concrete_wall_protection.glb")
    objs = keep_only_meshes(lambda n: True)
    decimate_objects(objs, 3200)
    # Scale to a 2.4m wide, ~1.15m tall tactical concrete barrier (matches 1-cell cover)
    transform_and_normalize(objs, target_size=2.50, uniform_axis=0, align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "concrete_barrier.glb"))

    # 8. Fantasy Chests Pack -> crypt_chest.glb (Closed Chest1: Chest1_Chest1_0 + Chest1 1_Chest1_0)
    import_glb("elements/fantasy_chests_pack.glb")
    objs = keep_only_meshes(lambda n: n in ("Chest1_Chest1_0", "Chest1 1_Chest1_0"))
    transform_and_normalize(objs, target_size=1.18, uniform_axis=0, align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "crypt_chest.glb"))

    # 9. Modular Dungeon Props -> ritual_altar.glb, gothic_pillar.glb, iron_portcullis.glb, dungeon_candle.glb
    # 9a. Ritual Altar
    import_glb("walls/modular_dungeon_props.glb")
    objs = keep_only_meshes(lambda n: n.startswith("Altar_and_Book"))
    transform_and_normalize(objs, target_size=2.05, uniform_axis=0, align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "ritual_altar.glb"))

    # 9b. Gothic Pillar (height 4.5m exact to match h / 4.5 scaling in dungeon_builder.gd)
    import_glb("walls/modular_dungeon_props.glb")
    objs = keep_only_meshes(lambda n: n.startswith("Pillar_6"))
    transform_and_normalize(objs, target_size=(1.35, 1.35, 4.50), align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "gothic_pillar.glb"))

    # 9c. Iron Portcullis (7.8m x 4.6m to fit 3-cell gate opening)
    import_glb("walls/modular_dungeon_props.glb")
    objs = keep_only_meshes(lambda n: n.startswith("Portcullis_3"))
    transform_and_normalize(objs, target_size=(7.80, 0.36, 4.60), align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "iron_portcullis.glb"))

    # 9d. Dungeon Candle (decimate 5.6K -> ~1.2K)
    import_glb("walls/modular_dungeon_props.glb")
    objs = keep_only_meshes(lambda n: n.startswith("Candle_"))
    decimate_objects(objs, 1200)
    transform_and_normalize(objs, target_size=0.42, uniform_axis=2, align_x="center", align_y="center", align_z="min")
    export_glb(objs, os.path.join(DST_MODELS, "dungeon_candle.glb"))

    # 10. Lighting Fixtures Set 1 -> fluorescent_fixture.glb, bulkhead_lamp.glb, hanging_lamp.glb
    # 10a. LED Flat Panel -> fluorescent_fixture.glb (ceiling mounted: align_z="max" puts top at Y=0 hanging down)
    import_glb("lighting/lighting_fixtures_set_1_free.glb")
    objs = keep_only_meshes(lambda n: n.startswith("LED FLAT"))
    # Original sz=[0.303, 0.047, 0.141]; rotate 90deg X so thin axis (0.047) is Z (vertical)
    set_material_emissive("LED", (0.88, 0.96, 1.0), 4.2)
    transform_and_normalize(objs, rot_euler=(math.pi * 0.5, 0.0, 0.0),
                            target_size=(1.75, 0.42, 0.12), align_x="center", align_y="center", align_z="max")
    export_glb(objs, os.path.join(DST_MODELS, "fluorescent_fixture.glb"))

    # 10b. Bulkhead Lamp -> bulkhead_lamp.glb (decimate 115K -> ~2.0K, ceiling mounted)
    import_glb("lighting/lighting_fixtures_set_1_free.glb")
    objs = keep_only_meshes(lambda n: n.startswith("Bulkhead"))
    decimate_objects(objs, 2000)
    set_material_emissive("Bulkhead", (1.0, 0.86, 0.62), 3.6)
    transform_and_normalize(objs, rot_euler=(math.pi * 0.5, 0.0, 0.0),
                            target_size=0.68, uniform_axis=0, align_x="center", align_y="center", align_z="max")
    export_glb(objs, os.path.join(DST_MODELS, "bulkhead_lamp.glb"))

    # 10c. Hanging Lamp -> hanging_lamp.glb (decimate 21.5K -> ~2.0K, ceiling mounted)
    import_glb("lighting/lighting_fixtures_set_1_free.glb")
    objs = keep_only_meshes(lambda n: n.startswith("Hanging Lamp") or n.startswith("Curvy Holder"))
    decimate_objects(objs, 2000)
    set_material_emissive("Translucent", (1.0, 0.78, 0.45), 3.8)
    transform_and_normalize(objs, target_size=0.85, uniform_axis=2, align_x="center", align_y="center", align_z="max")
    export_glb(objs, os.path.join(DST_MODELS, "hanging_lamp.glb"))


if __name__ == "__main__":
    main()
