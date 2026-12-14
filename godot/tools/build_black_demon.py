"""
Blender 5.0 Headless Black Demon -> Skinned Biped stone_brute.glb Converter
Run: blender --background --python godot/tools/build_black_demon.py

Extracts the 816k-tri demonunwrapped.OBJ from demonunwrapped.zip,
orients facing +Y in Blender (-> -Z Godot forward), scales to ~2.40m tall,
decimates to ~20k tris preserving UVMap, computes smooth capsule-distance skin
weights for a 17-bone biped skeleton, and writes a zero-dependency skinned
glTF 2.0 binary (.glb) directly to godot/assets/models/enemies/stone_brute.glb.
"""

import bpy
import json
import math
import os
import struct
import tempfile
import zipfile
from mathutils import Matrix, Vector

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC_ZIP = os.path.join(ROOT_DIR, "models", "black-demon", "source", "demonunwrapped.zip")
OBJ_INNER = "demonunwrapped.OBJ"
OUT_GLB = os.path.join(ROOT_DIR, "assets", "models", "enemies", "stone_brute.glb")


def point_to_segment_dist(p, a, b):
    ab = b - a
    ab_len_sq = ab.length_squared
    if ab_len_sq < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab_len_sq))
    proj = a + ab * t
    return (p - proj).length


def export_skinned_glb(out_path, mesh, bone_defs, vert_joints, vert_weights):
    """Writes a clean glTF 2.0 skinned .glb (zero external dependencies).
    Blender (+X right, +Y forward, +Z up) -> glTF/Godot (+X right, +Y up, -Z forward)."""
    bin_data = bytearray()
    buffer_views = []
    accessors = []

    def pad4(buf):
        while len(buf) % 4 != 0:
            buf.append(0)

    def add_bv(raw_bytes, target=None):
        pad4(bin_data)
        off = len(bin_data)
        bin_data.extend(raw_bytes)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw_bytes)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        return len(buffer_views) - 1

    mesh.calc_loop_triangles()
    uv_layer = mesh.uv_layers.active.data if mesh.uv_layers.active else None

    positions = []
    normals = []
    uvs = []
    joints = []
    weights = []
    indices = []
    min_p = [1e9, 1e9, 1e9]
    max_p = [-1e9, -1e9, -1e9]

    for tri in mesh.loop_triangles:
        for li in tri.loops:
            loop = mesh.loops[li]
            vi = loop.vertex_index
            v = mesh.vertices[vi]
            px, py, pz = float(v.co.x), float(v.co.z), float(-v.co.y)
            n = v.normal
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
            joints.extend(vert_joints[vi])
            weights.extend(vert_weights[vi])
            indices.append(idx)

            if px < min_p[0]: min_p[0] = px
            if py < min_p[1]: min_p[1] = py
            if pz < min_p[2]: min_p[2] = pz
            if px > max_p[0]: max_p[0] = px
            if py > max_p[1]: max_p[1] = py
            if pz > max_p[2]: max_p[2] = pz

    vcount = len(positions) // 3
    pos_bv = add_bv(struct.pack(f"<{len(positions)}f", *positions), 34962)
    nrm_bv = add_bv(struct.pack(f"<{len(normals)}f", *normals), 34962)
    uv_bv = add_bv(struct.pack(f"<{len(uvs)}f", *uvs), 34962)
    jnt_bv = add_bv(struct.pack(f"<{len(joints)}H", *joints), 34962)
    wgt_bv = add_bv(struct.pack(f"<{len(weights)}f", *weights), 34962)
    idx_bv = add_bv(struct.pack(f"<{len(indices)}I", *indices), 34963)

    pos_acc = len(accessors)
    accessors.append({"bufferView": pos_bv, "componentType": 5126, "count": vcount, "type": "VEC3", "min": min_p, "max": max_p})
    nrm_acc = len(accessors)
    accessors.append({"bufferView": nrm_bv, "componentType": 5126, "count": vcount, "type": "VEC3"})
    uv_acc = len(accessors)
    accessors.append({"bufferView": uv_bv, "componentType": 5126, "count": vcount, "type": "VEC2"})
    jnt_acc = len(accessors)
    accessors.append({"bufferView": jnt_bv, "componentType": 5123, "count": vcount, "type": "VEC4"})
    wgt_acc = len(accessors)
    accessors.append({"bufferView": wgt_bv, "componentType": 5126, "count": vcount, "type": "VEC4"})
    idx_acc = len(accessors)
    accessors.append({"bufferView": idx_bv, "componentType": 5125, "count": len(indices), "type": "SCALAR"})

    nodes = [
        {"name": "Root", "children": [1, 2]},
        {"name": "BlackDemonMesh", "mesh": 0, "skin": 0},
    ]
    bone_name_to_node = {}
    bone_world_gltf = {}
    ibm_floats = []
    joint_node_indices = []

    for bname, pname, h, _t, _sg, _rb in bone_defs:
        gx, gy, gz = float(h[0]), float(h[2]), float(-h[1])
        bone_world_gltf[bname] = (gx, gy, gz)
        if pname is not None and pname in bone_world_gltf:
            px, py, pz = bone_world_gltf[pname]
            tx, ty, tz = gx - px, gy - py, gz - pz
        else:
            tx, ty, tz = gx, gy, gz
        node_idx = len(nodes)
        bone_name_to_node[bname] = node_idx
        joint_node_indices.append(node_idx)
        nodes.append({"name": bname, "translation": [tx, ty, tz]})
        ibm_floats.extend([
            1.0, 0.0, 0.0, 0.0,
            0.0, 1.0, 0.0, 0.0,
            0.0, 0.0, 1.0, 0.0,
            -gx, -gy, -gz, 1.0,
        ])

    for bname, pname, *_ in bone_defs:
        if pname is not None and pname in bone_name_to_node:
            p_idx = bone_name_to_node[pname]
            c_idx = bone_name_to_node[bname]
            nodes[p_idx].setdefault("children", []).append(c_idx)

    ibm_bv = add_bv(struct.pack(f"<{len(ibm_floats)}f", *ibm_floats))
    ibm_acc = len(accessors)
    accessors.append({"bufferView": ibm_bv, "componentType": 5126, "count": len(bone_defs), "type": "MAT4"})

    pad4(bin_data)
    gltf = {
        "asset": {"version": "2.0", "generator": "CryptsOfAshAndIron-SkinnedDemon"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": nodes,
        "meshes": [{
            "name": "BlackDemonMesh",
            "primitives": [{
                "attributes": {
                    "POSITION": pos_acc,
                    "NORMAL": nrm_acc,
                    "TEXCOORD_0": uv_acc,
                    "JOINTS_0": jnt_acc,
                    "WEIGHTS_0": wgt_acc,
                },
                "indices": idx_acc,
                "material": 0,
            }],
        }],
        "skins": [{
            "name": "DemonRig",
            "inverseBindMatrices": ibm_acc,
            "joints": joint_node_indices,
            "skeleton": joint_node_indices[0],
        }],
        "materials": [{
            "name": "BlackDemonSkin",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.22, 0.20, 0.22, 1.0],
                "metallicFactor": 0.15,
                "roughnessFactor": 0.65,
            },
        }],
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
    print(f"Exported skinned Black Demon {os.path.relpath(out_path, ROOT_DIR)} ({len(nodes)} nodes, {total_len // 1024} KB)")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    with tempfile.NamedTemporaryFile(suffix=".obj", delete=False) as tf:
        tmp_obj = tf.name
    try:
        with zipfile.ZipFile(SRC_ZIP, "r") as zf:
            with zf.open(OBJ_INNER) as src, open(tmp_obj, "wb") as dst:
                dst.write(src.read())
        bpy.ops.wm.obj_import(filepath=tmp_obj)
    finally:
        if os.path.exists(tmp_obj):
            os.remove(tmp_obj)

    bpy.context.view_layer.update()
    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    if not mesh_objs:
        raise RuntimeError("No mesh found in Black Demon OBJ!")
    obj = mesh_objs[0]

    # Raw faces -Y, Z in [-23.15, 4.68] (height 27.83) -> rotate 180 deg around Z (+Y fwd -> Godot -Z), scale to 2.40m tall
    mw = obj.matrix_world.copy()
    pts = [mw @ Vector(c) for c in obj.bound_box]
    cx = 0.5 * (min(p.x for p in pts) + max(p.x for p in pts))
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)
    raw_h = max(0.1, max_z - min_z)
    scale_f = 2.40 / raw_h

    # Center Y on feet/hips (~0.4 in raw coords) so pivot sits cleanly over the stance
    xform = (
        Matrix.Rotation(math.pi, 4, "Z")
        @ Matrix.Diagonal((scale_f, scale_f, scale_f, 1.0))
        @ Matrix.Translation(Vector((-cx, -0.4, -min_z)))
        @ mw
    )
    obj.matrix_world = Matrix.Identity(4)
    obj.data.transform(xform)

    # Decimate 816k -> ~20k tris preserving UVMap
    raw_tris = len(obj.data.polygons)
    dec = obj.modifiers.new(name="Decimate", type="DECIMATE")
    dec.ratio = min(1.0, 20000.0 / max(1, raw_tris))
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    dec_mesh = bpy.data.meshes.new_from_object(eval_obj)
    for p in dec_mesh.polygons:
        p.use_smooth = True
    dec_mesh.calc_loop_triangles()
    print(f"Decimated Black Demon: {len(dec_mesh.vertices)} verts, {len(dec_mesh.loop_triangles)} tris")

    # 17-bone Skinned Biped Skeleton (Blender +X right, +Y forward, +Z up)
    bone_defs = [
        ("DemonPelvis",    None,            ( 0.00,  0.00, 1.06), ( 0.00,  0.00, 1.24),  0, 1.10),
        ("DemonSpine",     "DemonPelvis",   ( 0.00,  0.00, 1.24), ( 0.00,  0.00, 1.48),  0, 1.15),
        ("DemonChest",     "DemonSpine",    ( 0.00,  0.00, 1.48), ( 0.00,  0.00, 1.76),  0, 1.35),
        ("DemonNeck",      "DemonChest",    ( 0.00,  0.00, 1.76), ( 0.00,  0.02, 1.90),  0, 0.95),
        ("DemonHead",      "DemonNeck",     ( 0.00,  0.02, 1.90), ( 0.00,  0.04, 2.30),  0, 1.15),

        ("DemonUpperArmL", "DemonChest",    (-0.34,  0.00, 1.66), (-0.58,  0.04, 1.34), -1, 0.95),
        ("DemonForearmL",  "DemonUpperArmL",(-0.58,  0.04, 1.34), (-0.76,  0.07, 1.06), -1, 0.90),
        ("DemonHandL",     "DemonForearmL", (-0.76,  0.07, 1.06), (-0.86,  0.08, 0.92), -1, 0.85),

        ("DemonUpperArmR", "DemonChest",    ( 0.34,  0.00, 1.66), ( 0.58,  0.04, 1.34), +1, 0.95),
        ("DemonForearmR",  "DemonUpperArmR",( 0.58,  0.04, 1.34), ( 0.76,  0.07, 1.06), +1, 0.90),
        ("DemonHandR",     "DemonForearmR", ( 0.76,  0.07, 1.06), ( 0.86,  0.08, 0.92), +1, 0.85),

        ("DemonThighL",    "DemonPelvis",   (-0.24,  0.00, 1.02), (-0.28,  0.04, 0.56), -1, 0.95),
        ("DemonShinL",     "DemonThighL",   (-0.28,  0.04, 0.56), (-0.28, -0.02, 0.12), -1, 0.90),
        ("DemonFootL",     "DemonShinL",    (-0.28, -0.02, 0.12), (-0.28,  0.14, 0.02), -1, 0.85),

        ("DemonThighR",    "DemonPelvis",   ( 0.24,  0.00, 1.02), ( 0.28,  0.04, 0.56), +1, 0.95),
        ("DemonShinR",     "DemonThighR",   ( 0.28,  0.04, 0.56), ( 0.28, -0.02, 0.12), +1, 0.90),
        ("DemonFootR",     "DemonShinR",    ( 0.28, -0.02, 0.12), ( 0.28,  0.14, 0.02), +1, 0.85),
    ]

    bone_segs = [(bi, bname, Vector(h), Vector(t), sg, rb) for bi, (bname, _p, h, t, sg, rb) in enumerate(bone_defs)]
    vert_joints = []
    vert_weights = []
    for v in dec_mesh.vertices:
        p = v.co
        wlist = []
        for bi, bname, a, b, sg, rb in bone_segs:
            if sg == -1 and p.x > 0.04:
                continue
            if sg == +1 and p.x < -0.04:
                continue
            # Keep arms from pulling torso/hips and legs from pulling arms
            if ("Arm" in bname or "Hand" in bname) and (abs(p.x) < 0.24 or p.z < 0.78):
                continue
            if ("Thigh" in bname or "Shin" in bname or "Foot" in bname) and (p.z > 1.18 or abs(p.x) > 0.48):
                continue
            if bname in ("DemonHead", "DemonNeck") and p.z < 1.68:
                continue
            # Wings/back protrusions (y < -0.22) follow Chest/Spine cleanly
            if p.y < -0.22 and ("Arm" in bname or "Hand" in bname):
                continue
            d = point_to_segment_dist(p, a, b) / rb
            w = 1.0 / ((d ** 3.8) + 0.0004)
            wlist.append((w, bi))
        wlist.sort(reverse=True)
        top = wlist[:4]
        wsum = sum(w for w, _ in top)
        j4 = [0, 0, 0, 0]
        w4 = [0.0, 0.0, 0.0, 0.0]
        if wsum > 0.0:
            for k, (w, bi) in enumerate(top):
                j4[k] = bi
                w4[k] = w / wsum
        else:
            w4[0] = 1.0
        vert_joints.append(j4)
        vert_weights.append(w4)

    export_skinned_glb(OUT_GLB, dec_mesh, bone_defs, vert_joints, vert_weights)


if __name__ == "__main__":
    build()
