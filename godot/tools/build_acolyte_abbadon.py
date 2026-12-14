"""
Blender 5.0 Headless Abbadon -> Ashen Acolyte (.glb) Converter
Run: blender --background --python godot/tools/build_acolyte_abbadon.py

Imports Abbadon_SK.fbx, strips diorama floor discs/static fireball cards,
decimates high-density bone meshes (~74k -> ~22k tris) preserving UVs,
orients facing +Y in Blender (-> -Z Godot forward), scales to ~1.92m tall,
and exports hierarchical pivots (Root -> Torso -> Head, ArmR, ArmL, Tail)
to godot/assets/models/enemies/ashen_acolyte.glb.
"""

import bpy
import bmesh
import json
import math
import os
import struct
from mathutils import Matrix, Vector

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC_FBX = os.path.join(ROOT_DIR, "models", "abbadon-the-destroyer", "source", "Abbadon_SK.fbx")
OUT_GLB = os.path.join(ROOT_DIR, "assets", "models", "enemies", "ashen_acolyte.glb")

# Map source mesh names -> (target pivot name, clean material name, decimate ratio)
KEEP_MESHES = {
    "skull_low":   ("Head",  "AB_Skull_Body", 0.36),
    "body_low":    ("Torso", "AB_Skull_Body", 0.40),
    "spine_low":   ("Torso", "AB_Spine",      0.24),
    "rib_low":     ("Torso", "AB_Rib_Pelvis", 0.30),
    "pelvis_low":  ("Torso", "AB_Rib_Pelvis", 0.40),
    "hand_low":    ("ArmR",  "AB_Cloth_Hand", 0.38),
    "cloth_1_low": ("Tail",  "AB_Cloth_Hand", 1.00),
    "cloth_2_low": ("Tail",  "AB_Cloth_Hand", 1.00),
}


def make_mat(name, base_color=(0.7, 0.7, 0.7), metallic=0.0, roughness=0.75, emission=None, emission_str=2.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_str
    return mat


def make_pivot(name, loc=(0.0, 0.0, 0.0), parent=None):
    obj = bpy.data.objects.new(name, None)
    obj.location = Vector(loc)
    bpy.context.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def export_glb_hierarchical(out_path, export_objs):
    """Pure-Python glTF 2.0 binary exporter preserving local pivots, normals, and UVs."""
    bin_data = bytearray()
    buffer_views = []
    accessors = []
    materials = []
    mat_index_map = {}
    meshes_json = []
    nodes_json = []

    def pad4(buf):
        while len(buf) % 4 != 0:
            buf.append(0)

    def add_buffer_view(raw_bytes, target=None):
        pad4(bin_data)
        offset = len(bin_data)
        bin_data.extend(raw_bytes)
        bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw_bytes)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        return len(buffer_views) - 1

    def get_mat_idx(bmat):
        key = bmat.name if bmat else "__default"
        if key in mat_index_map:
            return mat_index_map[key]
        pbr = {"baseColorFactor": [0.6, 0.6, 0.6, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.75}
        gmat = {"name": key, "pbrMetallicRoughness": pbr}
        if bmat and bmat.use_nodes:
            bsdf = bmat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bc = bsdf.inputs["Base Color"].default_value
                pbr["baseColorFactor"] = [float(bc[0]), float(bc[1]), float(bc[2]), float(bc[3])]
                pbr["metallicFactor"] = float(bsdf.inputs["Metallic"].default_value)
                pbr["roughnessFactor"] = float(bsdf.inputs["Roughness"].default_value)
                if "Emission Strength" in bsdf.inputs and bsdf.inputs["Emission Strength"].default_value > 0.01:
                    ec = bsdf.inputs["Emission Color"].default_value
                    es = float(bsdf.inputs["Emission Strength"].default_value)
                    gmat["emissiveFactor"] = [
                        min(1.0, float(ec[0]) * min(es, 1.0)),
                        min(1.0, float(ec[1]) * min(es, 1.0)),
                        min(1.0, float(ec[2]) * min(es, 1.0)),
                    ]
                    if es > 1.0:
                        gmat["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": es}}
        idx = len(materials)
        materials.append(gmat)
        mat_index_map[key] = idx
        return idx

    def build_mesh_gltf(obj):
        mesh = obj.data
        mesh.calc_loop_triangles()
        uv_layer = mesh.uv_layers.active.data if mesh.uv_layers.active else None

        positions = []
        normals = []
        uvs = []
        indices = []
        min_p = [1e9, 1e9, 1e9]
        max_p = [-1e9, -1e9, -1e9]

        for tri in mesh.loop_triangles:
            for li in tri.loops:
                loop = mesh.loops[li]
                v = mesh.vertices[loop.vertex_index]
                # Blender Z-up, +Y fwd -> glTF Y-up, -Z fwd: (x, z, -y)
                px, py, pz = float(v.co.x), float(v.co.z), float(-v.co.y)
                n = v.normal if tri.use_smooth else tri.normal
                nx, ny, nz = float(n.x), float(n.z), float(-n.y)
                nl = math.sqrt(nx * nx + ny * ny + nz * nz)
                if nl > 1e-6:
                    nx, ny, nz = nx / nl, ny / nl, nz / nl
                else:
                    nx, ny, nz = 0.0, 1.0, 0.0
                u, tv = (float(uv_layer[li].uv[0]), float(1.0 - uv_layer[li].uv[1])) if uv_layer else (0.0, 0.0)

                idx = len(positions) // 3
                positions.extend((px, py, pz))
                normals.extend((nx, ny, nz))
                uvs.extend((u, tv))
                indices.append(idx)

                if px < min_p[0]: min_p[0] = px
                if py < min_p[1]: min_p[1] = py
                if pz < min_p[2]: min_p[2] = pz
                if px > max_p[0]: max_p[0] = px
                if py > max_p[1]: max_p[1] = py
                if pz > max_p[2]: max_p[2] = pz

        if not indices:
            return None

        pos_bv = add_buffer_view(struct.pack(f"<{len(positions)}f", *positions), 34962)
        nrm_bv = add_buffer_view(struct.pack(f"<{len(normals)}f", *normals), 34962)
        uv_bv = add_buffer_view(struct.pack(f"<{len(uvs)}f", *uvs), 34962)
        idx_bv = add_buffer_view(struct.pack(f"<{len(indices)}I", *indices), 34963)

        vcount = len(positions) // 3
        pos_acc = len(accessors)
        accessors.append({"bufferView": pos_bv, "componentType": 5126, "count": vcount, "type": "VEC3", "min": min_p, "max": max_p})
        nrm_acc = len(accessors)
        accessors.append({"bufferView": nrm_bv, "componentType": 5126, "count": vcount, "type": "VEC3"})
        uv_acc = len(accessors)
        accessors.append({"bufferView": uv_bv, "componentType": 5126, "count": vcount, "type": "VEC2"})
        idx_acc = len(accessors)
        accessors.append({"bufferView": idx_bv, "componentType": 5125, "count": len(indices), "type": "SCALAR"})

        bmat = obj.data.materials[0] if len(obj.data.materials) > 0 else None
        mat_idx = get_mat_idx(bmat)

        mesh_idx = len(meshes_json)
        meshes_json.append({
            "name": obj.name,
            "primitives": [{
                "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc, "TEXCOORD_0": uv_acc},
                "indices": idx_acc,
                "material": mat_idx,
            }]
        })
        return mesh_idx

    obj_to_node_idx = {}
    for obj in export_objs:
        obj_to_node_idx[obj] = len(nodes_json)
        lx, ly, lz = float(obj.location.x), float(obj.location.y), float(obj.location.z)
        node = {
            "name": obj.name,
            "translation": [lx, lz, -ly],
        }
        if obj.type == 'MESH':
            midx = build_mesh_gltf(obj)
            if midx is not None:
                node["mesh"] = midx
        nodes_json.append(node)

    root_nodes = []
    for obj in export_objs:
        ni = obj_to_node_idx[obj]
        if obj.parent is not None and obj.parent in obj_to_node_idx:
            pi = obj_to_node_idx[obj.parent]
            nodes_json[pi].setdefault("children", []).append(ni)
        else:
            root_nodes.append(ni)

    pad4(bin_data)
    gltf = {
        "asset": {"version": "2.0", "generator": "CryptsOfAshAndIron-AbbadonAcolyte"},
        "extensionsUsed": ["KHR_materials_emissive_strength"],
        "scene": 0,
        "scenes": [{"nodes": root_nodes}],
        "nodes": nodes_json,
        "meshes": meshes_json,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_data)}],
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_data)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_data), 0x004E4942))
        f.write(bin_data)
    print(f"Exported {os.path.relpath(out_path, ROOT_DIR)} ({len(nodes_json)} nodes, {total_len // 1024} KB)")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.fbx_import(filepath=SRC_FBX)
    bpy.context.view_layer.update()

    # Collect kept source meshes and compute overall center/bounds
    kept = {}
    all_pts = []
    for obj in list(bpy.data.objects):
        if obj.type == 'MESH' and obj.name in KEEP_MESHES:
            kept[obj.name] = obj
            mw = obj.matrix_world
            for c in obj.bound_box:
                all_pts.append(mw @ Vector(c))

    if not kept:
        raise RuntimeError("No Abbadon meshes found in FBX!")

    # Compute center based on rib/spine/skull so the character is centered horizontally
    core_pts = []
    for k in ("skull_low", "rib_low", "pelvis_low", "spine_low"):
        if k in kept:
            mw = kept[k].matrix_world
            for c in kept[k].bound_box:
                core_pts.append(mw @ Vector(c))
    cx = sum(p.x for p in core_pts) / len(core_pts)
    cy = sum(p.y for p in core_pts) / len(core_pts)
    min_z = min(p.z for p in all_pts)
    max_z = max(p.z for p in all_pts)
    raw_h = max(0.1, max_z - min_z)

    # Target height ~1.92m, hovering 0.14m above ground (total top ~2.06m, matches Acolyte height 1.88m)
    scale_f = 1.92 / raw_h
    hover_z = 0.12

    # Transform: center XY, ground min_z -> hover_z, rotate 180 deg around Z so -Y faces +Y (-> Godot -Z)
    xform = (
        Matrix.Translation(Vector((0.0, 0.0, hover_z)))
        @ Matrix.Rotation(math.pi, 4, 'Z')
        @ Matrix.Diagonal((scale_f, scale_f, scale_f, 1.0))
        @ Matrix.Translation(Vector((-cx, -cy, -min_z)))
    )

    # Create clean materials
    mats = {
        "AB_Skull_Body": make_mat("AB_Skull_Body", (0.72, 0.68, 0.62), 0.0, 0.72),
        "AB_Spine":      make_mat("AB_Spine",      (0.68, 0.64, 0.58), 0.0, 0.75),
        "AB_Rib_Pelvis": make_mat("AB_Rib_Pelvis", (0.70, 0.66, 0.60), 0.0, 0.74),
        "AB_Cloth_Hand": make_mat("AB_Cloth_Hand", (0.28, 0.16, 0.18), 0.0, 0.88),
        "EyeGlow":       make_mat("EyeGlow",       (1.0, 0.18, 0.12),  0.0, 0.2, emission=(1.0, 0.22, 0.14), emission_str=3.8),
    }

    # Build clean pivot hierarchy
    root = make_pivot("Root", (0.0, 0.0, 0.0))
    torso_w = Vector((0.0, 0.0, 1.38))
    head_w = Vector((0.0, 0.06, 1.76))
    arm_r_w = Vector((0.0, 0.28, 1.62))
    arm_l_w = Vector((-0.18, 0.05, 1.60))
    tail_w = Vector((0.0, -0.05, 1.35))

    torso = make_pivot("Torso", torso_w, root)
    head = make_pivot("Head", head_w - torso_w, torso)
    arm_r = make_pivot("ArmR", arm_r_w - torso_w, torso)
    arm_l = make_pivot("ArmL", arm_l_w - torso_w, torso)
    tail = make_pivot("Tail", tail_w - torso_w, torso)

    pivots = {
        "Torso": (torso, torso_w),
        "Head":  (head,  head_w),
        "ArmR":  (arm_r, arm_r_w),
        "ArmL":  (arm_l, arm_l_w),
        "Tail":  (tail,  tail_w),
    }

    export_objs = [root, torso, head, arm_r, arm_l, tail]
    total_tris = 0

    for src_name, (piv_name, mat_name, dec_ratio) in KEEP_MESHES.items():
        if src_name not in kept:
            continue
        src_obj = kept[src_name]
        # Apply decimate cleanly if < 1.0
        if dec_ratio < 0.99:
            mod = src_obj.modifiers.new(name="Decimate", type='DECIMATE')
            mod.ratio = dec_ratio
            depsgraph = bpy.context.evaluated_depsgraph_get()
            eval_obj = src_obj.evaluated_get(depsgraph)
            new_mesh = bpy.data.meshes.new_from_object(eval_obj)
        else:
            new_mesh = src_obj.data.copy()

        piv_obj, piv_world = pivots[piv_name]
        # Bake world transform relative to pivot origin
        mat_local = Matrix.Translation(-piv_world) @ xform @ src_obj.matrix_world
        new_mesh.transform(mat_local)
        for p in new_mesh.polygons:
            p.use_smooth = True
        new_mesh.materials.clear()
        new_mesh.materials.append(mats[mat_name])
        new_mesh.calc_loop_triangles()
        total_tris += len(new_mesh.loop_triangles)

        out_obj = bpy.data.objects.new("AB_" + src_name, new_mesh)
        out_obj.parent = piv_obj
        bpy.context.collection.objects.link(out_obj)
        export_objs.append(out_obj)

    # Subtle recessed crimson-ember eyes inside the skull orbits
    if "skull_low" in kept:
        # Compute transformed skull center so eyes sit accurately inside the skull sockets
        sk_pts = [xform @ kept["skull_low"].matrix_world @ Vector(c) for c in kept["skull_low"].bound_box]
        sk_c = sum(sk_pts, Vector((0, 0, 0))) / len(sk_pts)
        sk_max_y = max(p.y for p in sk_pts)
        bm = bmesh.new()
        for sx in (-0.028, 0.028):
            eye_w = Vector((sk_c.x + sx, sk_max_y - 0.055, sk_c.z + 0.015)) - head_w
            m = Matrix.Translation(eye_w) @ Matrix.Diagonal((0.009, 0.008, 0.009, 1.0))
            bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=1.0, matrix=m)
        eye_mesh = bpy.data.meshes.new("Eyes")
        bm.to_mesh(eye_mesh)
        bm.free()
        eye_mesh.materials.append(mats["EyeGlow"])
        eye_obj = bpy.data.objects.new("Eyes", eye_mesh)
        eye_obj.parent = head
        bpy.context.collection.objects.link(eye_obj)
        export_objs.append(eye_obj)

    print(f"Total decimated Abbadon Acolyte tris: {total_tris}")
    export_glb_hierarchical(OUT_GLB, export_objs)


if __name__ == "__main__":
    build()
