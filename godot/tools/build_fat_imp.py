"""
Blender 5.0 Headless Fat Imp (bat_0_13.fbx) -> Skinned floating_imp.glb Converter
Run: blender --background --python godot/tools/build_fat_imp.py

Imports bat_0_13.fbx (6,778 tris across body, wings, eyes, teeth), scales to ~1.35m tall
(~2.5m wingspan) centered at flying hover origin, auto-rigs a 6-bone flying imp skeleton
(ImpTorso, ImpHead, ImpWingL, ImpWingTipL, ImpWingR, ImpWingTipR) for smooth bat-wing
flapping with zero seams, and exports to godot/assets/models/enemies/floating_imp.glb.
"""

import bpy
import json
import math
import os
import struct
from mathutils import Matrix, Vector

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC_FBX = os.path.join(ROOT_DIR, "models", "fat-imp", "source", "bat_0_13.fbx")
OUT_GLB = os.path.join(ROOT_DIR, "assets", "models", "enemies", "floating_imp.glb")


def point_to_segment_dist(p, a, b):
    ab = b - a
    ab_len_sq = ab.length_squared
    if ab_len_sq < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab_len_sq))
    proj = a + ab * t
    return (p - proj).length


def export_skinned_glb(out_path, mesh, bone_defs, vert_joints, vert_weights):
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
        {"name": "FatImpMesh", "mesh": 0, "skin": 0},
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
        "asset": {"version": "2.0", "generator": "CryptsOfAshAndIron-SkinnedFatImp"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": nodes,
        "meshes": [{
            "name": "FatImpMesh",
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
            "name": "ImpRig",
            "inverseBindMatrices": ibm_acc,
            "joints": joint_node_indices,
            "skeleton": joint_node_indices[0],
        }],
        "materials": [{
            "name": "FatImpSkin",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.55, 0.25, 0.22, 1.0],
                "metallicFactor": 0.05,
                "roughnessFactor": 0.72,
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
    print(f"Exported skinned Fat Imp {os.path.relpath(out_path, ROOT_DIR)} ({len(nodes)} nodes, {total_len // 1024} KB)")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.fbx_import(filepath=SRC_FBX)
    bpy.context.view_layer.update()

    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    if not mesh_objs:
        raise RuntimeError("No meshes found in fat-imp FBX!")

    # Compute combined bounds (raw already faces +Y -> Godot -Z!)
    all_pts = []
    for o in mesh_objs:
        mw = o.matrix_world
        for c in o.bound_box:
            all_pts.append(mw @ Vector(c))
    min_z = min(p.z for p in all_pts)
    max_z = max(p.z for p in all_pts)
    raw_h = max(0.1, max_z - min_z)

    # Scale to ~1.25m tall (~2.7m wingspan), hovering cleanly at z = 0.55..1.80
    scale_f = 1.25 / raw_h
    hover_z = 0.55

    # Join all parts into one clean mesh preserving UVMap
    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active

    xform = (
        Matrix.Translation(Vector((0.0, 0.0, hover_z)))
        @ Matrix.Diagonal((scale_f, scale_f, scale_f, 1.0))
        @ Matrix.Translation(Vector((0.0, 0.0, -min_z)))
        @ obj.matrix_world
    )
    obj.matrix_world = Matrix.Identity(4)
    obj.data.transform(xform)
    for p in obj.data.polygons:
        p.use_smooth = True
    obj.data.calc_loop_triangles()
    print(f"Fat Imp merged: {len(obj.data.vertices)} verts, {len(obj.data.loop_triangles)} tris")

    # 6-bone Flying Imp Skeleton (Blender +X right, +Y forward, +Z up)
    bone_defs = [
        ("ImpTorso",    None,        ( 0.00,  0.00, 1.05), ( 0.00,  0.00, 1.30),  0, 1.15),
        ("ImpHead",     "ImpTorso",  ( 0.00,  0.02, 1.30), ( 0.00,  0.08, 1.62),  0, 1.00),
        ("ImpWingL",    "ImpTorso",  (-0.26, -0.06, 1.24), (-0.82, -0.10, 1.36), -1, 1.00),
        ("ImpWingTipL", "ImpWingL",  (-0.82, -0.10, 1.36), (-1.38, -0.14, 1.22), -1, 1.00),
        ("ImpWingR",    "ImpTorso",  ( 0.26, -0.06, 1.24), ( 0.82, -0.10, 1.36), +1, 1.00),
        ("ImpWingTipR", "ImpWingR",  ( 0.82, -0.10, 1.36), ( 1.38, -0.14, 1.22), +1, 1.00),
    ]

    bone_segs = [(bi, bname, Vector(h), Vector(t), sg, rb) for bi, (bname, _p, h, t, sg, rb) in enumerate(bone_defs)]
    vert_joints = []
    vert_weights = []
    for v in obj.data.vertices:
        p = v.co
        wlist = []
        for bi, bname, a, b, sg, rb in bone_segs:
            if sg == -1 and p.x > -0.16:
                continue
            if sg == +1 and p.x < 0.16:
                continue
            if bname in ("ImpTorso", "ImpHead") and abs(p.x) > 0.42:
                continue
            d = point_to_segment_dist(p, a, b) / rb
            w = 1.0 / ((d ** 3.6) + 0.0004)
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

    export_skinned_glb(OUT_GLB, obj.data, bone_defs, vert_joints, vert_weights)


if __name__ == "__main__":
    build()
