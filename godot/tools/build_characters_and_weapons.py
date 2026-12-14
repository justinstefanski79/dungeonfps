"""
Blender 5.0 Headless Dark-Fantasy Enemy, Weapon & Pickup Sculptor
Run: blender --background --python godot/tools/build_characters_and_weapons.py

Exports 14 hierarchical .glb models (preserving named limb/part pivots for Godot animation)
using a zero-dependency pure-Python glTF 2.0 binary writer (no numpy required).
Convention: Build facing +Y in Blender -> converts to -Z (Godot forward), +Z -> +Y (up), +X -> +X (right).
"""

import bpy
import bmesh
import json
import math
import os
import struct
from mathutils import Matrix, Vector, Euler

BASE_OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets", "models"))
ENEMY_DIR = os.path.join(BASE_OUT, "enemies")
WEAPON_DIR = os.path.join(BASE_OUT, "weapons")
PICKUP_DIR = os.path.join(BASE_OUT, "pickups")
for d in (ENEMY_DIR, WEAPON_DIR, PICKUP_DIR):
    os.makedirs(d, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, base_color, metallic=0.0, roughness=0.72, emission=None, emission_str=2.2):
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


def apply_box_uv(mesh, scale=1.0):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay and ax >= az:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)
    bm.to_mesh(mesh)
    bm.free()


def make_pivot(name, loc=(0.0, 0.0, 0.0), parent=None):
    obj = bpy.data.objects.new(name, None)
    obj.location = Vector(loc)
    bpy.context.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def bm_to_obj(name, bm, mat, loc=(0.0, 0.0, 0.0), parent=None, smooth=True, uv_scale=1.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    apply_box_uv(mesh, uv_scale)
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    if parent is not None:
        obj.parent = parent
    return obj


# --- BMesh Sculpting Helpers ---

def add_ellipsoid(bm, center, radii, segs=12, rings=8, rot_euler=None):
    m = Matrix.Translation(Vector(center))
    if rot_euler is not None:
        m = m @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    m = m @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def add_box(bm, center, size, rot_euler=None, bevel=0.0):
    m = Matrix.Translation(Vector(center))
    if rot_euler is not None:
        m = m @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    m = m @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    if bevel > 0.0:
        verts = ret["verts"]
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect='EDGES', clamp_overlap=True)


def add_tapered_cyl(bm, p0, p1, r0, r1, segs=10):
    v0 = Vector(p0)
    v1 = Vector(p1)
    diff = v1 - v0
    length = diff.length
    if length < 1e-5:
        return
    mid = (v0 + v1) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(diff.normalized())
    m = Matrix.Translation(mid) @ q.to_matrix().to_4x4()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r0, radius2=r1, depth=length, matrix=m
    )


def add_curved_horn(bm, base_pos, side=1.0, length=0.45, r_base=0.055, segs=8, steps=7, sweep_y=-0.25, lift_z=0.35):
    rings = []
    for i in range(steps + 1):
        t = i / steps
        ang = t * 1.45
        cx = base_pos[0] + side * (math.sin(ang) * length * 0.72 + t * 0.08)
        cy = base_pos[1] + sweep_y * (t ** 1.4) + math.sin(t * math.pi) * 0.06
        cz = base_pos[2] + lift_z * (t ** 1.15)
        r = max(0.006, r_base * ((1.0 - t) ** 0.85))
        ring = []
        for s in range(segs):
            a = (s / segs) * math.tau
            vx = cx + math.cos(a) * r * 0.85
            vy = cy + math.sin(a) * r
            vz = cz + math.cos(a) * r * 0.45
            ring.append(bm.verts.new((vx, vy, vz)))
        rings.append(ring)
    for i in range(steps):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(rings[-1])


def add_blade(bm, base_pos, length=0.85, width=0.09, thick=0.025, direction=(0, 0, 1)):
    # Creates a diamond-cross-section tapered sword/axe blade along +Z from base_pos
    bx, by, bz = base_pos
    steps = [
        (0.0, width * 0.5, thick * 0.5),
        (length * 0.75, width * 0.42, thick * 0.45),
        (length, 0.004, 0.004),
    ]
    rings = []
    for z_off, hw, ht in steps:
        r = [
            bm.verts.new((bx - ht, by, bz + z_off)),
            bm.verts.new((bx, by + hw, bz + z_off)),
            bm.verts.new((bx + ht, by, bz + z_off)),
            bm.verts.new((bx, by - hw, bz + z_off)),
        ]
        rings.append(r)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(4):
            sn = (s + 1) % 4
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def _noise3(x, y, z, seed=0.0):
    s = seed * 1.73
    v = (
        math.sin(x * 1.9 + y * 1.3 + s) * math.cos(z * 2.1 - x * 0.8 + s)
        + 0.55 * math.sin(y * 3.7 - z * 2.9 + s * 1.4) * math.cos(x * 3.1 + y * 1.7)
        + 0.28 * math.cos(z * 6.1 + x * 4.7 - y * 3.3 + s)
    )
    return v / 1.83


def sculpt_displace(bm, amp=0.025, freq=5.5, seed=1.0, subdivs=0):
    if subdivs > 0 and len(bm.edges) > 0:
        bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=subdivs, use_grid_fill=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    for v in bm.verts:
        p = v.co
        n = _noise3(p.x * freq, p.y * freq, p.z * freq, seed)
        v.co += v.normal * (n * amp)


def add_sculpted_skull(bm, center=(0, 0, 0.13), scale=1.0, jaw_drop=0.0):
    cx, cy, cz = center
    # High-res cranium with sculpted brow ridge, indented eye sockets & nasal cavity
    m = Matrix.Translation(Vector((cx, cy - 0.01 * scale, cz + 0.02 * scale))) @ Matrix.Diagonal((0.115 * scale, 0.138 * scale, 0.128 * scale, 1.0))
    ret = bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=12, radius=1.0, matrix=m)
    for v in ret["verts"]:
        lx = (v.co.x - cx) / scale
        ly = (v.co.y - cy) / scale
        lz = (v.co.z - cz) / scale
        # Narrow temples & lower back of skull
        if lz < -0.02 and ly < 0.02:
            v.co.x = cx + lx * 0.78 * scale
        # Prominent brow ridge
        if ly > 0.06 and 0.03 < lz < 0.075:
            v.co.y += 0.022 * scale
        # Deep recessed eye orbits
        if ly > 0.055 and -0.025 < lz < 0.035 and 0.018 < abs(lx) < 0.075:
            v.co.y -= 0.036 * scale
        # Cheekbones (zygomatic arches)
        if ly > 0.03 and -0.045 < lz < -0.005 and abs(lx) > 0.055:
            v.co.x += (0.016 if lx > 0 else -0.016) * scale
            v.co.y += 0.012 * scale
        # Nasal cavity indentation
        if ly > 0.08 and -0.045 < lz < 0.005 and abs(lx) < 0.022:
            v.co.y -= 0.024 * scale

    # Upper maxilla + teeth ridge
    add_box(bm, (cx, cy + 0.072 * scale, cz - 0.055 * scale), (0.095 * scale, 0.078 * scale, 0.052 * scale), bevel=0.012 * scale)
    # Articulated mandible / lower jaw
    add_box(bm, (cx, cy + 0.068 * scale, cz - (0.105 + jaw_drop) * scale), (0.088 * scale, 0.082 * scale, 0.042 * scale), rot_euler=(jaw_drop * 1.4, 0, 0), bevel=0.010 * scale)
    # Jaw rami connecting to temples
    for sx in (-1.0, 1.0):
        add_tapered_cyl(bm, (cx + sx * 0.058 * scale, cy + 0.015 * scale, cz - 0.04 * scale),
                        (cx + sx * 0.044 * scale, cy + 0.058 * scale, cz - (0.10 + jaw_drop) * scale),
                        0.016 * scale, 0.014 * scale, 6)


def add_anatomical_ribcage(bm, z_start=0.14, count=5, width=0.18, depth=0.125):
    # Segmented thoracic spine with dorsal vertebrae bumps
    for i in range(count + 2):
        vz = z_start - 0.08 + i * 0.075
        add_ellipsoid(bm, (0, -depth * 0.52, vz), (0.042, 0.045, 0.036), 8, 6)
        add_tapered_cyl(bm, (0, -depth * 0.60, vz), (0, -depth * 0.92, vz - 0.02), 0.018, 0.006, 5)
    # Sternum plate
    add_box(bm, (0, depth * 0.78, z_start + count * 0.036), (0.052, 0.024, count * 0.068), bevel=0.006)
    # Individual curved ribs wrapping left and right
    for i in range(count):
        t = i / max(1, count - 1)
        rz = z_start + i * 0.072
        rw = width * (0.82 + 0.24 * math.sin(t * math.pi))
        rd = depth * (0.85 + 0.20 * math.sin(t * math.pi))
        for side in (-1.0, 1.0):
            pts = []
            for s in range(6):
                a = -0.35 + (s / 5.0) * (math.pi * 0.92)
                px = side * math.sin(a) * rw
                py = -math.cos(a) * rd * 0.85 + 0.015
                pz = rz - math.sin(a) * 0.022
                pts.append((px, py, pz))
            for s in range(len(pts) - 1):
                add_tapered_cyl(bm, pts[s], pts[s + 1], 0.015, 0.014, 6)


def add_webbed_wing(bone_bm, mem_bm, side=1.0, span=0.85, height=0.55):
    # Shoulder -> elbow -> wing-wrist bone spar + 4 radiating finger spars + thin scalloped membranes
    p_sh = Vector((0.0, 0.0, 0.0))
    p_el = Vector((side * span * 0.34, -0.10, height * 0.34))
    p_wr = Vector((side * span * 0.68, -0.04, height * 0.62))
    add_tapered_cyl(bone_bm, p_sh, p_el, 0.034 * span, 0.026 * span, 7)
    add_tapered_cyl(bone_bm, p_el, p_wr, 0.026 * span, 0.022 * span, 7)
    # Wing thumb claw at wrist
    add_tapered_cyl(bone_bm, p_wr, p_wr + Vector((side * 0.06, 0.08, 0.10)), 0.018 * span, 0.004, 6)

    tips = [
        Vector((side * span * 1.08, -0.10, height * 0.54)),
        Vector((side * span * 0.96, -0.14, height * 0.06)),
        Vector((side * span * 0.66, -0.13, -height * 0.30)),
        Vector((side * span * 0.26, -0.08, -height * 0.38)),
    ]
    for tip in tips:
        add_tapered_cyl(bone_bm, p_wr, tip, 0.018 * span, 0.006 * span, 6)

    # Scalloped double-sided thin membrane panels between fingers
    anchors = [p_sh + Vector((0, 0, -height * 0.26))] + list(reversed(tips))
    for i in range(len(anchors) - 1):
        a = anchors[i]
        b = anchors[i + 1]
        mid_arch = (a + b) * 0.5 + (p_wr - (a + b) * 0.5) * 0.22
        v0 = mem_bm.verts.new(p_wr)
        v1 = mem_bm.verts.new(a)
        v2 = mem_bm.verts.new(mid_arch)
        v3 = mem_bm.verts.new(b)
        mem_bm.faces.new((v0, v1, v2))
        mem_bm.faces.new((v0, v2, v3))
        # Backface slightly offset so double-sided membrane renders cleanly
        off = Vector((0, -0.012, 0))
        b0 = mem_bm.verts.new(p_wr + off)
        b1 = mem_bm.verts.new(a + off)
        b2 = mem_bm.verts.new(mid_arch + off)
        b3 = mem_bm.verts.new(b + off)
        mem_bm.faces.new((b0, b2, b1))
        mem_bm.faces.new((b0, b3, b2))


def add_chain_hang(bm, top_pos, links=4, link_h=0.09, radius=0.032):
    x, y, z = top_pos
    for i in range(links):
        cz = z - i * (link_h * 0.72)
        rot = (0, 0, math.pi * 0.5) if (i % 2 == 1) else (0, 0, 0)
        add_box(bm, (x, y, cz), (radius * 1.4, radius * 0.45, link_h), rot_euler=rot, bevel=0.006)


# --- Pure-Python Hierarchical glTF 2.0 (.glb) Exporter ---

def export_glb_hierarchical(out_path):
    """Exports the current scene preserving parent-child node hierarchy & local pivots."""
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
                # Local space Z-up -> glTF Y-up: (x, z, -y)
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

    objs = list(bpy.context.collection.objects)
    obj_to_node_idx = {}
    for obj in objs:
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
    for obj in objs:
        ni = obj_to_node_idx[obj]
        if obj.parent is not None and obj.parent in obj_to_node_idx:
            pi = obj_to_node_idx[obj.parent]
            nodes_json[pi].setdefault("children", []).append(ni)
        else:
            root_nodes.append(ni)

    pad4(bin_data)
    gltf = {
        "asset": {"version": "2.0", "generator": "CryptsOfAshAndIron-Blender5-HierGLB"},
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
    print(f"Exported {os.path.relpath(out_path, BASE_OUT)} ({len(nodes_json)} nodes, {total_len // 1024} KB)")


# ==============================================================================
# ENEMY SCULPTORS (6 Archetypes — facing +Y in Blender -> -Z in Godot)
# ==============================================================================

def build_skeleton_warrior():
    clear_scene()
    m_bone = make_mat("Bone", (0.76, 0.72, 0.62), 0.0, 0.68)
    m_iron = make_mat("DarkIron", (0.28, 0.29, 0.33), 0.85, 0.42)
    m_steel = make_mat("SteelBlade", (0.62, 0.65, 0.70), 0.92, 0.28)
    m_cloth = make_mat("TatteredCloth", (0.22, 0.10, 0.09), 0.0, 0.90)
    m_eye = make_mat("EyeGlow", (1.0, 0.35, 0.08), 0.0, 0.2, emission=(1.0, 0.38, 0.06), emission_str=4.5)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 0.92), root)

    # Anatomical ribcage, vertebrae, clavicles & sculpted pelvic girdle
    bm = bmesh.new()
    add_anatomical_ribcage(bm, z_start=0.17, count=5, width=0.185, depth=0.125)
    # Pelvis ilium wings & sacrum
    add_ellipsoid(bm, (-0.11, 0.0, 0.02), (0.095, 0.095, 0.075), 10, 8)
    add_ellipsoid(bm, (0.11, 0.0, 0.02), (0.095, 0.095, 0.075), 10, 8)
    add_box(bm, (0, -0.02, 0.01), (0.14, 0.09, 0.08), bevel=0.015)
    # Clavicles & scapulae
    add_tapered_cyl(bm, (0, 0.08, 0.50), (-0.22, 0.01, 0.50), 0.018, 0.015, 6)
    add_tapered_cyl(bm, (0, 0.08, 0.50), (0.22, 0.01, 0.50), 0.018, 0.015, 6)
    bm_to_obj("Ribcage", bm, m_bone, parent=torso)

    # Layered Gothic pauldrons, gorget & riveted waist belt
    bm = bmesh.new()
    for sx in (-1.0, 1.0):
        add_ellipsoid(bm, (sx * 0.25, 0.0, 0.51), (0.12, 0.125, 0.085), 12, 8)
        add_ellipsoid(bm, (sx * 0.29, 0.0, 0.44), (0.095, 0.105, 0.055), 10, 6)
        add_tapered_cyl(bm, (sx * 0.26, 0.0, 0.57), (sx * 0.31, -0.02, 0.65), 0.022, 0.004, 6)
    add_tapered_cyl(bm, (0, 0.01, 0.52), (0, 0.02, 0.57), 0.11, 0.095, 12)
    add_box(bm, (0, 0.02, 0.02), (0.34, 0.20, 0.065), bevel=0.012)
    bm_to_obj("Armor", bm, m_iron, parent=torso)

    # Draped tattered battle tabard with organic displacement
    bm = bmesh.new()
    add_box(bm, (0, 0.095, -0.15), (0.22, 0.028, 0.36), bevel=0.006)
    add_box(bm, (0, -0.095, -0.16), (0.24, 0.028, 0.38), bevel=0.006)
    sculpt_displace(bm, amp=0.016, freq=7.5, seed=3.1, subdivs=1)
    bm_to_obj("Loincloth", bm, m_cloth, parent=torso)

    # Sculpted Skull with recessed orbits & articulated jaw
    head = make_pivot("Head", (0, 0.02, 0.59), torso)
    bm = bmesh.new()
    add_sculpted_skull(bm, (0, 0.0, 0.13), scale=1.05, jaw_drop=0.015)
    bm_to_obj("Skull", bm, m_bone, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.044, 0.102, 0.135), (0.020, 0.014, 0.016), segs=8, rings=6)
    add_ellipsoid(bm, (0.044, 0.102, 0.135), (0.020, 0.014, 0.016), segs=8, rings=6)
    bm_to_obj("Eyes", bm, m_eye, parent=head)

    # Right Arm (humerus, elbow condyle, radius/ulna, clawed hand) + Gothic Broadsword
    arm_r = make_pivot("ArmR", (0.26, 0.0, 0.48), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0), (0.042, 0.042, 0.042), 8, 6)
    add_tapered_cyl(bm, (0, 0, 0), (0.03, 0.08, -0.27), 0.032, 0.025, 8)
    add_ellipsoid(bm, (0.03, 0.08, -0.27), (0.036, 0.036, 0.036), 8, 6)
    add_tapered_cyl(bm, (0.02, 0.08, -0.27), (0.01, 0.28, -0.34), 0.022, 0.018, 7)
    add_tapered_cyl(bm, (0.04, 0.08, -0.27), (0.03, 0.28, -0.34), 0.020, 0.016, 7)
    add_clawed_hand(bm, (0.02, 0.26, -0.34), forward_dir=(0, 1, 0), curl=0.88, scale=1.08, side=1.0)
    bm_to_obj("ArmR_Bone", bm, m_bone, parent=arm_r)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0.025, 0.16, -0.30), (0.02, 0.26, -0.335), 0.038, 0.034, 9)
    add_box(bm, (0.02, 0.32, -0.34), (0.19, 0.032, 0.032), bevel=0.008)
    add_tapered_cyl(bm, (0.02, 0.22, -0.34), (0.02, 0.32, -0.34), 0.022, 0.022, 8)
    add_ellipsoid(bm, (0.02, 0.21, -0.34), (0.034, 0.034, 0.034), 8, 6)
    bm_to_obj("SwordHilt", bm, m_iron, parent=arm_r)
    bm = bmesh.new()
    add_blade(bm, (0.02, 0.32, -0.32), length=0.86, width=0.092, thick=0.024)
    bm_to_obj("SwordBlade", bm, m_steel, parent=arm_r, smooth=False)

    # Left Arm + Clawed Hand + Iron-rimmed Battle Buckler
    arm_l = make_pivot("ArmL", (-0.26, 0.0, 0.48), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0), (0.042, 0.042, 0.042), 8, 6)
    add_tapered_cyl(bm, (0, 0, 0), (-0.04, 0.08, -0.25), 0.032, 0.025, 8)
    add_ellipsoid(bm, (-0.04, 0.08, -0.25), (0.035, 0.035, 0.035), 8, 6)
    add_tapered_cyl(bm, (-0.04, 0.08, -0.25), (-0.02, 0.27, -0.30), 0.024, 0.020, 7)
    add_clawed_hand(bm, (-0.02, 0.25, -0.30), forward_dir=(0, 1, 0), curl=0.85, scale=1.08, side=-1.0)
    bm_to_obj("ArmL_Bone", bm, m_bone, parent=arm_l)
    bm = bmesh.new()
    add_tapered_cyl(bm, (-0.03, 0.16, -0.275), (-0.02, 0.25, -0.295), 0.038, 0.034, 9)
    add_tapered_cyl(bm, (-0.06, 0.30, -0.30), (-0.06, 0.36, -0.30), 0.28, 0.25, 16)
    add_ellipsoid(bm, (-0.06, 0.37, -0.30), (0.08, 0.045, 0.08), 10, 8)
    bm_to_obj("Buckler", bm, m_iron, parent=arm_l)

    # Articulated skeletal legs with knee spikes, iron greaves & taloned feet
    for name, sx in (("LegL", -0.115), ("LegR", 0.115)):
        leg = make_pivot(name, (sx, 0, 0.90), root)
        bm_b = bmesh.new()
        bm_i = bmesh.new()
        add_ellipsoid(bm_b, (0, 0, 0), (0.045, 0.045, 0.045), 8, 6)
        add_tapered_cyl(bm_b, (0, 0, 0), (0, 0.025, -0.44), 0.038, 0.030, 8)
        add_ellipsoid(bm_b, (0, 0.03, -0.44), (0.042, 0.045, 0.042), 8, 6)
        add_tapered_cyl(bm_b, (0, 0.02, -0.44), (0, -0.02, -0.84), 0.030, 0.024, 8)
        add_tapered_cyl(bm_i, (0, 0.01, -0.48), (0, -0.01, -0.80), 0.048, 0.039, 10)
        add_tapered_cyl(bm_i, (0, 0.055, -0.44), (0, 0.125, -0.40), 0.020, 0.004, 6)
        add_taloned_foot(bm_b, bm_i, (0, -0.02, -0.84), scale=1.08)
        bm_to_obj(name + "_Mesh", bm_b, m_bone, parent=leg)
        bm_to_obj(name + "_Greave", bm_i, m_iron, parent=leg)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "skeleton_warrior.glb"))


def add_clawed_hand(bm, wrist_pos, forward_dir=(0, 1, 0), curl=0.5, scale=1.0, side=1.0):
    # Sculpted skeletal palm + 4 articulated bony fingers + opposable thumb
    wx, wy, wz = wrist_pos
    fx, fy, fz = forward_dir
    add_box(bm, (wx, wy + fy * 0.035 * scale, wz + fz * 0.035 * scale),
            (0.052 * scale, 0.058 * scale, 0.024 * scale), bevel=0.006 * scale)
    for i in range(4):
        ox = (-0.022 + i * 0.015) * scale * side
        p0 = (wx + ox, wy + fy * 0.058 * scale, wz + fz * 0.055 * scale)
        p1 = (wx + ox, wy + fy * (0.095 - curl * 0.018) * scale, wz + fz * 0.055 * scale - curl * 0.028 * scale)
        p2 = (wx + ox * 0.92, wy + fy * (0.122 - curl * 0.055) * scale, wz + fz * 0.045 * scale - curl * 0.058 * scale)
        add_tapered_cyl(bm, p0, p1, 0.0075 * scale, 0.006 * scale, 5)
        add_tapered_cyl(bm, p1, p2, 0.006 * scale, 0.002 * scale, 5)
    # Opposable thumb
    t0 = (wx - 0.026 * scale * side, wy + fy * 0.03 * scale, wz - 0.006 * scale)
    t1 = (wx - 0.044 * scale * side, wy + fy * 0.068 * scale, wz - 0.018 * scale)
    t2 = (wx - 0.032 * scale * side, wy + fy * 0.092 * scale, wz - 0.032 * scale)
    add_tapered_cyl(bm, t0, t1, 0.008 * scale, 0.006 * scale, 5)
    add_tapered_cyl(bm, t1, t2, 0.006 * scale, 0.0025 * scale, 5)


def add_taloned_foot(bm_bone, bm_iron, ankle_pos, scale=1.0):
    ax, ay, az = ankle_pos
    # Ankle condyle & arched tarsal/metatarsal bridge
    add_ellipsoid(bm_bone, (ax, ay, az), (0.036 * scale, 0.036 * scale, 0.034 * scale), 8, 6)
    add_tapered_cyl(bm_bone, (ax, ay - 0.01 * scale, az), (ax, ay + 0.075 * scale, az - 0.048 * scale),
                    0.034 * scale, 0.032 * scale, 7)
    # Rear heel & curved dewclaw spur
    add_tapered_cyl(bm_bone, (ax, ay - 0.01 * scale, az - 0.01 * scale),
                    (ax, ay - 0.078 * scale, az - 0.050 * scale), 0.022 * scale, 0.005 * scale, 6)
    # 3 splayed articulated forward talons
    for ox, oy_ext in ((-0.032, 0.0), (0.0, 0.022), (0.032, 0.0)):
        k0 = (ax + ox * scale, ay + 0.065 * scale, az - 0.044 * scale)
        k1 = (ax + ox * 1.35 * scale, ay + (0.125 + oy_ext) * scale, az - 0.050 * scale)
        k2 = (ax + ox * 1.45 * scale, ay + (0.178 + oy_ext) * scale, az - 0.064 * scale)
        add_tapered_cyl(bm_bone, k0, k1, 0.014 * scale, 0.011 * scale, 6)
        add_tapered_cyl(bm_iron, k1, k2, 0.011 * scale, 0.002 * scale, 6)


def build_bone_archer():
    clear_scene()
    m_bone = make_mat("Bone", (0.70, 0.66, 0.56), 0.0, 0.70)
    m_hood = make_mat("DarkCloak", (0.11, 0.13, 0.13), 0.0, 0.88)
    m_iron = make_mat("DarkIron", (0.24, 0.25, 0.30), 0.85, 0.40)
    m_horn = make_mat("DemonHorn", (0.16, 0.12, 0.11), 0.12, 0.45)
    m_bow = make_mat("BowWood", (0.26, 0.16, 0.10), 0.0, 0.65)
    m_glow = make_mat("ArrowGlow", (0.25, 0.98, 0.48), 0.0, 0.2, emission=(0.20, 1.0, 0.42), emission_str=5.2)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 0.94), root)

    # Anatomical ribcage + jagged demonic spine crests
    bm = bmesh.new()
    add_anatomical_ribcage(bm, z_start=0.16, count=5, width=0.175, depth=0.115)
    add_ellipsoid(bm, (-0.10, 0.0, 0.02), (0.085, 0.085, 0.068), 10, 8)
    add_ellipsoid(bm, (0.10, 0.0, 0.02), (0.085, 0.085, 0.068), 10, 8)
    bm_to_obj("Ribs", bm, m_bone, parent=torso)

    # Tattered demonic ranger mantle (open-front split cloak so running legs & knees are clearly visible)
    bm = bmesh.new()
    # Draped shoulder cowl & upper mantle
    add_ellipsoid(bm, (0, 0.0, 0.49), (0.29, 0.19, 0.10), 14, 8)
    # Flowing tattered back cape panel
    add_tapered_cyl(bm, (0, -0.15, -0.28), (0, -0.09, 0.48), 0.24, 0.17, 10)
    # Split left & right hip/flank cloak tails (leaving front thighs & knees open)
    add_tapered_cyl(bm, (-0.19, -0.06, -0.18), (-0.17, -0.02, 0.44), 0.095, 0.085, 8)
    add_tapered_cyl(bm, (0.19, -0.06, -0.18), (0.17, -0.02, 0.44), 0.095, 0.085, 8)
    sculpt_displace(bm, amp=0.024, freq=6.5, seed=7.4, subdivs=1)
    bm_to_obj("Cloak", bm, m_hood, parent=torso)

    # Spiked dark-iron demonic pauldrons & waist harness
    bm = bmesh.new()
    for sx in (-1.0, 1.0):
        add_ellipsoid(bm, (sx * 0.24, 0.0, 0.50), (0.11, 0.12, 0.075), 10, 8)
        add_tapered_cyl(bm, (sx * 0.25, -0.02, 0.55), (sx * 0.36, -0.08, 0.72), 0.026, 0.004, 6)
        add_tapered_cyl(bm, (sx * 0.21, 0.04, 0.54), (sx * 0.28, 0.08, 0.65), 0.018, 0.003, 6)
    add_box(bm, (0, 0.01, 0.02), (0.31, 0.19, 0.058), bevel=0.01)
    bm_to_obj("Armor", bm, m_iron, parent=torso)

    # Barbed quiver with fletched arrows
    bm = bmesh.new()
    add_tapered_cyl(bm, (0.07, -0.17, 0.10), (0.16, -0.20, 0.56), 0.050, 0.062, 10)
    for ox, oy in ((-0.02, 0.01), (0.02, -0.01), (0.0, 0.025)):
        add_tapered_cyl(bm, (0.15 + ox, -0.19 + oy, 0.50), (0.18 + ox, -0.22 + oy, 0.76), 0.009, 0.009, 6)
    bm_to_obj("Quiver", bm, m_bow, parent=torso)

    # Demonic Horned Hooded Skull
    head = make_pivot("Head", (0, 0.04, 0.58), torso)
    bm = bmesh.new()
    add_sculpted_skull(bm, (0, 0.01, 0.12), scale=0.98, jaw_drop=0.022)
    bm_to_obj("Skull", bm, m_bone, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, -0.025, 0.15), (0.15, 0.168, 0.172), 16, 10)
    add_tapered_cyl(bm, (0, -0.08, 0.24), (0, -0.28, 0.10), 0.11, 0.02, 10)
    sculpt_displace(bm, amp=0.016, freq=8.0, seed=9.2)
    bm_to_obj("Hood", bm, m_hood, parent=head)
    # Curved demon horns piercing straight through the hood
    bm = bmesh.new()
    add_curved_horn(bm, (-0.085, 0.03, 0.22), side=-1.0, length=0.38, r_base=0.038, sweep_y=-0.22, lift_z=0.30)
    add_curved_horn(bm, (0.085, 0.03, 0.22), side=1.0, length=0.38, r_base=0.038, sweep_y=-0.22, lift_z=0.30)
    bm_to_obj("Horns", bm, m_horn, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.04, 0.104, 0.125), (0.020, 0.015, 0.017), 8, 6)
    add_ellipsoid(bm, (0.04, 0.104, 0.125), (0.020, 0.015, 0.017), 8, 6)
    bm_to_obj("Eyes", bm, m_glow, parent=head)

    # Left Arm with elbow joint, bracer, clawed gripping hand & demonic horned recurve bow
    arm_l = make_pivot("ArmL", (-0.23, 0.02, 0.46), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0), (0.036, 0.036, 0.036), 8, 6)
    add_tapered_cyl(bm, (0, 0, 0), (0.01, 0.19, -0.06), 0.028, 0.022, 8)
    add_ellipsoid(bm, (0.01, 0.19, -0.06), (0.032, 0.032, 0.032), 8, 6)
    add_tapered_cyl(bm, (0.005, 0.19, -0.06), (0.015, 0.39, -0.04), 0.021, 0.017, 7)
    add_tapered_cyl(bm, (0.022, 0.19, -0.06), (0.028, 0.39, -0.04), 0.018, 0.015, 7)
    add_clawed_hand(bm, (0.02, 0.39, -0.04), forward_dir=(0, 1, 0), curl=0.82, scale=1.05, side=-1.0)
    bm_to_obj("ArmL_Bone", bm, m_bone, parent=arm_l)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0.015, 0.28, -0.05), (0.02, 0.38, -0.042), 0.036, 0.032, 9)
    bm_to_obj("ArmL_Bracer", bm, m_iron, parent=arm_l)
    bm = bmesh.new()
    pts = [
        (0.02, 0.24, -0.70), (0.02, 0.39, -0.48), (0.02, 0.49, -0.22),
        (0.02, 0.46, 0.0), (0.02, 0.49, 0.22), (0.02, 0.39, 0.48), (0.02, 0.24, 0.70)
    ]
    for i in range(len(pts) - 1):
        add_tapered_cyl(bm, pts[i], pts[i + 1], 0.022, 0.018, 8)
    # Horned bone tips on bow
    add_tapered_cyl(bm, pts[0], (0.02, 0.14, -0.80), 0.018, 0.004, 6)
    add_tapered_cyl(bm, pts[-1], (0.02, 0.14, 0.80), 0.018, 0.004, 6)
    add_tapered_cyl(bm, pts[0], (0.02, 0.16, -0.03), 0.005, 0.005, 5)
    add_tapered_cyl(bm, (0.02, 0.16, -0.03), pts[-1], 0.005, 0.005, 5)
    bm_to_obj("Longbow", bm, m_bow, parent=arm_l)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0.03, 0.16, -0.03), (0.03, 0.80, -0.03), 0.010, 0.016, 6)
    bm_to_obj("NockedArrow", bm, m_glow, parent=arm_l)

    # Right draw arm with elbow joint, bracer & clawed drawing hand
    arm_r = make_pivot("ArmR", (0.23, 0.02, 0.46), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0), (0.036, 0.036, 0.036), 8, 6)
    add_tapered_cyl(bm, (0, 0, 0), (0.05, 0.14, -0.08), 0.028, 0.022, 8)
    add_ellipsoid(bm, (0.05, 0.14, -0.08), (0.032, 0.032, 0.032), 8, 6)
    add_tapered_cyl(bm, (0.05, 0.14, -0.08), (-0.08, 0.24, -0.04), 0.022, 0.017, 8)
    add_clawed_hand(bm, (-0.08, 0.24, -0.04), forward_dir=(0, 1, 0), curl=0.65, scale=1.05, side=1.0)
    bm_to_obj("ArmR_Bone", bm, m_bone, parent=arm_r)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0.01, 0.18, -0.065), (-0.06, 0.23, -0.045), 0.035, 0.031, 9)
    bm_to_obj("ArmR_Bracer", bm, m_iron, parent=arm_r)

    # Articulated 3-joint demonic legs: Hip (LegL/R) -> Knee (KneeL/R) -> Ankle (FootL/R)
    for side_tag, sx in (("L", -0.11), ("R", 0.11)):
        leg_name = "Leg" + side_tag
        knee_name = "Knee" + side_tag
        foot_name = "Foot" + side_tag

        leg = make_pivot(leg_name, (sx, 0, 0.92), root)
        bm_thigh = bmesh.new()
        add_ellipsoid(bm_thigh, (0, 0, 0), (0.042, 0.042, 0.042), 8, 6)
        add_tapered_cyl(bm_thigh, (0, 0, 0), (0, 0.03, -0.44), 0.036, 0.028, 8)
        bm_to_obj(leg_name + "_Thigh", bm_thigh, m_bone, parent=leg)

        knee = make_pivot(knee_name, (0, 0.03, -0.44), leg)
        bm_shin = bmesh.new()
        bm_greave = bmesh.new()
        add_ellipsoid(bm_shin, (0, 0.005, 0.0), (0.038, 0.040, 0.038), 8, 6)
        add_tapered_cyl(bm_shin, (0, 0.0, 0.0), (0, -0.055, -0.40), 0.028, 0.022, 8)
        # Jagged iron greave & forward knee spur
        add_tapered_cyl(bm_greave, (0, -0.01, -0.04), (0, -0.045, -0.36), 0.042, 0.035, 9)
        add_tapered_cyl(bm_greave, (0, 0.025, 0.0), (0, 0.095, 0.04), 0.018, 0.003, 6)
        bm_to_obj(knee_name + "_Shin", bm_shin, m_bone, parent=knee)
        bm_to_obj(knee_name + "_Armor", bm_greave, m_iron, parent=knee)

        foot = make_pivot(foot_name, (0, -0.055, -0.40), knee)
        bm_fb = bmesh.new()
        bm_fi = bmesh.new()
        add_taloned_foot(bm_fb, bm_fi, (0, 0, 0), scale=1.05)
        bm_to_obj(foot_name + "_Bone", bm_fb, m_bone, parent=foot)
        bm_to_obj(foot_name + "_Talons", bm_fi, m_iron, parent=foot)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "bone_archer.glb"))


def build_stone_brute():
    clear_scene()
    m_stone = make_mat("GraniteFlesh", (0.34, 0.32, 0.30), 0.08, 0.88)
    m_iron = make_mat("ShackleIron", (0.22, 0.23, 0.26), 0.85, 0.45)
    m_magma = make_mat("MagmaCrack", (1.0, 0.42, 0.08), 0.0, 0.2, emission=(1.0, 0.38, 0.05), emission_str=4.8)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 1.05), root)

    # Heavily sculpted craggy granite torso & asymmetrical shoulder boulders
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0.44), (0.48, 0.34, 0.46), 16, 12)
    add_ellipsoid(bm, (-0.42, -0.05, 0.78), (0.32, 0.29, 0.26), 14, 10)
    add_ellipsoid(bm, (0.44, -0.03, 0.83), (0.34, 0.30, 0.29), 14, 10)
    add_ellipsoid(bm, (0, -0.22, 0.76), (0.36, 0.22, 0.26), 12, 8)
    add_ellipsoid(bm, (0, 0, -0.04), (0.36, 0.25, 0.18), 12, 8)
    sculpt_displace(bm, amp=0.055, freq=4.2, seed=11.3, subdivs=1)
    bm_to_obj("StoneTorso", bm, m_stone, parent=torso)

    # Recessed glowing magma fissures across chest & back
    bm = bmesh.new()
    add_box(bm, (0, 0.30, 0.50), (0.36, 0.05, 0.08), rot_euler=(0, 0.12, 0), bevel=0.01)
    add_box(bm, (-0.06, 0.30, 0.32), (0.10, 0.05, 0.34), rot_euler=(0, -0.18, 0), bevel=0.01)
    add_box(bm, (0.14, 0.28, 0.38), (0.16, 0.05, 0.06), rot_euler=(0, 0.45, 0))
    bm_to_obj("MagmaCore", bm, m_magma, parent=torso)

    # Iron neck collar & dangling broken chain links
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0.06, 0.76), (0, 0.08, 0.88), 0.28, 0.25, 14)
    add_chain_hang(bm, (-0.22, 0.24, 0.74), links=4, link_h=0.10, radius=0.036)
    add_chain_hang(bm, (0.24, 0.22, 0.72), links=3, link_h=0.10, radius=0.036)
    bm_to_obj("NeckCollar", bm, m_iron, parent=torso)

    # Craggy golem head with heavy overhang brow & sunken magma eyes
    head = make_pivot("Head", (0, 0.20, 0.82), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.04, 0.14), (0.20, 0.21, 0.21), 14, 10)
    add_box(bm, (0, 0.18, 0.23), (0.32, 0.12, 0.08), bevel=0.025)
    add_box(bm, (0, 0.14, 0.01), (0.24, 0.16, 0.10), bevel=0.025)
    sculpt_displace(bm, amp=0.032, freq=6.0, seed=14.7)
    bm_to_obj("StoneHead", bm, m_stone, parent=head)
    bm = bmesh.new()
    add_box(bm, (-0.075, 0.21, 0.16), (0.065, 0.025, 0.032))
    add_box(bm, (0.075, 0.21, 0.16), (0.065, 0.025, 0.032))
    bm_to_obj("Eyes", bm, m_magma, parent=head)

    # Massive craggy arms + shackled wrists + hanging chains
    for name, sx in (("ArmL", -0.58), ("ArmR", 0.58)):
        arm = make_pivot(name, (sx, 0.02, 0.68), torso)
        bm = bmesh.new()
        add_ellipsoid(bm, (0, 0, -0.05), (0.20, 0.19, 0.22), 12, 8)
        add_tapered_cyl(bm, (0, 0, -0.08), (sx * 0.14, 0.08, -0.52), 0.17, 0.21, 10)
        add_ellipsoid(bm, (sx * 0.16, 0.14, -0.78), (0.21, 0.22, 0.23), 12, 10)
        sculpt_displace(bm, amp=0.038, freq=5.2, seed=19.0 + sx * 3.0)
        bm_to_obj(name + "_Stone", bm, m_stone, parent=arm)
        bm = bmesh.new()
        add_tapered_cyl(bm, (sx * 0.14, 0.10, -0.58), (sx * 0.14, 0.10, -0.44), 0.23, 0.23, 12)
        add_chain_hang(bm, (sx * 0.30, 0.10, -0.52), links=4, link_h=0.09, radius=0.032)
        bm_to_obj(name + "_Shackle", bm, m_iron, parent=arm)

    for name, sx in (("LegL", -0.25), ("LegR", 0.25)):
        leg = make_pivot(name, (sx, 0, 1.02), root)
        bm = bmesh.new()
        add_ellipsoid(bm, (0, 0.02, -0.22), (0.22, 0.22, 0.28), 12, 8)
        add_tapered_cyl(bm, (0, 0.02, -0.32), (0, 0.02, -0.92), 0.19, 0.22, 10)
        add_box(bm, (0, 0.10, -0.94), (0.30, 0.42, 0.16), bevel=0.04)
        sculpt_displace(bm, amp=0.032, freq=5.0, seed=25.0 + sx * 2.0)
        bm_to_obj(name + "_Stone", bm, m_stone, parent=leg)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "stone_brute.glb"))


def build_crypt_hound():
    clear_scene()
    m_hide = make_mat("FlayedHide", (0.26, 0.11, 0.10), 0.05, 0.58)
    m_bone = make_mat("SpikesBone", (0.72, 0.68, 0.58), 0.0, 0.65)
    m_eye = make_mat("HoundEye", (1.0, 0.18, 0.06), 0.0, 0.2, emission=(1.0, 0.20, 0.05), emission_str=5.0)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 0.56), root)

    # Lean muscular quadruped torso with tucked waist & shoulder blades
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.18, 0.05), (0.21, 0.30, 0.22), 14, 10)
    add_ellipsoid(bm, (0, -0.10, 0.03), (0.14, 0.20, 0.14), 12, 8)
    add_ellipsoid(bm, (0, -0.28, 0.04), (0.17, 0.22, 0.16), 12, 8)
    sculpt_displace(bm, amp=0.018, freq=7.5, seed=31.2)
    bm_to_obj("Body", bm, m_hide, parent=torso)

    # Exposed dorsal spine crests & rib ridges
    bm = bmesh.new()
    for i in range(6):
        add_tapered_cyl(bm, (0, 0.34 - i * 0.13, 0.17), (0, 0.24 - i * 0.13, 0.34 - i * 0.015), 0.032, 0.004, 6)
    for side in (-1.0, 1.0):
        for i in range(4):
            add_tapered_cyl(bm, (side * 0.17, 0.26 - i * 0.09, 0.10), (side * 0.14, 0.24 - i * 0.09, -0.08), 0.016, 0.012, 5)
    bm_to_obj("Spines", bm, m_bone, parent=torso)

    # Predatory horned canine skull with snarling jaw & exposed fangs
    head = make_pivot("Head", (0, 0.44, 0.12), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.09, 0.05), (0.135, 0.175, 0.125), 14, 10)
    add_box(bm, (0, 0.28, 0.01), (0.12, 0.23, 0.08), bevel=0.024)
    # Snarling lower jaw
    add_box(bm, (0, 0.26, -0.065), (0.105, 0.20, 0.048), rot_euler=(0.18, 0, 0), bevel=0.014)
    # Curved fangs
    for sx in (-0.042, 0.042):
        add_tapered_cyl(bm, (sx, 0.36, -0.02), (sx, 0.37, -0.085), 0.012, 0.002, 5)
        add_tapered_cyl(bm, (sx * 0.85, 0.34, -0.055), (sx * 0.85, 0.35, -0.005), 0.010, 0.002, 5)
    # Swept skull horns
    add_curved_horn(bm, (-0.08, 0.02, 0.12), side=-1.0, length=0.22, r_base=0.028, sweep_y=-0.20, lift_z=0.14)
    add_curved_horn(bm, (0.08, 0.02, 0.12), side=1.0, length=0.22, r_base=0.028, sweep_y=-0.20, lift_z=0.14)
    bm_to_obj("Skull", bm, m_bone, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.068, 0.20, 0.075), (0.022, 0.022, 0.018), 8, 6)
    add_ellipsoid(bm, (0.068, 0.20, 0.075), (0.022, 0.022, 0.018), 8, 6)
    bm_to_obj("Eyes", bm, m_eye, parent=head)

    tail = make_pivot("Tail", (0, -0.46, 0.06), torso)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, 0), (0, -0.24, 0.06), 0.042, 0.024, 7)
    add_tapered_cyl(bm, (0, -0.24, 0.06), (0, -0.46, 0.20), 0.024, 0.007, 7)
    bm_to_obj("TailMesh", bm, m_hide, parent=tail)

    # Digitigrade muscular legs with bone claws
    for name, loc in (("ArmL", (-0.17, 0.26, 0.50)), ("ArmR", (0.17, 0.26, 0.50)),
                      ("LegL", (-0.16, -0.32, 0.50)), ("LegR", (0.16, -0.32, 0.50))):
        limb = make_pivot(name, loc, root)
        bm = bmesh.new()
        add_ellipsoid(bm, (0, 0, -0.06), (0.075, 0.09, 0.11), 8, 6)
        add_tapered_cyl(bm, (0, 0, -0.06), (0, -0.06, -0.27), 0.058, 0.038, 8)
        add_tapered_cyl(bm, (0, -0.06, -0.27), (0, 0.05, -0.48), 0.038, 0.028, 8)
        add_box(bm, (0, 0.08, -0.48), (0.085, 0.14, 0.042), bevel=0.01)
        bm_to_obj(name + "_Mesh", bm, m_hide, parent=limb)
        bm = bmesh.new()
        for cx in (-0.026, 0.0, 0.026):
            add_tapered_cyl(bm, (cx, 0.14, -0.48), (cx, 0.20, -0.50), 0.009, 0.002, 5)
        bm_to_obj(name + "_Claws", bm, m_bone, parent=limb)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "crypt_hound.glb"))


def build_floating_imp():
    clear_scene()
    m_skin = make_mat("ImpSkin", (0.48, 0.12, 0.10), 0.05, 0.58)
    m_wing = make_mat("WingMembrane", (0.20, 0.07, 0.09), 0.0, 0.72)
    m_horn = make_mat("ImpHorn", (0.14, 0.12, 0.13), 0.1, 0.48)
    m_fire = make_mat("HellfireOrb", (1.0, 0.52, 0.10), 0.0, 0.1, emission=(1.0, 0.45, 0.08), emission_str=5.8)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 1.35), root)

    # Gargoyle-like muscular demonic torso + sinuous barbed tail
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.02, 0.18), (0.22, 0.17, 0.24), 14, 10)
    add_ellipsoid(bm, (-0.10, 0.11, 0.24), (0.11, 0.09, 0.09), 10, 8)
    add_ellipsoid(bm, (0.10, 0.11, 0.24), (0.11, 0.09, 0.09), 10, 8)
    add_tapered_cyl(bm, (0, -0.02, 0.0), (0, -0.08, -0.34), 0.12, 0.055, 10)
    add_tapered_cyl(bm, (0, -0.08, -0.34), (0, 0.06, -0.62), 0.055, 0.015, 8)
    sculpt_displace(bm, amp=0.014, freq=8.0, seed=41.5)
    bm_to_obj("ImpBody", bm, m_skin, parent=torso)

    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.18, 0.20), (0.07, 0.025, 0.09), 10, 8)
    bm_to_obj("Sigil", bm, m_fire, parent=torso)

    # Horned demonic head with brow ridges & fang snarl
    head = make_pivot("Head", (0, 0.05, 0.41), torso)
    bm = bmesh.new()
    add_sculpted_skull(bm, (0, 0.01, 0.13), scale=1.08, jaw_drop=0.02)
    sculpt_displace(bm, amp=0.008, freq=10.0, seed=44.0)
    bm_to_obj("ImpHead", bm, m_skin, parent=head)
    bm = bmesh.new()
    add_curved_horn(bm, (-0.09, 0.0, 0.24), side=-1.0, length=0.34, r_base=0.042, sweep_y=-0.20, lift_z=0.26)
    add_curved_horn(bm, (0.09, 0.0, 0.24), side=1.0, length=0.34, r_base=0.042, sweep_y=-0.20, lift_z=0.26)
    bm_to_obj("Horns", bm, m_horn, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.048, 0.125, 0.145), (0.024, 0.016, 0.020), 8, 6)
    add_ellipsoid(bm, (0.048, 0.125, 0.145), (0.024, 0.016, 0.020), 8, 6)
    bm_to_obj("Eyes", bm, m_fire, parent=head)

    # True bone-ribbed scalloped bat wings
    for name, side in (("WingL", -1.0), ("WingR", 1.0)):
        wing = make_pivot(name, (side * 0.15, -0.11, 0.26), torso)
        bm_b = bmesh.new()
        bm_m = bmesh.new()
        add_webbed_wing(bm_b, bm_m, side=side, span=0.82, height=0.52)
        bm_to_obj(name + "_Spars", bm_b, m_horn, parent=wing)
        bm_to_obj(name + "_Membrane", bm_m, m_wing, parent=wing)

    # Clawed demon arms cradling hellfire orb
    for name, side in (("ArmL", -1.0), ("ArmR", 1.0)):
        arm = make_pivot(name, (side * 0.22, 0.05, 0.28), torso)
        bm = bmesh.new()
        add_tapered_cyl(bm, (0, 0, 0), (side * 0.04, 0.14, -0.14), 0.045, 0.035, 8)
        add_tapered_cyl(bm, (side * 0.04, 0.14, -0.14), (side * -0.08, 0.34, -0.10), 0.035, 0.024, 8)
        for c in (-0.02, 0.0, 0.02):
            add_tapered_cyl(bm, (side * -0.08, 0.34, -0.10 + c), (side * -0.11, 0.42, -0.11 + c), 0.008, 0.002, 5)
        bm_to_obj(name + "_Mesh", bm, m_skin, parent=arm)

    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.44, 0.16), (0.10, 0.10, 0.10), 12, 8)
    bm_to_obj("FireOrb", bm, m_fire, parent=torso)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "floating_imp.glb"))


def build_pit_fiend():
    clear_scene()
    m_skin = make_mat("FiendHide", (0.34, 0.07, 0.06), 0.12, 0.54)
    m_armor = make_mat("ObsidianArmor", (0.11, 0.10, 0.15), 0.84, 0.30)
    m_wing = make_mat("WingMembrane", (0.16, 0.05, 0.07), 0.0, 0.72)
    m_horn = make_mat("DemonHorn", (0.18, 0.14, 0.12), 0.15, 0.45)
    m_molten = make_mat("MoltenCore", (1.0, 0.32, 0.04), 0.0, 0.15, emission=(1.0, 0.35, 0.05), emission_str=5.8)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 1.38), root)

    # Heavily muscled demon-lord torso with pectoral plates & dorsal spine
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0.58), (0.56, 0.38, 0.58), 16, 12)
    add_ellipsoid(bm, (-0.28, 0.24, 0.74), (0.28, 0.22, 0.22), 12, 8)
    add_ellipsoid(bm, (0.28, 0.24, 0.74), (0.28, 0.22, 0.22), 12, 8)
    add_ellipsoid(bm, (0, 0, 0.04), (0.44, 0.30, 0.22), 12, 8)
    sculpt_displace(bm, amp=0.032, freq=4.5, seed=55.1)
    bm_to_obj("FiendTorso", bm, m_skin, parent=torso)

    # Layered obsidian warlord pauldrons, spikes, rib-cage harness & belt
    bm = bmesh.new()
    for sx in (-1.0, 1.0):
        add_ellipsoid(bm, (sx * 0.66, 0.0, 0.96), (0.34, 0.30, 0.26), 14, 10)
        add_ellipsoid(bm, (sx * 0.74, 0.0, 0.80), (0.26, 0.24, 0.16), 12, 8)
        add_tapered_cyl(bm, (sx * 0.72, 0.0, 1.10), (sx * 0.96, -0.06, 1.50), 0.085, 0.008, 8)
        add_tapered_cyl(bm, (sx * 0.54, 0.14, 1.12), (sx * 0.66, 0.22, 1.38), 0.055, 0.006, 7)
    add_box(bm, (0, 0.0, 0.04), (0.92, 0.62, 0.18), bevel=0.04)
    # Dorsal obsidian spine blades
    for i in range(4):
        add_tapered_cyl(bm, (0, -0.34, 0.28 + i * 0.22), (0, -0.58, 0.36 + i * 0.22), 0.06, 0.008, 6)
    bm_to_obj("FiendArmor", bm, m_armor, parent=torso)

    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.36, 0.58), (0.22, 0.08, 0.26), 12, 8)
    bm_to_obj("MoltenChest", bm, m_molten, parent=torso)

    # Horned Demon-Lord Head with double ram horns, brow spikes & lower tusks
    head = make_pivot("Head", (0, 0.18, 1.12), torso)
    bm = bmesh.new()
    add_sculpted_skull(bm, (0, 0.06, 0.22), scale=1.95, jaw_drop=0.04)
    sculpt_displace(bm, amp=0.016, freq=7.0, seed=61.0)
    bm_to_obj("FiendHead", bm, m_skin, parent=head)
    bm = bmesh.new()
    add_curved_horn(bm, (-0.16, 0.02, 0.36), side=-1.0, length=0.78, r_base=0.092, sweep_y=-0.30, lift_z=0.58)
    add_curved_horn(bm, (0.16, 0.02, 0.36), side=1.0, length=0.78, r_base=0.092, sweep_y=-0.30, lift_z=0.58)
    # Secondary lower crown horns & tusks
    add_curved_horn(bm, (-0.14, 0.06, 0.28), side=-1.0, length=0.38, r_base=0.048, sweep_y=-0.12, lift_z=0.14)
    add_curved_horn(bm, (0.14, 0.06, 0.28), side=1.0, length=0.38, r_base=0.048, sweep_y=-0.12, lift_z=0.14)
    for sx in (-0.09, 0.09):
        add_tapered_cyl(bm, (sx, 0.24, 0.04), (sx * 1.15, 0.29, 0.15), 0.026, 0.004, 6)
    bm_to_obj("FiendHorns", bm, m_horn, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.09, 0.26, 0.24), (0.045, 0.03, 0.03), 8, 6)
    add_ellipsoid(bm, (0.09, 0.26, 0.24), (0.045, 0.03, 0.03), 8, 6)
    bm_to_obj("Eyes", bm, m_molten, parent=head)

    # Massive bone-ribbed demonic wings
    for name, side in (("WingL", -1.0), ("WingR", 1.0)):
        wing = make_pivot(name, (side * 0.30, -0.30, 0.86), torso)
        bm_b = bmesh.new()
        bm_m = bmesh.new()
        add_webbed_wing(bm_b, bm_m, side=side, span=1.65, height=1.12)
        bm_to_obj(name + "_Spars", bm_b, m_horn, parent=wing)
        bm_to_obj(name + "_Membrane", bm_m, m_wing, parent=wing)

    # Right Arm + Obsidian Warlord Cleaver
    arm_r = make_pivot("ArmR", (0.70, 0.06, 0.84), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0.04, 0.05, -0.18), (0.19, 0.18, 0.26), 12, 8)
    add_tapered_cyl(bm, (0.04, 0.06, -0.24), (0.10, 0.18, -0.60), 0.16, 0.13, 10)
    add_tapered_cyl(bm, (0.10, 0.18, -0.60), (0.08, 0.46, -0.84), 0.14, 0.12, 10)
    sculpt_displace(bm, amp=0.018, freq=6.0, seed=67.0)
    bm_to_obj("ArmR_Mesh", bm, m_skin, parent=arm_r)
    bm = bmesh.new()
    # Spiked obsidian bracer + giant double-beveled cleaver
    add_tapered_cyl(bm, (0.09, 0.24, -0.66), (0.08, 0.42, -0.80), 0.155, 0.145, 10)
    add_tapered_cyl(bm, (0.08, 0.46, -1.32), (0.08, 0.46, 0.62), 0.048, 0.048, 10)
    add_box(bm, (0.08, 0.70, 0.22), (0.065, 0.52, 0.82), bevel=0.018)
    add_tapered_cyl(bm, (0.08, 0.46, 0.62), (0.08, 0.46, 0.90), 0.055, 0.008, 8)
    bm_to_obj("CleaverBody", bm, m_armor, parent=arm_r)
    bm = bmesh.new()
    add_box(bm, (0.08, 0.95, 0.22), (0.04, 0.09, 0.78), bevel=0.010)
    bm_to_obj("CleaverEdge", bm, m_molten, parent=arm_r)

    # Left Clawed Arm + Spiked Bracer
    arm_l = make_pivot("ArmL", (-0.70, 0.06, 0.84), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.04, 0.05, -0.18), (0.19, 0.18, 0.26), 12, 8)
    add_tapered_cyl(bm, (-0.04, 0.06, -0.24), (-0.10, 0.18, -0.60), 0.16, 0.13, 10)
    add_tapered_cyl(bm, (-0.10, 0.18, -0.60), (-0.08, 0.46, -0.80), 0.14, 0.12, 10)
    for c in (-0.06, 0.0, 0.06):
        add_tapered_cyl(bm, (-0.08 + c, 0.46, -0.80), (-0.08 + c, 0.64, -0.86), 0.025, 0.004, 6)
    sculpt_displace(bm, amp=0.018, freq=6.0, seed=71.0)
    bm_to_obj("ArmL_Mesh", bm, m_skin, parent=arm_l)

    for name, sx in (("LegL", -0.29), ("LegR", 0.29)):
        leg = make_pivot(name, (sx, 0, 1.34), root)
        bm = bmesh.new()
        add_ellipsoid(bm, (0, 0.02, -0.24), (0.22, 0.23, 0.34), 12, 8)
        add_tapered_cyl(bm, (0, 0.04, -0.36), (0, 0.06, -0.68), 0.20, 0.16, 10)
        add_tapered_cyl(bm, (0, 0.06, -0.68), (0, -0.04, -1.28), 0.16, 0.14, 10)
        add_box(bm, (0, 0.10, -1.28), (0.30, 0.46, 0.16), bevel=0.04)
        sculpt_displace(bm, amp=0.020, freq=5.5, seed=77.0 + sx)
        bm_to_obj(name + "_Mesh", bm, m_skin, parent=leg)
        bm = bmesh.new()
        add_tapered_cyl(bm, (0, 0.03, -0.72), (0, -0.02, -1.20), 0.185, 0.165, 10)
        bm_to_obj(name + "_Greave", bm, m_armor, parent=leg)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "pit_fiend.glb"))


def build_ashen_overlord():
    """Level 5 Final Boss: Malakor, the Ashen Overlord (3.5m tall crowned demon emperor)."""
    clear_scene()
    m_skin = make_mat("FiendHide", (0.24, 0.05, 0.06), 0.15, 0.50)
    m_armor = make_mat("ObsidianArmor", (0.09, 0.08, 0.13), 0.88, 0.26)
    m_wing = make_mat("WingMembrane", (0.14, 0.04, 0.07), 0.0, 0.70)
    m_horn = make_mat("DemonHorn", (0.16, 0.12, 0.11), 0.15, 0.42)
    m_cloth = make_mat("TatteredCloth", (0.28, 0.04, 0.05), 0.0, 0.88)
    m_molten = make_mat("MoltenCore", (1.0, 0.24, 0.04), 0.0, 0.12, emission=(1.0, 0.28, 0.04), emission_str=6.5)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 1.65), root)

    # Colossal armored torso & molten furnace core
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0.68), (0.68, 0.44, 0.72), 16, 12)
    add_ellipsoid(bm, (-0.32, 0.28, 0.88), (0.32, 0.24, 0.24), 12, 8)
    add_ellipsoid(bm, (0.32, 0.28, 0.88), (0.32, 0.24, 0.24), 12, 8)
    add_ellipsoid(bm, (0, 0, 0.06), (0.52, 0.34, 0.26), 12, 8)
    sculpt_displace(bm, amp=0.036, freq=4.0, seed=91.0)
    bm_to_obj("OverlordTorso", bm, m_skin, parent=torso)

    # Jagged Obsidian Emperor Armor, high collar & spiked pauldrons
    bm = bmesh.new()
    for sx in (-1.0, 1.0):
        add_ellipsoid(bm, (sx * 0.78, 0.0, 1.12), (0.40, 0.34, 0.30), 14, 10)
        add_ellipsoid(bm, (sx * 0.88, 0.0, 0.92), (0.30, 0.26, 0.18), 12, 8)
        add_tapered_cyl(bm, (sx * 0.82, 0.0, 1.26), (sx * 1.18, -0.08, 1.82), 0.095, 0.008, 8)
        add_tapered_cyl(bm, (sx * 0.62, 0.16, 1.28), (sx * 0.78, 0.26, 1.65), 0.062, 0.006, 7)
    # High gothic armored mantle collar behind head
    add_box(bm, (0, -0.30, 1.28), (0.76, 0.10, 0.56), rot_euler=(-0.18, 0, 0), bevel=0.025)
    add_box(bm, (0, 0.0, 0.06), (1.06, 0.72, 0.22), bevel=0.05)
    bm_to_obj("OverlordArmor", bm, m_armor, parent=torso)

    # Flowing tattered crimson war-cape
    bm = bmesh.new()
    add_box(bm, (0, -0.42, 0.10), (1.08, 0.05, 1.95), rot_euler=(0.14, 0, 0), bevel=0.015)
    sculpt_displace(bm, amp=0.045, freq=4.5, seed=95.0, subdivs=1)
    bm_to_obj("WarCape", bm, m_cloth, parent=torso)

    # Glowing molten furnace chest & crown runes
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.42, 0.70), (0.28, 0.10, 0.34), 12, 8)
    for i in range(3):
        add_box(bm, (0, 0.44, 0.34 + i * 0.16), (0.38 - i * 0.06, 0.05, 0.045))
    bm_to_obj("MoltenChest", bm, m_molten, parent=torso)

    # Crowned Quad-Horned Demon Emperor Head
    head = make_pivot("Head", (0, 0.20, 1.32), torso)
    bm = bmesh.new()
    add_sculpted_skull(bm, (0, 0.06, 0.24), scale=2.25, jaw_drop=0.05)
    sculpt_displace(bm, amp=0.018, freq=6.5, seed=99.0)
    bm_to_obj("OverlordHead", bm, m_skin, parent=head)
    # Jagged Obsidian Crown
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0.05, 0.42), (0, 0.05, 0.52), 0.24, 0.26, 12)
    for i in range(6):
        a = (i / 6.0) * math.tau
        add_tapered_cyl(bm, (math.cos(a) * 0.24, 0.05 + math.sin(a) * 0.24, 0.50),
                        (math.cos(a) * 0.28, 0.05 + math.sin(a) * 0.28, 0.78 if i % 2 == 0 else 0.66), 0.036, 0.005, 6)
    bm_to_obj("ObsidianCrown", bm, m_armor, parent=head)
    # Quad sweeping horns
    bm = bmesh.new()
    add_curved_horn(bm, (-0.18, 0.02, 0.42), side=-1.0, length=0.98, r_base=0.105, sweep_y=-0.34, lift_z=0.72)
    add_curved_horn(bm, (0.18, 0.02, 0.42), side=1.0, length=0.98, r_base=0.105, sweep_y=-0.34, lift_z=0.72)
    add_curved_horn(bm, (-0.16, 0.08, 0.30), side=-1.0, length=0.56, r_base=0.060, sweep_y=-0.16, lift_z=0.22)
    add_curved_horn(bm, (0.16, 0.08, 0.30), side=1.0, length=0.56, r_base=0.060, sweep_y=-0.16, lift_z=0.22)
    bm_to_obj("OverlordHorns", bm, m_horn, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.10, 0.29, 0.26), (0.052, 0.034, 0.034), 8, 6)
    add_ellipsoid(bm, (0.10, 0.29, 0.26), (0.052, 0.034, 0.034), 8, 6)
    bm_to_obj("Eyes", bm, m_molten, parent=head)

    # Enormous Wing Span (2.1m per side)
    for name, side in (("WingL", -1.0), ("WingR", 1.0)):
        wing = make_pivot(name, (side * 0.36, -0.34, 1.02), torso)
        bm_b = bmesh.new()
        bm_m = bmesh.new()
        add_webbed_wing(bm_b, bm_m, side=side, span=2.10, height=1.42)
        bm_to_obj(name + "_Spars", bm_b, m_horn, parent=wing)
        bm_to_obj(name + "_Membrane", bm_m, m_wing, parent=wing)

    # Right Arm + Flaming Obsidian Greatsword
    arm_r = make_pivot("ArmR", (0.82, 0.08, 1.00), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (0.05, 0.06, -0.22), (0.22, 0.21, 0.30), 12, 8)
    add_tapered_cyl(bm, (0.05, 0.06, -0.26), (0.12, 0.20, -0.72), 0.19, 0.15, 10)
    add_tapered_cyl(bm, (0.12, 0.20, -0.72), (0.10, 0.54, -0.98), 0.16, 0.14, 10)
    sculpt_displace(bm, amp=0.020, freq=5.5, seed=103.0)
    bm_to_obj("ArmR_Mesh", bm, m_skin, parent=arm_r)
    bm = bmesh.new()
    add_box(bm, (0.10, 0.54, -0.92), (0.48, 0.09, 0.09), bevel=0.015)
    add_tapered_cyl(bm, (0.10, 0.54, -1.42), (0.10, 0.54, -0.92), 0.052, 0.052, 10)
    add_blade(bm, (0.10, 0.54, -0.88), length=1.95, width=0.28, thick=0.055)
    bm_to_obj("GreatswordBody", bm, m_armor, parent=arm_r, smooth=False)
    bm = bmesh.new()
    add_box(bm, (0.10, 0.54, -0.05), (0.07, 0.09, 1.35), bevel=0.01)
    bm_to_obj("GreatswordFlame", bm, m_molten, parent=arm_r)

    # Left Arm + Hellfire Scepter
    arm_l = make_pivot("ArmL", (-0.82, 0.08, 1.00), torso)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.05, 0.06, -0.22), (0.22, 0.21, 0.30), 12, 8)
    add_tapered_cyl(bm, (-0.05, 0.06, -0.26), (-0.12, 0.20, -0.72), 0.19, 0.15, 10)
    add_tapered_cyl(bm, (-0.12, 0.20, -0.72), (-0.10, 0.54, -0.96), 0.16, 0.14, 10)
    sculpt_displace(bm, amp=0.020, freq=5.5, seed=107.0)
    bm_to_obj("ArmL_Mesh", bm, m_skin, parent=arm_l)
    bm = bmesh.new()
    add_tapered_cyl(bm, (-0.10, 0.54, -1.35), (-0.10, 0.54, 0.42), 0.042, 0.048, 10)
    bm_to_obj("ScepterShaft", bm, m_armor, parent=arm_l)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.10, 0.54, 0.54), (0.18, 0.18, 0.18), 12, 8)
    bm_to_obj("ScepterOrb", bm, m_molten, parent=arm_l)

    for name, sx in (("LegL", -0.34), ("LegR", 0.34)):
        leg = make_pivot(name, (sx, 0, 1.60), root)
        bm = bmesh.new()
        add_ellipsoid(bm, (0, 0.02, -0.30), (0.25, 0.26, 0.40), 12, 8)
        add_tapered_cyl(bm, (0, 0.04, -0.44), (0, 0.06, -0.84), 0.23, 0.18, 10)
        add_tapered_cyl(bm, (0, 0.06, -0.84), (0, -0.04, -1.52), 0.18, 0.16, 10)
        add_box(bm, (0, 0.12, -1.52), (0.34, 0.52, 0.18), bevel=0.045)
        sculpt_displace(bm, amp=0.022, freq=5.0, seed=111.0 + sx)
        bm_to_obj(name + "_Mesh", bm, m_skin, parent=leg)
        bm = bmesh.new()
        add_tapered_cyl(bm, (0, 0.03, -0.88), (0, -0.02, -1.44), 0.215, 0.195, 10)
        bm_to_obj(name + "_Greave", bm, m_armor, parent=leg)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "ashen_overlord.glb"))


def build_ashen_acolyte():
    clear_scene()
    m_robe = make_mat("TatteredCloth", (0.48, 0.08, 0.10), 0.0, 0.88)
    m_cloak = make_mat("DarkCloak", (0.12, 0.10, 0.13), 0.0, 0.90)
    m_bone = make_mat("Bone", (0.72, 0.68, 0.58), 0.0, 0.68)
    m_iron = make_mat("DarkIron", (0.24, 0.24, 0.28), 0.85, 0.38)
    m_horn = make_mat("DemonHorn", (0.18, 0.12, 0.12), 0.12, 0.44)
    m_glow = make_mat("AcolyteGlow", (1.0, 0.22, 0.28), 0.0, 0.18, emission=(1.0, 0.18, 0.26), emission_str=5.8)

    root = make_pivot("Root")
    torso = make_pivot("Torso", (0, 0, 0.96), root)

    # Tall crimson cultist robe & dark Mantle
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, -0.52), (0, 0, 0.52), 0.32, 0.18, 16)
    add_ellipsoid(bm, (0, 0.0, 0.46), (0.27, 0.18, 0.12), 14, 8)
    sculpt_displace(bm, amp=0.022, freq=6.0, seed=51.2, subdivs=1)
    bm_to_obj("Robe", bm, m_robe, parent=torso)

    bm = bmesh.new()
    add_tapered_cyl(bm, (0, -0.13, -0.35), (0, -0.07, 0.52), 0.28, 0.19, 10)
    sculpt_displace(bm, amp=0.018, freq=7.0, seed=53.1)
    bm_to_obj("Mantle", bm, m_cloak, parent=torso)

    # Bone collar, rib talisman & iron censer belt
    bm = bmesh.new()
    for sx in (-1.0, 1.0):
        add_tapered_cyl(bm, (sx * 0.16, 0.02, 0.48), (sx * 0.28, -0.06, 0.72), 0.030, 0.005, 6)
        add_tapered_cyl(bm, (sx * 0.10, 0.10, 0.42), (sx * 0.16, 0.12, 0.56), 0.018, 0.004, 6)
    bm_to_obj("CollarBones", bm, m_bone, parent=torso)

    bm = bmesh.new()
    add_box(bm, (0, 0.02, 0.04), (0.36, 0.22, 0.06), bevel=0.012)
    bm_to_obj("Belt", bm, m_iron, parent=torso)

    # Hooded skull head with crown horns & glowing crimson eyes
    head = make_pivot("Head", (0, 0.03, 0.58), torso)
    bm = bmesh.new()
    add_sculpted_skull(bm, (0, 0.02, 0.12), scale=0.95, jaw_drop=0.025)
    bm_to_obj("Skull", bm, m_bone, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, -0.03, 0.15), (0.16, 0.18, 0.19), 16, 10)
    add_tapered_cyl(bm, (0, -0.08, 0.26), (0, -0.24, 0.36), 0.10, 0.018, 10)
    sculpt_displace(bm, amp=0.015, freq=7.5, seed=55.0)
    bm_to_obj("Hood", bm, m_robe, parent=head)
    bm = bmesh.new()
    add_curved_horn(bm, (-0.08, 0.04, 0.24), side=-1.0, length=0.32, r_base=0.030, sweep_y=-0.16, lift_z=0.34)
    add_curved_horn(bm, (0.08, 0.04, 0.24), side=1.0, length=0.32, r_base=0.030, sweep_y=-0.16, lift_z=0.34)
    bm_to_obj("Horns", bm, m_horn, parent=head)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.04, 0.11, 0.13), (0.022, 0.015, 0.018), 8, 6)
    add_ellipsoid(bm, (0.04, 0.11, 0.13), (0.022, 0.015, 0.018), 8, 6)
    bm_to_obj("Eyes", bm, m_glow, parent=head)

    # Left arm holding Crimson Censer Staff
    arm_l = make_pivot("ArmL", (-0.23, 0.02, 0.44), torso)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, 0), (-0.04, 0.22, -0.18), 0.045, 0.065, 10)
    bm_to_obj("ArmL_Sleeve", bm, m_robe, parent=arm_l)
    bm = bmesh.new()
    add_clawed_hand(bm, (-0.04, 0.24, -0.18), forward_dir=(0, 1, 0), curl=0.85, scale=1.0, side=-1.0)
    bm_to_obj("ArmL_Hand", bm, m_bone, parent=arm_l)
    # Censer Staff shaft & horned cage
    bm = bmesh.new()
    add_tapered_cyl(bm, (-0.04, 0.27, -0.92), (-0.04, 0.27, 0.72), 0.024, 0.020, 8)
    for sx in (-1.0, 1.0):
        add_tapered_cyl(bm, (-0.04, 0.27, 0.64), (-0.04 + sx * 0.14, 0.27, 0.88), 0.020, 0.005, 6)
        add_tapered_cyl(bm, (-0.04 + sx * 0.14, 0.27, 0.88), (-0.04 + sx * 0.06, 0.27, 1.04), 0.012, 0.003, 6)
    bm_to_obj("Staff", bm, m_iron, parent=arm_l)
    bm = bmesh.new()
    add_ellipsoid(bm, (-0.04, 0.27, 0.88), (0.075, 0.075, 0.090), 12, 10)
    bm_to_obj("StaffOrb", bm, m_glow, parent=arm_l)

    # Right casting arm with clawed hand
    arm_r = make_pivot("ArmR", (0.23, 0.02, 0.44), torso)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, 0), (0.05, 0.24, -0.14), 0.045, 0.068, 10)
    bm_to_obj("ArmR_Sleeve", bm, m_robe, parent=arm_r)
    bm = bmesh.new()
    add_clawed_hand(bm, (0.05, 0.26, -0.14), forward_dir=(0, 1, 0), curl=0.45, scale=1.05, side=1.0)
    bm_to_obj("ArmR_Hand", bm, m_bone, parent=arm_r)
    bm = bmesh.new()
    add_ellipsoid(bm, (0.05, 0.34, -0.12), (0.040, 0.040, 0.040), 8, 6)
    bm_to_obj("CastGlow", bm, m_glow, parent=arm_r)

    # Articulated legs under robe hem
    for name, sx in (("LegL", -0.11), ("LegR", 0.11)):
        leg = make_pivot(name, (sx, 0, 0.88), root)
        bm_b = bmesh.new()
        bm_i = bmesh.new()
        add_tapered_cyl(bm_b, (0, 0, 0), (0, 0.02, -0.80), 0.032, 0.022, 8)
        add_taloned_foot(bm_b, bm_i, (0, 0.02, -0.80), scale=0.95)
        bm_to_obj(name + "_Mesh", bm_b, m_bone, parent=leg)
        bm_to_obj(name + "_Talons", bm_i, m_iron, parent=leg)

    export_glb_hierarchical(os.path.join(ENEMY_DIR, "ashen_acolyte.glb"))


# ==============================================================================
# FIRST-PERSON WEAPON VIEWMODELS (4 Weapons + Armored Gothic Gauntlets)
# ==============================================================================

def add_armored_gauntlet(bm_iron, bm_leather, grip_pos, rot_euler=(0, 0, 0), side=1.0):
    gx, gy, gz = grip_pos
    # Armored vambrace cuff leading back toward camera (-Y)
    add_tapered_cyl(bm_iron, (gx + side * 0.05, gy - 0.30, gz - 0.07), (gx + side * 0.015, gy - 0.06, gz - 0.015), 0.058, 0.046, 12)
    add_box(bm_iron, (gx + side * 0.032, gy - 0.12, gz + 0.022), (0.075, 0.12, 0.024), rot_euler=rot_euler, bevel=0.008)
    # Leather glove palm & knuckle guard
    add_box(bm_leather, (gx, gy, gz - 0.005), (0.078, 0.085, 0.052), rot_euler=rot_euler, bevel=0.012)
    add_box(bm_iron, (gx + side * 0.01, gy + 0.01, gz + 0.022), (0.082, 0.065, 0.022), rot_euler=rot_euler, bevel=0.006)
    # 4 armored finger plates curling around grip
    for i in range(4):
        fy = gy - 0.028 + i * 0.020
        add_box(bm_iron, (gx - side * 0.036, fy, gz + 0.006), (0.032, 0.017, 0.046), bevel=0.004)
    # Armored thumb wrap
    add_box(bm_iron, (gx + side * 0.025, gy + 0.038, gz + 0.024), (0.054, 0.022, 0.022), bevel=0.004)


def build_weapon_mace():
    clear_scene()
    m_leather = make_mat("LeatherGrip", (0.24, 0.14, 0.08), 0.0, 0.80)
    m_iron = make_mat("ForgedIron", (0.34, 0.35, 0.40), 0.88, 0.36)
    m_rune = make_mat("ArcaneRune", (0.35, 0.78, 1.0), 0.0, 0.15, emission=(0.30, 0.78, 1.0), emission_str=4.8)

    root = make_pivot("WeaponRoot")
    bm_l = bmesh.new()
    add_tapered_cyl(bm_l, (0, 0, -0.28), (0, 0, 0.24), 0.022, 0.025, 14)

    bm_i = bmesh.new()
    # Spiked Gothic pommel & leather-grip rings
    add_ellipsoid(bm_i, (0, 0, -0.30), (0.038, 0.038, 0.034), 12, 8)
    add_tapered_cyl(bm_i, (0, 0, -0.33), (0, 0, -0.39), 0.016, 0.003, 6)
    for rz in (-0.16, 0.06, 0.23):
        add_tapered_cyl(bm_i, (0, 0, rz - 0.012), (0, 0, rz + 0.012), 0.029, 0.029, 12)
    add_tapered_cyl(bm_i, (0, 0, 0.24), (0, 0, 0.49), 0.028, 0.042, 14)
    add_tapered_cyl(bm_i, (0, 0, 0.49), (0, 0, 0.66), 0.042, 0.004, 8)
    for i in range(6):
        ang = (i / 6.0) * math.tau
        fx = math.cos(ang) * 0.072
        fy = math.sin(ang) * 0.072
        add_box(bm_i, (fx, fy, 0.39), (0.092, 0.018, 0.24), rot_euler=(0, 0, ang), bevel=0.004)
        # Crown tooth on each flange
        add_tapered_cyl(bm_i, (math.cos(ang) * 0.09, math.sin(ang) * 0.09, 0.46),
                        (math.cos(ang) * 0.135, math.sin(ang) * 0.135, 0.49), 0.014, 0.002, 6)

    # Armored right gauntlet gripping the haft
    add_armored_gauntlet(bm_i, bm_l, (0.01, -0.02, -0.06), side=1.0)
    bm_to_obj("HaftAndGlove", bm_l, m_leather, parent=root)
    bm_to_obj("MaceHeadAndGauntlet", bm_i, m_iron, parent=root)

    bm = bmesh.new()
    for i in range(6):
        ang = (i / 6.0) * math.tau
        fx = math.cos(ang) * 0.102
        fy = math.sin(ang) * 0.102
        add_box(bm, (fx, fy, 0.39), (0.028, 0.012, 0.16), rot_euler=(0, 0, ang))
    bm_to_obj("RuneEdges", bm, m_rune, parent=root)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_mace.glb"))


def build_weapon_shotgun():
    clear_scene()
    m_wood = make_mat("WalnutStock", (0.28, 0.16, 0.09), 0.0, 0.62)
    m_iron = make_mat("BluedSteel", (0.22, 0.24, 0.28), 0.90, 0.32)
    m_brass = make_mat("AgedBrass", (0.76, 0.58, 0.22), 0.92, 0.28)
    m_leather = make_mat("LeatherGrip", (0.20, 0.12, 0.08), 0.0, 0.80)

    root = make_pivot("WeaponRoot")
    bm = bmesh.new()
    add_box(bm, (0, -0.18, -0.05), (0.074, 0.36, 0.112), rot_euler=(0.12, 0, 0), bevel=0.015)
    add_box(bm, (0, 0.24, -0.036), (0.084, 0.25, 0.064), bevel=0.012)
    bm_to_obj("StockAndForend", bm, m_wood, parent=root)

    bm_i = bmesh.new()
    bm_l = bmesh.new()
    add_box(bm_i, (0, 0.04, 0.005), (0.090, 0.19, 0.090), bevel=0.012)
    # Twin heavy barrels + muzzle rings
    add_tapered_cyl(bm_i, (-0.025, 0.08, 0.025), (-0.025, 0.74, 0.025), 0.023, 0.022, 16)
    add_tapered_cyl(bm_i, (0.025, 0.08, 0.025), (0.025, 0.74, 0.025), 0.023, 0.022, 16)
    add_box(bm_i, (0, 0.41, 0.048), (0.018, 0.62, 0.012), bevel=0.002)
    # Dual external hammers & trigger guard
    for hx in (-0.028, 0.028):
        add_box(bm_i, (hx, -0.01, 0.062), (0.012, 0.028, 0.042), rot_euler=(-0.35, 0, 0), bevel=0.003)
    add_box(bm_i, (0, -0.04, -0.065), (0.028, 0.095, 0.012), bevel=0.003)
    # Armored right hand on grip + left hand supporting forend
    add_armored_gauntlet(bm_i, bm_l, (0.02, -0.10, -0.055), side=1.0)
    add_armored_gauntlet(bm_i, bm_l, (-0.03, 0.22, -0.062), side=-1.0)
    bm_to_obj("BarrelsAndGauntlets", bm_i, m_iron, parent=root)
    bm_to_obj("Gloves", bm_l, m_leather, parent=root)

    bm = bmesh.new()
    add_box(bm, (0, 0.04, 0.054), (0.052, 0.085, 0.012), bevel=0.002)
    add_box(bm, (0, 0.68, 0.025), (0.098, 0.032, 0.052), bevel=0.005)
    add_tapered_cyl(bm, (0, 0.71, 0.056), (0, 0.73, 0.056), 0.007, 0.007, 8)
    bm_to_obj("BrassTrim", bm, m_brass, parent=root)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_shotgun.glb"))


def build_weapon_crossbow():
    clear_scene()
    m_iron = make_mat("DarkSteel", (0.20, 0.21, 0.25), 0.88, 0.36)
    m_wood = make_mat("EbonyStock", (0.16, 0.11, 0.09), 0.0, 0.66)
    m_leather = make_mat("LeatherGrip", (0.20, 0.12, 0.08), 0.0, 0.80)
    m_fire = make_mat("HellBolt", (1.0, 0.48, 0.10), 0.0, 0.15, emission=(1.0, 0.45, 0.08), emission_str=5.2)

    root = make_pivot("WeaponRoot")
    bm = bmesh.new()
    add_box(bm, (0, 0.12, -0.02), (0.070, 0.66, 0.076), bevel=0.012)
    bm_to_obj("Stock", bm, m_wood, parent=root)

    bm_i = bmesh.new()
    bm_l = bmesh.new()
    # Curved steel prod limbs + spiked tips + taut bowstring
    add_box(bm_i, (-0.19, 0.37, 0.01), (0.36, 0.042, 0.028), rot_euler=(0, 0, -0.34), bevel=0.006)
    add_box(bm_i, (0.19, 0.37, 0.01), (0.36, 0.042, 0.028), rot_euler=(0, 0, 0.34), bevel=0.006)
    add_tapered_cyl(bm_i, (-0.34, 0.31, 0.01), (0.0, 0.12, 0.028), 0.005, 0.005, 5)
    add_tapered_cyl(bm_i, (0.34, 0.31, 0.01), (0.0, 0.12, 0.028), 0.005, 0.005, 5)
    add_tapered_cyl(bm_i, (-0.048, 0.16, 0.03), (0.048, 0.16, 0.03), 0.050, 0.050, 14)
    add_box(bm_i, (-0.022, 0.27, 0.026), (0.012, 0.44, 0.016))
    add_box(bm_i, (0.022, 0.27, 0.026), (0.012, 0.44, 0.016))
    add_armored_gauntlet(bm_i, bm_l, (0.02, -0.10, -0.045), side=1.0)
    bm_to_obj("ProdAndRail", bm_i, m_iron, parent=root)
    bm_to_obj("Gloves", bm_l, m_leather, parent=root)

    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0.12, 0.032), (0, 0.62, 0.032), 0.009, 0.016, 8)
    bm_to_obj("LoadedBolt", bm, m_fire, parent=root)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_crossbow.glb"))


def build_weapon_mortar():
    clear_scene()
    m_bronze = make_mat("DarkBronze", (0.42, 0.30, 0.18), 0.86, 0.38)
    m_obsidian = make_mat("ObsidianBody", (0.11, 0.10, 0.15), 0.45, 0.35)
    m_leather = make_mat("LeatherGrip", (0.20, 0.12, 0.08), 0.0, 0.80)
    m_arcane = make_mat("ArcaneCore", (0.72, 0.28, 1.0), 0.0, 0.12, emission=(0.75, 0.28, 1.0), emission_str=5.5)

    root = make_pivot("WeaponRoot")
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, -0.06, 0.0), (0, 0.56, 0.0), 0.076, 0.098, 18)
    bm_to_obj("Barrel", bm, m_obsidian, parent=root)

    bm_b = bmesh.new()
    bm_l = bmesh.new()
    for y in (0.04, 0.24, 0.44, 0.54):
        add_tapered_cyl(bm_b, (0, y - 0.022, 0.0), (0, y + 0.022, 0.0), 0.102, 0.106, 18)
    # 4 ornate muzzle prongs
    for i in range(4):
        a = (i / 4.0) * math.tau + math.pi * 0.25
        add_tapered_cyl(bm_b, (math.cos(a) * 0.095, 0.53, math.sin(a) * 0.095),
                        (math.cos(a) * 0.112, 0.63, math.sin(a) * 0.112), 0.018, 0.005, 6)
    add_box(bm_b, (0, 0.10, -0.088), (0.115, 0.36, 0.062), bevel=0.012)
    add_armored_gauntlet(bm_b, bm_l, (0.04, -0.08, -0.095), side=1.0)
    bm_to_obj("BronzeBands", bm_b, m_bronze, parent=root)
    bm_to_obj("Gloves", bm_l, m_leather, parent=root)

    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0.22, 0.058), (0.054, 0.088, 0.048), 12, 8)
    add_tapered_cyl(bm, (0, 0.52, 0.0), (0, 0.56, 0.0), 0.070, 0.070, 14)
    bm_to_obj("ArcaneCore", bm, m_arcane, parent=root)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_mortar.glb"))


def build_weapon_revolver():
    clear_scene()
    m_wood = make_mat("WalnutStock", (0.34, 0.20, 0.11), 0.0, 0.58)
    m_steel = make_mat("BluedSteel", (0.28, 0.31, 0.38), 0.85, 0.28)
    m_brass = make_mat("AgedBrass", (0.85, 0.64, 0.24), 0.90, 0.24)
    m_leather = make_mat("LeatherGrip", (0.24, 0.15, 0.10), 0.0, 0.78)
    m_ember = make_mat("EmberSight", (1.0, 0.48, 0.12), 0.0, 0.15, emission=(1.0, 0.45, 0.10), emission_str=4.5)

    root = make_pivot("WeaponRoot")

    # Sculpted walnut pistol grip (crisp beveled panels)
    bm_w = bmesh.new()
    add_box(bm_w, (0.0, -0.072, -0.088), (0.036, 0.056, 0.148), rot_euler=(0.30, 0.0, 0.0), bevel=0.008)
    add_box(bm_w, (0.0, -0.094, -0.156), (0.042, 0.068, 0.026), rot_euler=(0.24, 0.0, 0.0), bevel=0.005)
    bm_to_obj("WalnutGrip", bm_w, m_wood, parent=root, smooth=False)

    # Machined blued-steel frame, octagonal barrel, fluted 6-round cylinder & ejector rod
    bm_s = bmesh.new()
    # Lower frame & recoil shield behind cylinder
    add_box(bm_s, (0.0, 0.032, -0.012), (0.034, 0.155, 0.036), bevel=0.004)
    add_box(bm_s, (0.0, -0.024, 0.020), (0.048, 0.028, 0.066), bevel=0.006)
    # Forward crane / barrel mount
    add_box(bm_s, (0.0, 0.104, 0.020), (0.038, 0.034, 0.064), bevel=0.005)
    # Top strap + notched rear sight ears
    add_box(bm_s, (0.0, 0.040, 0.062), (0.028, 0.156, 0.014), bevel=0.002)
    add_box(bm_s, (-0.011, -0.026, 0.073), (0.007, 0.018, 0.012), bevel=0.001)
    add_box(bm_s, (0.011, -0.026, 0.073), (0.007, 0.018, 0.012), bevel=0.001)
    # Heavy octagonal barrel + full underlug + ventilated top rib
    add_tapered_cyl(bm_s, (0.0, 0.115, 0.038), (0.0, 0.455, 0.038), 0.021, 0.019, 8)
    add_box(bm_s, (0.0, 0.275, 0.010), (0.020, 0.305, 0.026), bevel=0.003)
    add_box(bm_s, (0.0, 0.280, 0.060), (0.013, 0.335, 0.010), bevel=0.001)
    # Side ejector rod housing
    add_tapered_cyl(bm_s, (0.017, 0.120, 0.010), (0.017, 0.335, 0.010), 0.006, 0.006, 8)
    # 6-chamber fluted cylinder (distinctly wider than frame, crisp facets)
    add_tapered_cyl(bm_s, (0.0, -0.006, 0.020), (0.0, 0.088, 0.020), 0.038, 0.038, 12)
    for i in range(6):
        ang = (i / 6.0) * math.tau + (math.pi / 6.0)
        cx = math.cos(ang) * 0.028
        cz = 0.020 + math.sin(ang) * 0.028
        add_tapered_cyl(bm_s, (cx, -0.004, cz), (cx, 0.086, cz), 0.014, 0.014, 8)
    bm_to_obj("RevolverFrame", bm_s, m_steel, parent=root, smooth=False)

    # Compact gloved pistol hand + slim wrist cuff (stays clear of camera near plane)
    bm_l = bmesh.new()
    bm_g = bmesh.new()
    # Leather glove palm & wrapped fingers around walnut grip
    add_box(bm_l, (0.014, -0.076, -0.072), (0.056, 0.068, 0.054), rot_euler=(0.24, 0.0, 0.0), bevel=0.010)
    for i in range(3):
        fz = -0.054 - i * 0.021
        add_box(bm_l, (-0.016, -0.052 - i * 0.006, fz), (0.024, 0.022, 0.018), bevel=0.004)
    # Thumb resting alongside the recoil shield
    add_box(bm_l, (-0.020, -0.050, -0.012), (0.022, 0.048, 0.022), rot_euler=(0.15, 0.0, -0.18), bevel=0.005)
    # Slim armored wrist plate & compact cuff ending at y = -0.24 (well ahead of near clip)
    add_tapered_cyl(bm_g, (0.036, -0.235, -0.125), (0.016, -0.102, -0.080), 0.038, 0.034, 10)
    add_box(bm_g, (0.024, -0.115, -0.048), (0.050, 0.062, 0.014), rot_euler=(0.24, 0.0, 0.0), bevel=0.004)
    bm_to_obj("Gloves", bm_l, m_leather, parent=root, smooth=True)
    bm_to_obj("WristBracer", bm_g, m_steel, parent=root, smooth=False)

    # Aged brass hammer, trigger guard, trigger, muzzle band, grip cap & 6 visible cartridge rims
    bm_b = bmesh.new()
    # Spurred hammer angled back behind top strap
    add_box(bm_b, (0.0, -0.044, 0.062), (0.012, 0.032, 0.042), rot_euler=(-0.56, 0.0, 0.0), bevel=0.002)
    add_box(bm_b, (0.0, -0.058, 0.078), (0.016, 0.020, 0.010), rot_euler=(-0.30, 0.0, 0.0), bevel=0.002)
    # Trigger guard & trigger
    add_box(bm_b, (0.0, -0.002, -0.052), (0.018, 0.074, 0.009), bevel=0.002)
    add_box(bm_b, (0.0, 0.032, -0.030), (0.016, 0.010, 0.044), bevel=0.002)
    add_box(bm_b, (0.0, -0.006, -0.032), (0.008, 0.010, 0.030), rot_euler=(0.28, 0.0, 0.0), bevel=0.001)
    # Brass muzzle collar, front cylinder pin & grip buttcap
    add_tapered_cyl(bm_b, (0.0, 0.422, 0.038), (0.0, 0.450, 0.038), 0.024, 0.023, 8)
    add_tapered_cyl(bm_b, (0.0, 0.088, 0.020), (0.0, 0.112, 0.020), 0.011, 0.011, 8)
    add_box(bm_b, (0.0, -0.098, -0.168), (0.044, 0.070, 0.010), rot_euler=(0.24, 0.0, 0.0), bevel=0.002)
    # 6 brass cartridge rims visible on rear face of cylinder
    for i in range(6):
        ang = (i / 6.0) * math.tau + (math.pi / 6.0)
        cx = math.cos(ang) * 0.027
        cz = 0.020 + math.sin(ang) * 0.027
        add_tapered_cyl(bm_b, (cx, -0.011, cz), (cx, -0.004, cz), 0.009, 0.009, 8)
    bm_to_obj("BrassTrim", bm_b, m_brass, parent=root, smooth=False)

    # Glowing ember front blade sight
    bm_e = bmesh.new()
    add_box(bm_e, (0.0, 0.436, 0.073), (0.006, 0.022, 0.018), bevel=0.001)
    bm_to_obj("EmberSight", bm_e, m_ember, parent=root, smooth=False)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_revolver.glb"))


def build_weapon_machinegun():
    clear_scene()
    m_steel = make_mat("DarkSteel", (0.20, 0.21, 0.26), 0.90, 0.34)
    m_brass = make_mat("AgedBrass", (0.78, 0.58, 0.22), 0.92, 0.28)
    m_wood = make_mat("WalnutStock", (0.25, 0.14, 0.08), 0.0, 0.68)
    m_leather = make_mat("LeatherGrip", (0.20, 0.12, 0.08), 0.0, 0.80)
    m_heat = make_mat("BarrelHeat", (1.0, 0.36, 0.08), 0.0, 0.20, emission=(1.0, 0.34, 0.08), emission_str=3.2)

    root = make_pivot("WeaponRoot")

    # Heavy dark-steel receiver, 4-barrel rotary cluster, cooling shroud & dual gauntlets
    bm_s = bmesh.new()
    bm_l = bmesh.new()
    # Heavy receiver housing
    add_box(bm_s, (0.0, 0.04, 0.01), (0.115, 0.32, 0.115), bevel=0.014)
    # Top carrying handle / sight rail
    add_box(bm_s, (0.0, 0.06, 0.098), (0.036, 0.22, 0.018), bevel=0.004)
    add_box(bm_s, (0.0, -0.04, 0.076), (0.032, 0.026, 0.042), bevel=0.004)
    add_box(bm_s, (0.0, 0.16, 0.076), (0.032, 0.026, 0.042), bevel=0.004)
    # Perforated cylindrical cooling shroud
    add_tapered_cyl(bm_s, (0.0, 0.18, 0.018), (0.0, 0.64, 0.018), 0.056, 0.054, 16)
    # 4 heavy protruding barrels
    for i in range(4):
        ang = (i / 4.0) * math.tau + math.pi * 0.25
        bx = math.cos(ang) * 0.024
        bz = 0.018 + math.sin(ang) * 0.024
        add_tapered_cyl(bm_s, (bx, 0.20, bz), (bx, 0.84, bz), 0.013, 0.012, 10)
    # Muzzle clamp ring
    add_tapered_cyl(bm_s, (0.0, 0.75, 0.018), (0.0, 0.79, 0.018), 0.046, 0.046, 14)
    # Dual armored gauntlets (rear trigger grip + forward side support)
    add_armored_gauntlet(bm_s, bm_l, (0.025, -0.14, -0.075), side=1.0)
    add_armored_gauntlet(bm_s, bm_l, (-0.065, 0.28, -0.055), side=-1.0)
    bm_to_obj("ChassisAndBarrels", bm_s, m_steel, parent=root)
    bm_to_obj("Gloves", bm_l, m_leather, parent=root)

    # Oversized underslung aged-brass drum magazine, clockwork gears & barrel bands
    bm_b = bmesh.new()
    # Drum magazine (rotated perpendicular to barrel along X)
    add_tapered_cyl(bm_b, (-0.052, 0.12, -0.105), (0.052, 0.12, -0.105), 0.095, 0.095, 20)
    add_tapered_cyl(bm_b, (-0.060, 0.12, -0.105), (0.060, 0.12, -0.105), 0.042, 0.042, 12)
    # Feed chute & cooling bands
    add_box(bm_b, (0.0, 0.12, -0.035), (0.075, 0.095, 0.068), bevel=0.008)
    for y in (0.28, 0.44, 0.60):
        add_tapered_cyl(bm_b, (0.0, y - 0.015, 0.018), (0.0, y + 0.015, 0.018), 0.062, 0.062, 16)
    bm_to_obj("BrassDrumAndBands", bm_b, m_brass, parent=root)

    # Walnut rear stock & grip
    bm_w = bmesh.new()
    add_box(bm_w, (0.0, -0.22, -0.035), (0.072, 0.24, 0.108), rot_euler=(0.08, 0.0, 0.0), bevel=0.014)
    add_box(bm_w, (0.0, -0.11, -0.095), (0.046, 0.065, 0.125), rot_euler=(0.28, 0.0, 0.0), bevel=0.010)
    bm_to_obj("WalnutStock", bm_w, m_wood, parent=root)

    # Glowing heat vent strip along cooling jacket
    bm_h = bmesh.new()
    add_box(bm_h, (0.0, 0.42, 0.072), (0.022, 0.34, 0.010), bevel=0.002)
    bm_to_obj("HeatVents", bm_h, m_heat, parent=root)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_machinegun.glb"))


def build_weapon_astral_staff():
    clear_scene()
    m_obs = make_mat("ObsidianBody", (0.10, 0.09, 0.16), 0.55, 0.30)
    m_brass = make_mat("AgedBrass", (0.82, 0.64, 0.26), 0.92, 0.24)
    m_iron = make_mat("ForgedIron", (0.30, 0.32, 0.38), 0.90, 0.34)
    m_leather = make_mat("LeatherGrip", (0.20, 0.12, 0.08), 0.0, 0.80)
    m_crystal = make_mat("AstralCrystal", (0.38, 0.86, 1.0), 0.0, 0.08, emission=(0.35, 0.82, 1.0), emission_str=6.5)
    m_violet = make_mat("AstralRune", (0.72, 0.32, 1.0), 0.0, 0.12, emission=(0.75, 0.30, 1.0), emission_str=5.2)

    root = make_pivot("WeaponRoot")

    # Obsidian ritual shaft pointing forward along +Y (like a leveled staff)
    bm_o = bmesh.new()
    add_tapered_cyl(bm_o, (0.0, -0.34, -0.02), (0.0, 0.48, 0.03), 0.024, 0.032, 12)
    # Twisted obsidian cradle prongs at head
    for i in range(3):
        ang = (i / 3.0) * math.tau + math.pi * 0.16
        px1 = math.cos(ang) * 0.032
        pz1 = 0.03 + math.sin(ang) * 0.032
        px2 = math.cos(ang + 0.35) * 0.115
        pz2 = 0.03 + math.sin(ang + 0.35) * 0.115
        px3 = math.cos(ang + 0.15) * 0.072
        pz3 = 0.03 + math.sin(ang + 0.15) * 0.072
        add_tapered_cyl(bm_o, (px1, 0.46, pz1), (px2, 0.62, pz2), 0.018, 0.013, 8)
        add_tapered_cyl(bm_o, (px2, 0.62, pz2), (px3, 0.78, pz3), 0.013, 0.004, 6)
    bm_to_obj("ObsidianShaft", bm_o, m_obs, parent=root)

    # Gilded brass collars & floating astrolabe ring segments
    bm_b = bmesh.new()
    for y in (-0.18, 0.08, 0.34, 0.47):
        add_tapered_cyl(bm_b, (0.0, y - 0.018, 0.01 + (y + 0.34) * 0.05),
                        (0.0, y + 0.018, 0.01 + (y + 0.34) * 0.05), 0.038, 0.038, 12)
    # Astrolabe halo around crystal
    for i in range(12):
        a0 = (i / 12.0) * math.tau
        a1 = ((i + 1) / 12.0) * math.tau
        r = 0.112
        add_tapered_cyl(bm_b,
                        (math.cos(a0) * r, 0.64 + math.sin(a0) * 0.03, 0.03 + math.sin(a0) * r),
                        (math.cos(a1) * r, 0.64 + math.sin(a1) * 0.03, 0.03 + math.sin(a1) * r),
                        0.008, 0.008, 6)
    bm_to_obj("BrassAstrolabe", bm_b, m_brass, parent=root)

    # Armored right gauntlet gripping staff
    bm_i = bmesh.new()
    bm_l = bmesh.new()
    add_armored_gauntlet(bm_i, bm_l, (0.015, -0.06, -0.02), side=1.0)
    bm_to_obj("Gauntlet", bm_i, m_iron, parent=root)
    bm_to_obj("Gloves", bm_l, m_leather, parent=root)

    # Floating central cyan-violet astral crystal prism
    bm_c = bmesh.new()
    add_tapered_cyl(bm_c, (0.0, 0.54, 0.03), (0.0, 0.64, 0.03), 0.004, 0.056, 6)
    add_tapered_cyl(bm_c, (0.0, 0.64, 0.03), (0.0, 0.77, 0.03), 0.056, 0.004, 6)
    bm_to_obj("AstralCrystal", bm_c, m_crystal, parent=root)

    # Glowing violet rune inlays along shaft & orbiting shards
    bm_v = bmesh.new()
    for y in (0.16, 0.26, 0.39):
        add_box(bm_v, (0.0, y, 0.058), (0.012, 0.048, 0.008))
    for i in range(3):
        ang = (i / 3.0) * math.tau
        add_ellipsoid(bm_v, (math.cos(ang) * 0.088, 0.65, 0.03 + math.sin(ang) * 0.088), (0.016, 0.026, 0.016), 8, 6)
    bm_to_obj("AstralRunes", bm_v, m_violet, parent=root)

    export_glb_hierarchical(os.path.join(WEAPON_DIR, "weapon_astral_staff.glb"))


# ==============================================================================
# PICKUPS (4 Models)
# ==============================================================================

def build_pickups():
    # 1. Iron Key
    clear_scene()
    m_key = make_mat("GothicKeyIron", (0.55, 0.58, 0.66), 0.90, 0.28)
    m_glow = make_mat("KeyRune", (1.0, 0.80, 0.28), 0.0, 0.15, emission=(1.0, 0.82, 0.26), emission_str=4.8)
    root = make_pivot("PickupRoot")
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, -0.22), (0, 0, 0.18), 0.022, 0.022, 10)
    add_box(bm, (0.065, 0, -0.18), (0.11, 0.025, 0.04), bevel=0.004)
    add_box(bm, (0.055, 0, -0.10), (0.08, 0.025, 0.03), bevel=0.004)
    add_ellipsoid(bm, (0, 0, 0.26), (0.11, 0.028, 0.11))
    bm_to_obj("KeyBody", bm, m_key, parent=root)
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0.26), (0.055, 0.036, 0.055))
    bm_to_obj("KeyGem", bm, m_glow, parent=root)
    export_glb_hierarchical(os.path.join(PICKUP_DIR, "pickup_iron_key.glb"))

    # 2. Health Vial
    clear_scene()
    m_iron = make_mat("Filigree", (0.35, 0.36, 0.40), 0.85, 0.38)
    m_red = make_mat("CrimsonElixir", (0.95, 0.10, 0.14), 0.0, 0.15, emission=(0.95, 0.10, 0.12), emission_str=3.5)
    root = make_pivot("PickupRoot")
    bm = bmesh.new()
    add_ellipsoid(bm, (0, 0, 0.0), (0.14, 0.14, 0.17))
    bm_to_obj("Elixir", bm, m_red, parent=root)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, 0.14), (0, 0, 0.26), 0.055, 0.065, 10)
    add_tapered_cyl(bm, (0, 0, -0.18), (0, 0, -0.12), 0.12, 0.10, 10)
    bm_to_obj("Cap", bm, m_iron, parent=root)
    export_glb_hierarchical(os.path.join(PICKUP_DIR, "pickup_health.glb"))

    # 3. Armor Shard
    clear_scene()
    m_steel = make_mat("ArmorSteel", (0.42, 0.56, 0.72), 0.88, 0.30)
    m_blue = make_mat("ArmorRune", (0.28, 0.72, 1.0), 0.0, 0.18, emission=(0.25, 0.70, 1.0), emission_str=3.5)
    root = make_pivot("PickupRoot")
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.02), (0.30, 0.16, 0.32), bevel=0.03)
    bm_to_obj("Cuirass", bm, m_steel, parent=root)
    bm = bmesh.new()
    add_box(bm, (0, 0.085, 0.04), (0.14, 0.02, 0.16), bevel=0.005)
    bm_to_obj("Rune", bm, m_blue, parent=root)
    export_glb_hierarchical(os.path.join(PICKUP_DIR, "pickup_armor.glb"))

    # 4. Ammo Coffer
    clear_scene()
    m_wood = make_mat("CofferWood", (0.26, 0.17, 0.10), 0.0, 0.72)
    m_brass = make_mat("CofferBrass", (0.82, 0.64, 0.24), 0.90, 0.28, emission=(0.85, 0.58, 0.18), emission_str=1.6)
    root = make_pivot("PickupRoot")
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.0), (0.34, 0.24, 0.22), bevel=0.02)
    bm_to_obj("Chest", bm, m_wood, parent=root)
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.02), (0.36, 0.26, 0.04), bevel=0.005)
    add_box(bm, (0, 0.125, 0.02), (0.08, 0.03, 0.08), bevel=0.005)
    bm_to_obj("Trim", bm, m_brass, parent=root)
    export_glb_hierarchical(os.path.join(PICKUP_DIR, "pickup_ammo.glb"))

    # 5. Breakable Gothic Crypt Urn
    clear_scene()
    m_clay = make_mat("CryptClay", (0.36, 0.25, 0.19), 0.0, 0.85)
    m_band = make_mat("UrnIron", (0.24, 0.25, 0.28), 0.85, 0.42)
    root = make_pivot("UrnRoot")
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, 0.0), (0, 0, 0.14), 0.17, 0.24, 14)
    add_ellipsoid(bm, (0, 0, 0.34), (0.29, 0.29, 0.26), 16, 10)
    add_tapered_cyl(bm, (0, 0, 0.54), (0, 0, 0.72), 0.18, 0.13, 14)
    add_tapered_cyl(bm, (0, 0, 0.72), (0, 0, 0.78), 0.13, 0.17, 14)
    sculpt_displace(bm, amp=0.012, freq=8.0, seed=88.0)
    bm_to_obj("UrnBody", bm, m_clay, parent=root)
    bm = bmesh.new()
    add_tapered_cyl(bm, (0, 0, 0.31), (0, 0, 0.37), 0.30, 0.30, 14)
    add_tapered_cyl(bm, (0, 0, 0.74), (0, 0, 0.79), 0.175, 0.175, 14)
    bm_to_obj("UrnBands", bm, m_band, parent=root)
    export_glb_hierarchical(os.path.join(PICKUP_DIR, "pickup_crypt_urn.glb"))


if __name__ == "__main__":
    import sys
    if "--only-revolver" in sys.argv:
        build_weapon_revolver()
        print("Revolver .glb exported successfully!")
    elif "--only-new-weapons" in sys.argv:
        build_weapon_revolver()
        build_weapon_machinegun()
        build_weapon_astral_staff()
        print("All 3 new weapon .glb models exported successfully!")
    elif "--only-archer" in sys.argv:
        build_bone_archer()
        print("Bone Archer .glb model exported successfully!")
    elif "--only-acolyte" in sys.argv:
        build_ashen_acolyte()
        print("Ashen Acolyte .glb model exported successfully!")
    else:
        build_skeleton_warrior()
        build_bone_archer()
        build_stone_brute()
        build_crypt_hound()
        build_floating_imp()
        build_pit_fiend()
        build_ashen_overlord()
        build_ashen_acolyte()

        build_weapon_mace()
        build_weapon_revolver()
        build_weapon_shotgun()
        build_weapon_crossbow()
        build_weapon_mortar()
        build_weapon_machinegun()
        build_weapon_astral_staff()

        build_pickups()
        print("All 18 .glb models exported successfully!")
