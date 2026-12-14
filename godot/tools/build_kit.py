"""
Blender 5.0 Headless Gothic Dungeon Architectural & Prop Kit Generator
Run: blender --background --python godot/tools/build_kit.py
Exports 8 sculpted .glb meshes into godot/assets/models/
"""

import bpy
import bmesh
import json
import math
import os
import struct
import sys
from mathutils import Matrix, Vector, Euler

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets", "models"))
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def set_smooth(obj):
    if obj.type != 'MESH':
        return
    mesh = obj.data
    for poly in mesh.polygons:
        poly.use_smooth = True


def apply_box_uv(obj, scale=0.5):
    mesh = obj.data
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


def make_material(name, base_color, metallic=0.0, roughness=0.75, emission=None):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = 2.0
    return mat


def create_obj_from_bm(name, bm, mat, uv_scale=0.5, smooth=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
    apply_box_uv(obj, uv_scale)
    if smooth:
        set_smooth(obj)
    return obj


def export_glb(filename):
    """Pure-Python glTF 2.0 binary (.glb) exporter (Z-up -> Y-up, smooth normals, UVs, PBR materials)."""
    path = os.path.join(OUT_DIR, filename)
    depsgraph = bpy.context.evaluated_depsgraph_get()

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
        pbr = {"baseColorFactor": [0.5, 0.5, 0.5, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.8}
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
                    gmat["emissiveFactor"] = [min(1.0, float(ec[0]) * es), min(1.0, float(ec[1]) * es), min(1.0, float(ec[2]) * es)]
        idx = len(materials)
        materials.append(gmat)
        mat_index_map[key] = idx
        return idx

    for obj in bpy.context.collection.objects:
        if obj.type != 'MESH':
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        mesh.calc_loop_triangles()

        uv_layer = mesh.uv_layers.active.data if mesh.uv_layers.active else None
        positions = []
        normals = []
        uvs = []
        indices = []
        min_p = [1e9, 1e9, 1e9]
        max_p = [-1e9, -1e9, -1e9]

        world_m = obj.matrix_world
        norm_m = world_m.to_3x3().inverted_safe().transposed()

        for tri in mesh.loop_triangles:
            for li in tri.loops:
                loop = mesh.loops[li]
                v = mesh.vertices[loop.vertex_index]
                p_b = world_m @ v.co
                # Blender Z-up -> glTF Y-up: (x, z, -y)
                px, py, pz = float(p_b.x), float(p_b.z), float(-p_b.y)
                n_b = (norm_m @ (v.normal if tri.use_smooth else tri.normal)).normalized()
                nx, ny, nz = float(n_b.x), float(n_b.z), float(-n_b.y)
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

        v_count = len(positions) // 3
        if v_count == 0:
            eval_obj.to_mesh_clear()
            continue

        pos_bv = add_buffer_view(struct.pack(f"<{len(positions)}f", *positions), 34962)
        nrm_bv = add_buffer_view(struct.pack(f"<{len(normals)}f", *normals), 34962)
        uv_bv  = add_buffer_view(struct.pack(f"<{len(uvs)}f", *uvs), 34962)
        idx_bv = add_buffer_view(struct.pack(f"<{len(indices)}I", *indices), 34963)

        pos_acc = len(accessors)
        accessors.append({"bufferView": pos_bv, "componentType": 5126, "count": v_count, "type": "VEC3", "min": min_p, "max": max_p})
        nrm_acc = len(accessors)
        accessors.append({"bufferView": nrm_bv, "componentType": 5126, "count": v_count, "type": "VEC3"})
        uv_acc = len(accessors)
        accessors.append({"bufferView": uv_bv, "componentType": 5126, "count": v_count, "type": "VEC2"})
        idx_acc = len(accessors)
        accessors.append({"bufferView": idx_bv, "componentType": 5125, "count": len(indices), "type": "SCALAR"})

        mat_idx = get_mat_idx(obj.data.materials[0] if len(obj.data.materials) > 0 else None)
        mesh_idx = len(meshes_json)
        meshes_json.append({
            "name": obj.name,
            "primitives": [{
                "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc, "TEXCOORD_0": uv_acc},
                "indices": idx_acc,
                "material": mat_idx,
            }]
        })
        nodes_json.append({"name": obj.name, "mesh": mesh_idx})
        eval_obj.to_mesh_clear()

    pad4(bin_data)
    gltf = {
        "asset": {"version": "2.0", "generator": "Blender 5.0 Crypts Kit"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes_json)))}],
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
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_data), 0x004E4942))
        f.write(bin_data)
    print(f"  [OK] Exported {filename} ({os.path.getsize(path)} bytes)")


def add_beveled_box(bm, size, center=(0, 0, 0), rot=(0, 0, 0), bevel=0.04, segs=2):
    mat = Matrix.Translation(center) @ Euler(rot, 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = ret["verts"]
    edges = list({e for v in verts for e in v.link_edges})
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segs, affect='EDGES', clamp_overlap=True)


def add_torus_to_bm(bm, major_r, minor_r, major_seg=20, minor_seg=10, matrix=Matrix.Identity(4)):
    rings = []
    for i in range(major_seg):
        u = 2.0 * math.pi * i / major_seg
        cu, su = math.cos(u), math.sin(u)
        ring = []
        for j in range(minor_seg):
            v = 2.0 * math.pi * j / minor_seg
            cv, sv = math.cos(v), math.sin(v)
            x = (major_r + minor_r * cv) * cu
            y = (major_r + minor_r * cv) * su
            z = minor_r * sv
            ring.append(bm.verts.new(matrix @ Vector((x, y, z))))
        rings.append(ring)
    for i in range(major_seg):
        ni = (i + 1) % major_seg
        for j in range(minor_seg):
            nj = (j + 1) % minor_seg
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))


# =============================================================================
# 1. GOTHIC FLUTED PILLAR (height = 4.5m, scalable in Y)
# =============================================================================
def build_gothic_pillar():
    clear_scene()
    stone_mat = make_material("GothicStone", (0.36, 0.34, 0.33), 0.0, 0.82)
    bm = bmesh.new()

    # Stepped octagonal plinth base
    add_beveled_box(bm, (1.58, 1.58, 0.34), center=(0, 0, 0.17), bevel=0.04, segs=2)
    add_beveled_box(bm, (1.34, 1.34, 0.24), center=(0, 0, 0.44), bevel=0.04, segs=2)
    add_torus_to_bm(bm, 0.56, 0.09, 24, 10, Matrix.Translation((0, 0, 0.62)))

    # 16-flute carved Gothic shaft (z = 0.65 .. 3.85)
    flutes = 16
    segs = flutes * 3
    z_rings = 8
    rings = []
    for rz in range(z_rings + 1):
        t = rz / z_rings
        z = 0.65 + t * 3.20
        taper = 1.0 - 0.06 * t  # subtle classical entasis taper
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            flute_amp = 0.045 * math.sin(min(1.0, t * 8.0) * math.pi * 0.5) * math.sin(min(1.0, (1.0 - t) * 8.0) * math.pi * 0.5)
            r = (0.52 + flute_amp * math.cos(flutes * a)) * taper
            ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        rings.append(ring)
    for rz in range(z_rings):
        for s in range(segs):
            ns = (s + 1) % segs
            bm.faces.new((rings[rz][s], rings[rz][ns], rings[rz + 1][ns], rings[rz + 1][s]))

    # Necking ring, flared capital, beveled abacus
    add_torus_to_bm(bm, 0.51, 0.07, 24, 10, Matrix.Translation((0, 0, 3.88)))
    ret = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=8,
        radius1=0.52, radius2=0.78, depth=0.34,
        matrix=Matrix.Translation((0, 0, 4.08))
    )
    add_beveled_box(bm, (1.60, 1.60, 0.26), center=(0, 0, 4.37), bevel=0.04, segs=2)

    create_obj_from_bm("GothicPillar", bm, stone_mat, uv_scale=0.45, smooth=True)
    export_glb("gothic_pillar.glb")


# =============================================================================
# 2. POINTED GOTHIC VAULT ARCH (span = 5.2m along X, rise = 2.1m along Z)
# =============================================================================
def build_vault_arch():
    clear_scene()
    stone_mat = make_material("ArchStone", (0.34, 0.32, 0.32), 0.0, 0.84)
    bm = bmesh.new()

    span_half = 2.6
    rise = 2.05
    num_blocks = 12
    # Left and right pointed Gothic arch curves meeting at apex
    for side in (-1, 1):
        for i in range(num_blocks):
            t0 = i / num_blocks
            t1 = (i + 1) / num_blocks
            tm = 0.5 * (t0 + t1)
            # Pointed Gothic profile
            ang0 = t0 * (math.pi * 0.44)
            ang1 = t1 * (math.pi * 0.44)
            x0 = side * (span_half * (1.0 - math.sin(ang0) * 0.96))
            z0 = rise * math.sin(ang0 * 1.12)
            x1 = side * (span_half * (1.0 - math.sin(ang1) * 0.96))
            z1 = rise * math.sin(ang1 * 1.12)
            mid = Vector(((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5))
            d = Vector((x1 - x0, 0.0, z1 - z0))
            length = d.length + 0.06
            angle_y = -math.atan2(d.z, d.x)
            add_beveled_box(bm, (length, 0.56, 0.42), center=mid, rot=(0.0, angle_y, 0.0), bevel=0.035, segs=2)

    # Prominent carved keystone at apex
    add_beveled_box(bm, (0.46, 0.68, 0.62), center=(0.0, 0.0, rise + 0.06), bevel=0.04, segs=2)

    create_obj_from_bm("VaultArch", bm, stone_mat, uv_scale=0.45, smooth=True)
    export_glb("vault_arch.glb")


# =============================================================================
# 3. WALL SCONCE BRAZIER (mounts to wall at Y=0, extends along +Y)
# =============================================================================
def build_wall_sconce():
    clear_scene()
    iron_mat = make_material("ForgedIron", (0.20, 0.20, 0.23), 0.85, 0.42)
    ember_mat = make_material("EmberBed", (0.95, 0.28, 0.06), 0.0, 0.8, emission=(1.0, 0.35, 0.08))

    bm = bmesh.new()
    # Backplate
    add_beveled_box(bm, (0.22, 0.06, 0.52), center=(0, 0.03, -0.15), bevel=0.015, segs=2)
    # Angled support arm
    add_beveled_box(bm, (0.06, 0.36, 0.06), center=(0, 0.20, -0.18), rot=(0.45, 0, 0), bevel=0.01, segs=1)
    # Vertical sconce stem
    bmesh.ops.create_cone(
        bm, cap_ends=True, segments=12, radius1=0.04, radius2=0.07, depth=0.38,
        matrix=Matrix.Translation((0, 0.34, -0.18))
    )
    # Ribbed iron fire basket rings
    add_torus_to_bm(bm, 0.16, 0.022, 16, 8, Matrix.Translation((0, 0.34, 0.02)))
    add_torus_to_bm(bm, 0.20, 0.022, 16, 8, Matrix.Translation((0, 0.34, 0.14)))
    for k in range(6):
        a = 2.0 * math.pi * k / 6
        cx = math.cos(a) * 0.17
        cy = 0.34 + math.sin(a) * 0.17
        add_beveled_box(bm, (0.025, 0.025, 0.22), center=(cx, cy, 0.06), rot=(0, 0, a), bevel=0.005, segs=1)
    create_obj_from_bm("WallSconceIron", bm, iron_mat, uv_scale=1.5, smooth=True)

    # Glowing ember mound inside basket
    bm_e = bmesh.new()
    bmesh.ops.create_icosphere(bm_e, subdivisions=2, radius=0.14, matrix=Matrix.Translation((0, 0.34, 0.06)) @ Matrix.Diagonal((1.0, 1.0, 0.65, 1.0)))
    create_obj_from_bm("WallSconceEmbers", bm_e, ember_mat, uv_scale=2.0, smooth=True)
    export_glb("wall_sconce.glb")


# =============================================================================
# 4. STANDING IRON BRAZIER (height ~1.18m)
# =============================================================================
def build_standing_brazier():
    clear_scene()
    iron_mat = make_material("ForgedIron", (0.19, 0.19, 0.22), 0.85, 0.44)
    ember_mat = make_material("EmberBed", (1.0, 0.30, 0.06), 0.0, 0.8, emission=(1.0, 0.38, 0.08))

    bm = bmesh.new()
    # Heavy stone/iron base ring
    add_torus_to_bm(bm, 0.42, 0.055, 18, 8, Matrix.Translation((0, 0, 0.06)))
    # 3 sturdy angled tripod legs
    for k in range(3):
        a = 2.0 * math.pi * k / 3.0
        lx = math.cos(a) * 0.28
        ly = math.sin(a) * 0.28
        m = Matrix.Translation((lx, ly, 0.52)) @ Euler((0, 0, a), 'XYZ').to_matrix().to_4x4() @ Euler((0, -0.22, 0), 'XYZ').to_matrix().to_4x4()
        bmesh.ops.create_cube(bm, size=1.0, matrix=m @ Matrix.Diagonal((0.08, 0.08, 1.02, 1.0)))
    # Mid structural collar ring
    add_torus_to_bm(bm, 0.26, 0.035, 18, 8, Matrix.Translation((0, 0, 0.56)))
    # Flared fire bowl
    bmesh.ops.create_cone(
        bm, cap_ends=True, segments=16, radius1=0.22, radius2=0.46, depth=0.34,
        matrix=Matrix.Translation((0, 0, 1.02))
    )
    add_torus_to_bm(bm, 0.46, 0.045, 20, 8, Matrix.Translation((0, 0, 1.18)))
    create_obj_from_bm("BrazierIron", bm, iron_mat, uv_scale=1.2, smooth=True)

    bm_e = bmesh.new()
    bmesh.ops.create_icosphere(bm_e, subdivisions=2, radius=0.38, matrix=Matrix.Translation((0, 0, 1.14)) @ Matrix.Diagonal((1.0, 1.0, 0.42, 1.0)))
    create_obj_from_bm("BrazierEmbers", bm_e, ember_mat, uv_scale=2.0, smooth=True)
    export_glb("standing_brazier.glb")


# =============================================================================
# 5. IRON PORTCULLIS GATE (width = 7.8m along X, height = 4.6m along Z)
# =============================================================================
def build_iron_portcullis():
    clear_scene()
    iron_mat = make_material("PortcullisIron", (0.20, 0.20, 0.24), 0.88, 0.40)
    bm = bmesh.new()

    width = 7.8
    height = 4.6
    # Outer frame beams
    add_beveled_box(bm, (width, 0.24, 0.24), center=(0, 0, height - 0.12), bevel=0.02, segs=1)
    add_beveled_box(bm, (0.24, 0.24, height), center=(-width * 0.5 + 0.12, 0, height * 0.5), bevel=0.02, segs=1)
    add_beveled_box(bm, (0.24, 0.24, height), center=( width * 0.5 - 0.12, 0, height * 0.5), bevel=0.02, segs=1)

    # 13 vertical forged bars with sharp bottom spikes
    num_bars = 13
    for i in range(num_bars):
        x = -width * 0.46 + (width * 0.92) * (i / (num_bars - 1))
        bmesh.ops.create_cone(
            bm, cap_ends=True, segments=10, radius1=0.055, radius2=0.055, depth=height - 0.35,
            matrix=Matrix.Translation((x, 0, height * 0.5 + 0.15))
        )
        # Bottom spike
        bmesh.ops.create_cone(
            bm, cap_ends=True, segments=8, radius1=0.06, radius2=0.005, depth=0.34,
            matrix=Matrix.Translation((x, 0, 0.17)) @ Euler((math.pi, 0, 0), 'XYZ').to_matrix().to_4x4()
        )
    # 3 heavy horizontal riveted crossbars
    for hz in (1.1, 2.3, 3.5):
        add_beveled_box(bm, (width - 0.2, 0.18, 0.16), center=(0, 0, hz), bevel=0.02, segs=1)

    create_obj_from_bm("IronPortcullis", bm, iron_mat, uv_scale=0.8, smooth=True)
    export_glb("iron_portcullis.glb")


# =============================================================================
# 6. HANGING IRON CHAIN (origin at ceiling Z=0, hangs down to -2.6m)
# =============================================================================
def build_hanging_chain():
    clear_scene()
    iron_mat = make_material("ChainIron", (0.20, 0.20, 0.23), 0.88, 0.42)
    bm = bmesh.new()

    # Ceiling mount plate
    add_beveled_box(bm, (0.30, 0.30, 0.08), center=(0, 0, -0.04), bevel=0.015, segs=1)
    # 12 interlocked oval torus links
    for i in range(12):
        z = -0.18 - i * 0.20
        rot_z = (math.pi * 0.5) if (i % 2 == 1) else 0.0
        m = (Matrix.Translation((0, 0, z))
             @ Euler((0, 0, rot_z), 'XYZ').to_matrix().to_4x4()
             @ Euler((math.pi * 0.5, 0, 0), 'XYZ').to_matrix().to_4x4()
             @ Matrix.Diagonal((0.75, 1.22, 1.0, 1.0)))
        add_torus_to_bm(bm, 0.11, 0.026, 14, 7, m)

    create_obj_from_bm("HangingChain", bm, iron_mat, uv_scale=2.0, smooth=True)
    export_glb("hanging_chain.glb")


# =============================================================================
# 7. STONE SARCOPHAGUS / KEY ALTAR (2.2m x 1.1m x 1.05m)
# =============================================================================
def build_stone_sarcophagus():
    clear_scene()
    stone_mat = make_material("SarcophagusStone", (0.30, 0.29, 0.30), 0.0, 0.80)
    bm = bmesh.new()

    # Stepped plinth
    add_beveled_box(bm, (2.35, 1.25, 0.20), center=(0, 0, 0.10), bevel=0.03, segs=2)
    # Main tomb body
    add_beveled_box(bm, (2.05, 0.98, 0.62), center=(0, 0, 0.50), bevel=0.04, segs=2)
    # Sculpted gabled lid
    add_beveled_box(bm, (2.18, 1.08, 0.18), center=(0, 0, 0.89), bevel=0.04, segs=2)
    add_beveled_box(bm, (1.85, 0.72, 0.12), center=(0, 0, 1.02), bevel=0.04, segs=2)

    create_obj_from_bm("StoneSarcophagus", bm, stone_mat, uv_scale=0.6, smooth=True)
    export_glb("stone_sarcophagus.glb")


# =============================================================================
# 8. SCULPTED BONE & SKULL CLUSTER
# =============================================================================
def build_bone_cluster():
    clear_scene()
    bone_mat = make_material("AgedBone", (0.76, 0.71, 0.60), 0.0, 0.68)
    bm = bmesh.new()

    # Sculpted cranium with eye sockets & jaw taper
    ret = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.17)
    for v in ret["verts"]:
        p = v.co
        # Elongate slightly front-to-back (+Y forward in Blender)
        p.x *= 0.88
        p.y *= 1.05
        if p.z < -0.02:
            jaw = min(1.0, (-p.z - 0.02) / 0.15)
            p.x *= (1.0 - 0.32 * jaw)
        if p.y > 0.06:
            eye_z = math.exp(-((p.z - 0.01) * 26.0) ** 2)
            eye_x = math.exp(-((abs(p.x) - 0.06) * 28.0) ** 2)
            p.y -= 0.045 * eye_z * eye_x
        p.z += 0.15
        p.x += 0.12

    # 4 scattered femurs (shaft + rounded condyle knobs)
    bones = [
        ((-0.18, 0.08, 0.05), 0.4),
        ((0.05, -0.22, 0.05), 1.9),
        ((-0.26, -0.15, 0.05), -0.8),
        ((0.24, 0.20, 0.05), 2.5),
    ]
    for pos, yaw in bones:
        m = Matrix.Translation(pos) @ Euler((0, 0, yaw), 'XYZ').to_matrix().to_4x4() @ Euler((0, math.pi * 0.5, 0), 'XYZ').to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.028, radius2=0.028, depth=0.44, matrix=m)
        for end_z in (-0.22, 0.22):
            bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.045, matrix=m @ Matrix.Translation((0, 0, end_z)))

    create_obj_from_bm("BoneCluster", bm, bone_mat, uv_scale=2.0, smooth=True)
    export_glb("bone_cluster.glb")


def _add_sculpted_skull(bm, center=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
    m = Matrix.Translation(center) @ Euler(rot, 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((scale, scale, scale, 1.0))
    ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.15)
    for v in ret["verts"]:
        p = v.co
        p.x *= 0.88
        p.y *= 1.05
        if p.z < -0.02:
            jaw = min(1.0, (-p.z - 0.02) / 0.14)
            p.x *= (1.0 - 0.34 * jaw)
        if p.y > 0.05:
            eye_z = math.exp(-((p.z - 0.01) * 26.0) ** 2)
            eye_x = math.exp(-((abs(p.x) - 0.055) * 28.0) ** 2)
            p.y -= 0.04 * eye_z * eye_x
        v.co = m @ p


# =============================================================================
# 9. HANGING IRON GIBBET CAGE (origin at ceiling Z=0, hangs down to -3.15m)
# =============================================================================
def build_hanging_cage():
    clear_scene()
    iron_mat = make_material("CageIron", (0.16, 0.16, 0.19), 0.86, 0.48)
    bone_mat = make_material("CageBone", (0.58, 0.54, 0.46), 0.0, 0.82)

    bm = bmesh.new()
    # Ceiling mount plate + 6 suspension chain links
    add_beveled_box(bm, (0.34, 0.34, 0.08), center=(0, 0, -0.04), bevel=0.015, segs=1)
    for i in range(6):
        z = -0.18 - i * 0.19
        rot_z = (math.pi * 0.5) if (i % 2 == 1) else 0.0
        m = (Matrix.Translation((0, 0, z))
             @ Euler((0, 0, rot_z), 'XYZ').to_matrix().to_4x4()
             @ Euler((math.pi * 0.5, 0, 0), 'XYZ').to_matrix().to_4x4()
             @ Matrix.Diagonal((0.75, 1.22, 1.0, 1.0)))
        add_torus_to_bm(bm, 0.10, 0.024, 12, 6, m)

    # Top forged suspension cone bars (4 struts from hook ring to upper hoop)
    cage_top = -1.62
    cage_bot = -3.02
    cage_r = 0.52
    add_torus_to_bm(bm, 0.12, 0.028, 12, 6, Matrix.Translation((0, 0, -1.32)))
    for i in range(4):
        ang = i * math.pi * 0.5 + math.pi * 0.25
        p0 = Vector((0.0, 0.0, -1.32))
        p1 = Vector((math.cos(ang) * cage_r, math.sin(ang) * cage_r, cage_top))
        mid = (p0 + p1) * 0.5
        diff = p1 - p0
        length = diff.length
        q = Vector((0, 0, 1)).rotation_difference(diff.normalized()).to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.022, radius2=0.022,
                              depth=length, matrix=Matrix.Translation(mid) @ q)

    # 3 horizontal iron hoops
    for hz in (cage_top, (cage_top + cage_bot) * 0.5, cage_bot):
        add_torus_to_bm(bm, cage_r, 0.032, 18, 8, Matrix.Translation((0, 0, hz)))

    # 10 vertical forged bars
    for i in range(10):
        ang = i * (2.0 * math.pi / 10.0)
        bx, by = math.cos(ang) * cage_r, math.sin(ang) * cage_r
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.020, radius2=0.020,
                              depth=(cage_top - cage_bot),
                              matrix=Matrix.Translation((bx, by, (cage_top + cage_bot) * 0.5)))

    # Bottom iron grate crossbars
    for off in (-0.30, -0.10, 0.10, 0.30):
        span = 2.0 * math.sqrt(max(0.04, cage_r * cage_r - off * off))
        add_beveled_box(bm, (span, 0.04, 0.04), center=(0, off, cage_bot), bevel=0.005, segs=1)
        add_beveled_box(bm, (0.04, span, 0.04), center=(off, 0, cage_bot + 0.02), bevel=0.005, segs=1)

    create_obj_from_bm("HangingCageIron", bm, iron_mat, uv_scale=1.6, smooth=True)

    # Slumped matte skull & ribcage remains resting on cage floor
    bm_bone = bmesh.new()
    _add_sculpted_skull(bm_bone, center=(0.14, 0.08, cage_bot + 0.16), rot=(0.35, 0.2, 0.7), scale=0.95)
    for r_i in range(4):
        rz = cage_bot + 0.14 + r_i * 0.055
        add_torus_to_bm(bm_bone, 0.15, 0.018, 12, 6,
                        Matrix.Translation((-0.12, -0.05, rz)) @ Euler((0.25, 0.45, 0.3), 'XYZ').to_matrix().to_4x4())
    create_obj_from_bm("HangingCageRemains", bm_bone, bone_mat, uv_scale=2.0, smooth=True)
    export_glb("hanging_cage.glb")


# =============================================================================
# 10. FALLEN CHALLENGER (Low <0.52m, slumped, matte — never confused with live foes)
# =============================================================================
def build_fallen_challenger():
    clear_scene()
    bone_mat = make_material("FallenBone", (0.50, 0.46, 0.39), 0.0, 0.88)
    rust_mat = make_material("RustedIron", (0.24, 0.14, 0.11), 0.55, 0.84)
    wood_mat = make_material("CharredShaft", (0.16, 0.12, 0.09), 0.0, 0.90)

    # Slumped skeletal remains (low profile, max Z ~0.44m)
    bm_bone = bmesh.new()
    # Bowed ribcage lying on its side
    for i in range(5):
        off_y = -0.18 + i * 0.07
        rad = 0.15 - abs(i - 2) * 0.02
        add_torus_to_bm(bm_bone, rad, 0.018, 12, 6,
                        Matrix.Translation((0.0, off_y, 0.16)) @ Euler((1.15, 0.30, 0.2), 'XYZ').to_matrix().to_4x4())
    # Spine segments
    bmesh.ops.create_cone(bm_bone, cap_ends=True, segments=8, radius1=0.032, radius2=0.028, depth=0.42,
                          matrix=Matrix.Translation((0.0, -0.02, 0.13)) @ Euler((1.42, 0.15, 0.1), 'XYZ').to_matrix().to_4x4())
    # Downward-tilted slumped skull
    _add_sculpted_skull(bm_bone, center=(0.06, 0.26, 0.17), rot=(0.65, 0.30, -0.45), scale=1.0)
    # Sprawled femurs & arm bones flat on floor
    limbs = [
        ((-0.22, -0.34, 0.05), (0.0, math.pi * 0.5, 0.55), 0.44),
        ((0.18, -0.38, 0.05), (0.0, math.pi * 0.5, -0.35), 0.46),
        ((-0.26, 0.14, 0.05), (0.0, math.pi * 0.5, 1.15), 0.36),
        ((0.28, 0.08, 0.05), (0.0, math.pi * 0.5, -1.05), 0.34),
    ]
    for pos, rot, ln in limbs:
        m = Matrix.Translation(pos) @ Euler(rot, 'XYZ').to_matrix().to_4x4()
        bmesh.ops.create_cone(bm_bone, cap_ends=True, segments=8, radius1=0.024, radius2=0.024, depth=ln, matrix=m)
    create_obj_from_bm("FallenRemains", bm_bone, bone_mat, uv_scale=2.0, smooth=True)

    # Cracked rusted iron kite shield half-resting beside torso (max Z ~0.34m)
    bm_sh = bmesh.new()
    add_beveled_box(bm_sh, (0.52, 0.68, 0.055), center=(-0.42, -0.05, 0.14), rot=(0.24, -0.42, 0.35), bevel=0.02, segs=1)
    # Shield boss & iron rim rivets
    bmesh.ops.create_icosphere(bm_sh, subdivisions=2, radius=0.09,
                               matrix=Matrix.Translation((-0.40, -0.04, 0.18)) @ Matrix.Diagonal((1.0, 1.0, 0.45, 1.0)))
    # Broken mace head lying on the right
    bmesh.ops.create_icosphere(bm_sh, subdivisions=1, radius=0.09,
                               matrix=Matrix.Translation((0.48, 0.24, 0.09)))
    for i in range(6):
        ang = i * (2.0 * math.pi / 6.0)
        add_beveled_box(bm_sh, (0.18, 0.025, 0.08), center=(0.48, 0.24, 0.09), rot=(0, 0, ang), bevel=0.005, segs=1)
    create_obj_from_bm("FallenShieldAndMaceHead", bm_sh, rust_mat, uv_scale=1.5, smooth=True)

    # Snapped wooden mace haft
    bm_w = bmesh.new()
    bmesh.ops.create_cone(bm_w, cap_ends=True, segments=8, radius1=0.022, radius2=0.026, depth=0.52,
                          matrix=Matrix.Translation((0.36, -0.02, 0.04)) @ Euler((0, math.pi * 0.5, 1.15), 'XYZ').to_matrix().to_4x4())
    create_obj_from_bm("FallenMaceHaft", bm_w, wood_mat, uv_scale=2.0, smooth=True)
    export_glb("fallen_challenger.glb")


# =============================================================================
# 11. IRON-BOUND RITUAL ALTAR (1.9m x 1.1m x 1.15m)
# =============================================================================
def build_ritual_altar():
    clear_scene()
    stone_mat = make_material("AltarObsidian", (0.14, 0.13, 0.16), 0.12, 0.72)
    iron_mat = make_material("AltarIron", (0.18, 0.18, 0.21), 0.88, 0.44)
    blood_mat = make_material("AltarBasin", (0.28, 0.02, 0.025), 0.05, 0.12)
    bone_mat = make_material("AltarSkulls", (0.64, 0.59, 0.50), 0.0, 0.78)

    bm_s = bmesh.new()
    # Stepped sacrificial plinth + main monolith + overhanging slab
    add_beveled_box(bm_s, (2.10, 1.32, 0.18), center=(0, 0, 0.09), bevel=0.03, segs=2)
    add_beveled_box(bm_s, (1.62, 0.88, 0.72), center=(0, 0, 0.54), bevel=0.04, segs=2)
    add_beveled_box(bm_s, (1.92, 1.12, 0.16), center=(0, 0, 0.96), bevel=0.035, segs=2)
    # Raised perimeter rim around sacrificial basin
    add_beveled_box(bm_s, (1.92, 0.10, 0.09), center=(0,  0.51, 1.07), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (1.92, 0.10, 0.09), center=(0, -0.51, 1.07), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (0.10, 0.92, 0.09), center=( 0.91, 0, 1.07), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (0.10, 0.92, 0.09), center=(-0.91, 0, 1.07), bevel=0.015, segs=1)
    create_obj_from_bm("AltarStone", bm_s, stone_mat, uv_scale=0.6, smooth=True)

    # Wet glistening blood basin pool inside rim
    bm_bl = bmesh.new()
    add_beveled_box(bm_bl, (1.68, 0.88, 0.04), center=(0, 0, 1.055), bevel=0.005, segs=1)
    create_obj_from_bm("AltarBloodPool", bm_bl, blood_mat, uv_scale=1.0, smooth=True)

    # Forged-iron corner bindings, shackles & upward iron spikes
    bm_i = bmesh.new()
    for sx in (-0.90, 0.90):
        for sy in (-0.50, 0.50):
            add_beveled_box(bm_i, (0.14, 0.14, 0.92), center=(sx * 0.92, sy * 0.92, 0.56), bevel=0.015, segs=1)
            bmesh.ops.create_cone(bm_i, cap_ends=True, segments=6, radius1=0.055, radius2=0.008, depth=0.34,
                                  matrix=Matrix.Translation((sx, sy, 1.24)))
            # Hanging shackle ring on each end
            add_torus_to_bm(bm_i, 0.09, 0.020, 12, 6,
                            Matrix.Translation((sx * 1.04, sy * 0.65, 0.68)) @ Euler((0, math.pi * 0.5, 0), 'XYZ').to_matrix().to_4x4())
    create_obj_from_bm("AltarIron", bm_i, iron_mat, uv_scale=1.5, smooth=True)

    # 4 skulls nested along the stepped base plinth
    bm_b = bmesh.new()
    for pos, yaw in [((-0.55, 0.54, 0.29), 0.2), ((0.55, 0.54, 0.29), -0.3),
                     ((-0.55, -0.54, 0.29), 2.9), ((0.55, -0.54, 0.29), -2.8)]:
        _add_sculpted_skull(bm_b, center=pos, rot=(0.05, 0.0, yaw), scale=0.92)
    create_obj_from_bm("AltarSkulls", bm_b, bone_mat, uv_scale=2.0, smooth=True)
    export_glb("ritual_altar.glb")


# =============================================================================
# 12. SKULL-STACKED EMBER BRAZIER / MONUMENT (1.35m wide, 1.65m tall)
# =============================================================================
def build_skull_pile_brazier():
    clear_scene()
    iron_mat = make_material("PyreIron", (0.16, 0.15, 0.18), 0.86, 0.45)
    bone_mat = make_material("PyreBone", (0.62, 0.57, 0.48), 0.0, 0.80)
    ember_mat = make_material("PyreEmbers", (0.95, 0.28, 0.04), 0.0, 0.42, emission=(1.0, 0.32, 0.05))

    # Heavy iron-banded octagonal plinth & spiked cage bowl
    bm_i = bmesh.new()
    bmesh.ops.create_cone(bm_i, cap_ends=True, segments=8, radius1=0.68, radius2=0.58, depth=0.22,
                          matrix=Matrix.Translation((0, 0, 0.11)))
    bmesh.ops.create_cone(bm_i, cap_ends=True, segments=8, radius1=0.46, radius2=0.54, depth=0.72,
                          matrix=Matrix.Translation((0, 0, 0.56)))
    # Flared iron fire-basket ribs
    add_torus_to_bm(bm_i, 0.62, 0.045, 16, 8, Matrix.Translation((0, 0, 0.94)))
    add_torus_to_bm(bm_i, 0.72, 0.040, 16, 8, Matrix.Translation((0, 0, 1.32)))
    for i in range(8):
        ang = i * (2.0 * math.pi / 8.0)
        cx, cy = math.cos(ang) * 0.68, math.sin(ang) * 0.68
        bmesh.ops.create_cone(bm_i, cap_ends=True, segments=6, radius1=0.038, radius2=0.012, depth=0.68,
                              matrix=Matrix.Translation((cx, cy, 1.24)) @ Euler((math.sin(ang) * 0.18, -math.cos(ang) * 0.18, 0), 'XYZ').to_matrix().to_4x4())
    create_obj_from_bm("PyreIron", bm_i, iron_mat, uv_scale=1.2, smooth=True)

    # Stacked ring of matte skulls around the plinth & piled in the basket
    bm_b = bmesh.new()
    for i in range(6):
        ang = i * (2.0 * math.pi / 6.0)
        _add_sculpted_skull(bm_b, center=(math.cos(ang) * 0.48, math.sin(ang) * 0.48, 0.30),
                            rot=(0.1, 0.0, ang - math.pi * 0.5), scale=0.88)
    for i in range(7):
        ang = i * (2.0 * math.pi / 7.0) + 0.3
        _add_sculpted_skull(bm_b, center=(math.cos(ang) * 0.38, math.sin(ang) * 0.38, 1.06),
                            rot=(-0.15, 0.1, ang - math.pi * 0.5), scale=0.92)
    _add_sculpted_skull(bm_b, center=(0.0, 0.0, 1.22), rot=(0.25, 0.1, 0.4), scale=1.02)
    create_obj_from_bm("PyreSkulls", bm_b, bone_mat, uv_scale=2.0, smooth=True)

    # Glowing ember coal mound nestled among the upper skulls
    bm_e = bmesh.new()
    ret = bmesh.ops.create_icosphere(bm_e, subdivisions=2, radius=0.46, matrix=Matrix.Translation((0, 0, 1.04)) @ Matrix.Diagonal((1.0, 1.0, 0.48, 1.0)))
    for v in ret["verts"]:
        v.co.z += 0.035 * math.sin(v.co.x * 16.0) * math.cos(v.co.y * 16.0)
    create_obj_from_bm("PyreEmbers", bm_e, ember_mat, uv_scale=1.5, smooth=True)
    export_glb("skull_pile_brazier.glb")


if __name__ == "__main__":
    only_dread = "--only-dread" in sys.argv
    print(f"Building Gothic architectural .glb kit into {OUT_DIR}...")
    if not only_dread:
        build_gothic_pillar()
        build_vault_arch()
        build_wall_sconce()
        build_standing_brazier()
        build_iron_portcullis()
        build_hanging_chain()
        build_stone_sarcophagus()
        build_bone_cluster()
    build_hanging_cage()
    build_fallen_challenger()
    build_ritual_altar()
    build_skull_pile_brazier()
    print("Blender .glb kit built successfully.")
