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


# =============================================================================
# 13. FACILITY CONSOLE DESK (1.55m wide, 1.32m tall)
# =============================================================================
def build_facility_console():
    clear_scene()
    steel_mat = make_material("ConsoleSteel", (0.26, 0.29, 0.33), 0.72, 0.42)
    dark_mat = make_material("ConsoleTrim", (0.12, 0.14, 0.16), 0.55, 0.50)
    screen_cyan = make_material("ConsoleScreenCyan", (0.14, 0.78, 0.92), 0.0, 0.18, emission=(0.18, 0.85, 1.0))
    screen_amber = make_material("ConsoleScreenAmber", (0.95, 0.62, 0.14), 0.0, 0.18, emission=(1.0, 0.68, 0.18))

    bm_s = bmesh.new()
    # Base legs and main desk chassis
    add_beveled_box(bm_s, (1.50, 0.72, 0.10), center=(0, 0, 0.05), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (0.16, 0.64, 0.78), center=(-0.62, 0, 0.44), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (0.16, 0.64, 0.78), center=(0.62, 0, 0.44), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (1.10, 0.46, 0.66), center=(0, -0.06, 0.44), bevel=0.015, segs=1)
    # Desk worktop & angled monitor housing
    add_beveled_box(bm_s, (1.56, 0.78, 0.08), center=(0, 0.02, 0.86), bevel=0.015, segs=1)
    add_beveled_box(bm_s, (1.46, 0.34, 0.44), center=(0, -0.18, 1.10), bevel=0.02, segs=1)
    create_obj_from_bm("ConsoleBody", bm_s, steel_mat, uv_scale=1.0, smooth=False)

    # Keyboard deck & monitor bezels
    bm_d = bmesh.new()
    add_beveled_box(bm_d, (0.92, 0.26, 0.05), center=(0, 0.16, 0.92), bevel=0.01, segs=1)
    add_beveled_box(bm_d, (0.64, 0.06, 0.34), center=(-0.35, 0.01, 1.12), bevel=0.01, segs=1)
    add_beveled_box(bm_d, (0.64, 0.06, 0.34), center=(0.35, 0.01, 1.12), bevel=0.01, segs=1)
    create_obj_from_bm("ConsoleTrim", bm_d, dark_mat, uv_scale=1.2, smooth=False)

    # Left cyan telemetry display
    bm_c = bmesh.new()
    add_beveled_box(bm_c, (0.56, 0.03, 0.26), center=(-0.35, 0.035, 1.12), bevel=0.004, segs=1)
    create_obj_from_bm("ScreenLeft", bm_c, screen_cyan, uv_scale=1.0, smooth=False)

    # Right amber alert display
    bm_a = bmesh.new()
    add_beveled_box(bm_a, (0.56, 0.03, 0.26), center=(0.35, 0.035, 1.12), bevel=0.004, segs=1)
    create_obj_from_bm("ScreenRight", bm_a, screen_amber, uv_scale=1.0, smooth=False)
    export_glb("facility_console.glb")


# =============================================================================
# 14. MILITARY SUPPLY CRATE (1.15m x 0.85m x 0.78m)
# =============================================================================
def build_supply_crate():
    clear_scene()
    olive_mat = make_material("CrateOlive", (0.24, 0.29, 0.21), 0.12, 0.68)
    steel_mat = make_material("CrateSteel", (0.20, 0.22, 0.24), 0.78, 0.42)
    stripe_mat = make_material("CrateStripe", (0.82, 0.64, 0.14), 0.05, 0.55)

    bm_o = bmesh.new()
    add_beveled_box(bm_o, (1.10, 0.80, 0.64), center=(0, 0, 0.34), bevel=0.02, segs=1)
    add_beveled_box(bm_o, (1.14, 0.84, 0.14), center=(0, 0, 0.71), bevel=0.02, segs=1)
    create_obj_from_bm("CrateBody", bm_o, olive_mat, uv_scale=1.0, smooth=False)

    bm_s = bmesh.new()
    # Corner bumpers & reinforcement bands
    for sx in (-0.54, 0.54):
        for sy in (-0.39, 0.39):
            add_beveled_box(bm_s, (0.09, 0.09, 0.78), center=(sx, sy, 0.39), bevel=0.01, segs=1)
    for sx in (-0.28, 0.28):
        add_beveled_box(bm_s, (0.06, 0.85, 0.08), center=(sx, 0, 0.64), bevel=0.006, segs=1)
        add_beveled_box(bm_s, (0.08, 0.05, 0.14), center=(sx, 0.42, 0.60), bevel=0.006, segs=1)
    create_obj_from_bm("CrateSteel", bm_s, steel_mat, uv_scale=1.5, smooth=False)

    bm_y = bmesh.new()
    add_beveled_box(bm_y, (0.52, 0.82, 0.06), center=(0, 0, 0.46), bevel=0.004, segs=1)
    create_obj_from_bm("CrateStripe", bm_y, stripe_mat, uv_scale=1.0, smooth=False)
    export_glb("supply_crate.glb")


# =============================================================================
# 15. RESEARCH SERVER / CONTAINMENT RACK (0.95m x 0.75m x 2.25m)
# =============================================================================
def build_server_rack():
    clear_scene()
    frame_mat = make_material("RackFrame", (0.18, 0.20, 0.23), 0.78, 0.38)
    blade_mat = make_material("RackBlade", (0.10, 0.11, 0.13), 0.55, 0.52)
    led_cyan = make_material("RackLedCyan", (0.18, 0.90, 0.72), 0.0, 0.20, emission=(0.20, 1.0, 0.78))
    led_amber = make_material("RackLedAmber", (1.0, 0.52, 0.10), 0.0, 0.20, emission=(1.0, 0.55, 0.12))

    bm_f = bmesh.new()
    add_beveled_box(bm_f, (0.94, 0.72, 2.22), center=(0, 0, 1.11), bevel=0.02, segs=1)
    create_obj_from_bm("RackChassis", bm_f, frame_mat, uv_scale=1.0, smooth=False)

    bm_b = bmesh.new()
    for i in range(6):
        z = 0.32 + i * 0.32
        add_beveled_box(bm_b, (0.80, 0.05, 0.24), center=(0, 0.355, z), bevel=0.006, segs=1)
    create_obj_from_bm("RackBlades", bm_b, blade_mat, uv_scale=1.4, smooth=False)

    bm_c = bmesh.new()
    bm_a = bmesh.new()
    for i in range(6):
        z = 0.32 + i * 0.32
        add_beveled_box(bm_c, (0.16, 0.02, 0.03), center=(-0.24, 0.382, z + 0.04), bevel=0.002, segs=1)
        if i % 2 == 1:
            add_beveled_box(bm_a, (0.08, 0.02, 0.03), center=(0.26, 0.382, z + 0.04), bevel=0.002, segs=1)
        else:
            add_beveled_box(bm_c, (0.08, 0.02, 0.03), center=(0.26, 0.382, z + 0.04), bevel=0.002, segs=1)
    create_obj_from_bm("RackLedsCyan", bm_c, led_cyan, uv_scale=1.0, smooth=False)
    create_obj_from_bm("RackLedsAmber", bm_a, led_amber, uv_scale=1.0, smooth=False)
    export_glb("server_rack.glb")


# =============================================================================
# 16. CEILING FLUORESCENT LIGHT FIXTURE (1.85m long, mounted at z=0)
# =============================================================================
def build_fluorescent_fixture():
    clear_scene()
    housing_mat = make_material("LightHousing", (0.72, 0.74, 0.78), 0.55, 0.36)
    tube_mat = make_material("LightTube", (0.96, 0.98, 1.0), 0.0, 0.12, emission=(0.95, 0.98, 1.0))

    bm_h = bmesh.new()
    add_beveled_box(bm_h, (1.84, 0.36, 0.08), center=(0, 0, -0.04), bevel=0.01, segs=1)
    add_beveled_box(bm_h, (0.08, 0.38, 0.14), center=(-0.88, 0, -0.07), bevel=0.008, segs=1)
    add_beveled_box(bm_h, (0.08, 0.38, 0.14), center=(0.88, 0, -0.07), bevel=0.008, segs=1)
    create_obj_from_bm("FixtureHousing", bm_h, housing_mat, uv_scale=1.0, smooth=False)

    bm_t = bmesh.new()
    for sy in (-0.08, 0.08):
        bmesh.ops.create_cone(
            bm_t, cap_ends=True, segments=10, radius1=0.028, radius2=0.028, depth=1.68,
            matrix=Matrix.Translation((0, sy, -0.105)) @ Euler((0, math.pi * 0.5, 0), 'XYZ').to_matrix().to_4x4()
        )
    create_obj_from_bm("FixtureTubes", bm_t, tube_mat, uv_scale=1.0, smooth=True)
    export_glb("fluorescent_fixture.glb")


# =============================================================================
# 17. SECURITY "IN CASE OF EMERGENCY" WEAPON CASE (0.95m wide, 1.48m tall)
# =============================================================================
def build_emergency_case():
    clear_scene()
    ped_mat = make_material("EmergSteel", (0.22, 0.24, 0.27), 0.76, 0.40)
    red_mat = make_material("EmergRed", (0.76, 0.12, 0.10), 0.25, 0.38)
    glow_mat = make_material("EmergGlow", (1.0, 0.72, 0.20), 0.0, 0.18, emission=(1.0, 0.70, 0.18))

    # Pedestal stand + rear backing cabinet
    bm_p = bmesh.new()
    add_beveled_box(bm_p, (0.86, 0.54, 0.12), center=(0, 0, 0.06), bevel=0.015, segs=1)
    add_beveled_box(bm_p, (0.58, 0.40, 0.56), center=(0, -0.02, 0.40), bevel=0.015, segs=1)
    # Recessed backplate for the floating revolver
    add_beveled_box(bm_p, (0.82, 0.10, 0.72), center=(0, -0.18, 1.04), bevel=0.012, segs=1)
    create_obj_from_bm("EmergencyPedestal", bm_p, ped_mat, uv_scale=1.0, smooth=False)

    # High-visibility red safety cabinet frame (open front so player sees revolver inside)
    bm_r = bmesh.new()
    add_beveled_box(bm_r, (0.90, 0.46, 0.09), center=(0, 0.0, 0.69), bevel=0.012, segs=1)
    add_beveled_box(bm_r, (0.90, 0.46, 0.09), center=(0, 0.0, 1.42), bevel=0.012, segs=1)
    add_beveled_box(bm_r, (0.09, 0.44, 0.74), center=(-0.41, 0.0, 1.05), bevel=0.012, segs=1)
    add_beveled_box(bm_r, (0.09, 0.44, 0.74), center=(0.41, 0.0, 1.05), bevel=0.012, segs=1)
    create_obj_from_bm("EmergencyRedFrame", bm_r, red_mat, uv_scale=1.0, smooth=False)

    # Interior amber beacon strip at top of cabinet
    bm_g = bmesh.new()
    add_beveled_box(bm_g, (0.68, 0.08, 0.04), center=(0, -0.02, 1.35), bevel=0.004, segs=1)
    create_obj_from_bm("EmergencyBeacon", bm_g, glow_mat, uv_scale=1.0, smooth=False)
    export_glb("emergency_case.glb")


# =============================================================================
# 18. WALL MONITOR BANK (2.05m wide, 2.15m tall, triple security screens)
# =============================================================================
def build_wall_monitor_bank():
    clear_scene()
    frame_mat = make_material("MonFrame", (0.18, 0.21, 0.25), 0.78, 0.38)
    bezel_mat = make_material("MonBezel", (0.09, 0.10, 0.12), 0.50, 0.48)
    scr_cyan = make_material("MonCyan", (0.12, 0.80, 0.96), 0.0, 0.14, emission=(0.14, 0.88, 1.0))
    scr_green = make_material("MonGreen", (0.18, 0.88, 0.48), 0.0, 0.14, emission=(0.20, 0.95, 0.52))
    scr_amber = make_material("MonAmber", (0.98, 0.60, 0.14), 0.0, 0.14, emission=(1.0, 0.64, 0.16))
    led_red = make_material("MonLedRed", (1.0, 0.20, 0.16), 0.0, 0.16, emission=(1.0, 0.22, 0.16))

    # Heavy floor-to-head stand + lower control shelf + cable trunking
    bm_f = bmesh.new()
    add_beveled_box(bm_f, (2.00, 0.44, 0.10), center=(0, 0, 0.05), bevel=0.015, segs=1)
    add_beveled_box(bm_f, (0.14, 0.34, 2.02), center=(-0.86, -0.04, 1.08), bevel=0.014, segs=1)
    add_beveled_box(bm_f, (0.14, 0.34, 2.02), center=(0.86, -0.04, 1.08), bevel=0.014, segs=1)
    add_beveled_box(bm_f, (1.88, 0.32, 0.12), center=(0, -0.04, 2.08), bevel=0.014, segs=1)
    add_beveled_box(bm_f, (1.84, 0.22, 0.92), center=(0, -0.08, 1.48), bevel=0.016, segs=1)
    # Lower angled diagnostic shelf
    add_beveled_box(bm_f, (1.76, 0.38, 0.12), center=(0, 0.06, 0.88), bevel=0.012, segs=1)
    # Rear cable conduits
    for sx in (-0.36, 0.0, 0.36):
        add_beveled_box(bm_f, (0.09, 0.10, 0.82), center=(sx, -0.10, 0.46), bevel=0.01, segs=1)
    create_obj_from_bm("MonitorFrame", bm_f, frame_mat, uv_scale=1.0, smooth=False)

    # Triple monitor bezels & lower key strip
    bm_b = bmesh.new()
    add_beveled_box(bm_b, (0.54, 0.08, 0.72), center=(-0.60, 0.05, 1.48), bevel=0.01, segs=1)
    add_beveled_box(bm_b, (0.64, 0.08, 0.76), center=(0.0, 0.06, 1.48), bevel=0.01, segs=1)
    add_beveled_box(bm_b, (0.54, 0.08, 0.72), center=(0.60, 0.05, 1.48), bevel=0.01, segs=1)
    add_beveled_box(bm_b, (1.42, 0.18, 0.05), center=(0.0, 0.14, 0.95), bevel=0.008, segs=1)
    create_obj_from_bm("MonitorBezels", bm_b, bezel_mat, uv_scale=1.2, smooth=False)

    # Left green telemetry screen + subtle bar reliefs
    bm_g = bmesh.new()
    add_beveled_box(bm_g, (0.46, 0.03, 0.62), center=(-0.60, 0.085, 1.48), bevel=0.004, segs=1)
    create_obj_from_bm("ScreenGreen", bm_g, scr_green, uv_scale=1.0, smooth=False)

    # Center cyan wide radar/map screen
    bm_c = bmesh.new()
    add_beveled_box(bm_c, (0.56, 0.03, 0.66), center=(0.0, 0.095, 1.48), bevel=0.004, segs=1)
    create_obj_from_bm("ScreenCyan", bm_c, scr_cyan, uv_scale=1.0, smooth=False)

    # Right amber alert screen
    bm_a = bmesh.new()
    add_beveled_box(bm_a, (0.46, 0.03, 0.62), center=(0.60, 0.085, 1.48), bevel=0.004, segs=1)
    create_obj_from_bm("ScreenAmber", bm_a, scr_amber, uv_scale=1.0, smooth=False)

    # Status LEDs along top header and shelf
    bm_r = bmesh.new()
    for sx in (-0.72, -0.58, 0.58, 0.72):
        add_beveled_box(bm_r, (0.06, 0.03, 0.035), center=(sx, 0.11, 2.08), bevel=0.003, segs=1)
    create_obj_from_bm("StatusLeds", bm_r, led_red, uv_scale=1.0, smooth=False)
    export_glb("wall_monitor_bank.glb")


# =============================================================================
# 19. HOLOGRAPHIC TACTICAL / SCAN TABLE (1.45m wide, 1.62m tall with holo)
# =============================================================================
def build_holo_table():
    clear_scene()
    base_mat = make_material("HoloBase", (0.20, 0.23, 0.27), 0.78, 0.36)
    trim_mat = make_material("HoloTrim", (0.11, 0.13, 0.16), 0.65, 0.45)
    holo_cyan = make_material("HoloGlow", (0.16, 0.88, 1.0), 0.0, 0.12, emission=(0.18, 0.92, 1.0))
    holo_amber = make_material("HoloAccent", (1.0, 0.65, 0.18), 0.0, 0.15, emission=(1.0, 0.68, 0.20))

    # Octagonal heavy base, pedestal column, and splayed table rim
    bm_b = bmesh.new()
    bmesh.ops.create_cone(bm_b, cap_ends=True, segments=8, radius1=0.62, radius2=0.52, depth=0.14,
                          matrix=Matrix.Translation((0, 0, 0.07)))
    bmesh.ops.create_cone(bm_b, cap_ends=True, segments=8, radius1=0.34, radius2=0.38, depth=0.62,
                          matrix=Matrix.Translation((0, 0, 0.45)))
    bmesh.ops.create_cone(bm_b, cap_ends=True, segments=8, radius1=0.58, radius2=0.74, depth=0.18,
                          matrix=Matrix.Translation((0, 0, 0.83)))
    for i in range(4):
        ang = i * (math.pi * 0.5) + math.pi * 0.25
        add_beveled_box(bm_b, (0.12, 0.26, 0.56), center=(math.cos(ang) * 0.42, math.sin(ang) * 0.42, 0.42),
                        bevel=0.012, segs=1)
    create_obj_from_bm("HoloChassis", bm_b, base_mat, uv_scale=1.0, smooth=False)

    # Dark recessed projector dish
    bm_t = bmesh.new()
    bmesh.ops.create_cone(bm_t, cap_ends=True, segments=16, radius1=0.56, radius2=0.56, depth=0.04,
                          matrix=Matrix.Translation((0, 0, 0.925)))
    create_obj_from_bm("HoloDish", bm_t, trim_mat, uv_scale=1.2, smooth=True)

    # Glowing cyan emitter ring + floating holographic scan rings & spire wireframe
    bm_h = bmesh.new()
    add_torus_to_bm(bm_h, 0.50, 0.025, 24, 8, Matrix.Translation((0, 0, 0.95)))
    add_torus_to_bm(bm_h, 0.44, 0.014, 24, 6, Matrix.Translation((0, 0, 1.18)))
    add_torus_to_bm(bm_h, 0.30, 0.012, 20, 6, Matrix.Translation((0, 0, 1.38)))
    # Central holographic excavation terrain/tower crystal
    bmesh.ops.create_cone(bm_h, cap_ends=True, segments=6, radius1=0.22, radius2=0.05, depth=0.42,
                          matrix=Matrix.Translation((0, 0, 1.28)))
    # Floating data callout bars around perimeter
    for i in range(4):
        ang = i * (math.pi * 0.5)
        cx, cy = math.cos(ang) * 0.46, math.sin(ang) * 0.46
        add_beveled_box(bm_h, (0.14, 0.025, 0.06), center=(cx, cy, 1.28 + (i % 2) * 0.12), bevel=0.003, segs=1)
    create_obj_from_bm("HoloProjection", bm_h, holo_cyan, uv_scale=1.0, smooth=True)

    # Amber target marker hovering at apex of hologram
    bm_a = bmesh.new()
    bmesh.ops.create_icosphere(bm_a, subdivisions=1, radius=0.065, matrix=Matrix.Translation((0, 0, 1.58)))
    create_obj_from_bm("HoloApex", bm_a, holo_amber, uv_scale=1.0, smooth=False)
    export_glb("holo_table.glb")


# =============================================================================
# 20. CRYO / ARTIFACT CONTAINMENT POD (1.05m wide, 2.38m tall)
# =============================================================================
def build_cryo_containment_pod():
    clear_scene()
    steel_mat = make_material("CryoSteel", (0.22, 0.25, 0.29), 0.80, 0.36)
    hazard_mat = make_material("CryoHazard", (0.88, 0.64, 0.12), 0.12, 0.48)
    core_mat = make_material("CryoFluid", (0.14, 0.86, 0.78), 0.0, 0.10, emission=(0.16, 0.90, 0.82))
    spec_mat = make_material("CryoSpecimen", (0.16, 0.10, 0.22), 0.35, 0.40, emission=(0.45, 0.16, 0.68))

    # Heavy octagonal base, top manifold cap, and 4 external vertical struts
    bm_s = bmesh.new()
    bmesh.ops.create_cone(bm_s, cap_ends=True, segments=12, radius1=0.54, radius2=0.48, depth=0.36,
                          matrix=Matrix.Translation((0, 0, 0.18)))
    bmesh.ops.create_cone(bm_s, cap_ends=True, segments=12, radius1=0.48, radius2=0.52, depth=0.34,
                          matrix=Matrix.Translation((0, 0, 2.20)))
    for i in range(4):
        ang = i * (math.pi * 0.5) + math.pi * 0.25
        cx, cy = math.cos(ang) * 0.44, math.sin(ang) * 0.44
        bmesh.ops.create_cone(bm_s, cap_ends=True, segments=8, radius1=0.055, radius2=0.055, depth=1.82,
                              matrix=Matrix.Translation((cx, cy, 1.20)))
    # Front mini control box on base
    add_beveled_box(bm_s, (0.34, 0.22, 0.38), center=(0, 0.46, 0.46), bevel=0.012, segs=1)
    create_obj_from_bm("CryoChassis", bm_s, steel_mat, uv_scale=1.0, smooth=False)

    # Warning hazard rings at base and crown
    bm_h = bmesh.new()
    add_torus_to_bm(bm_h, 0.49, 0.028, 20, 8, Matrix.Translation((0, 0, 0.36)))
    add_torus_to_bm(bm_h, 0.49, 0.028, 20, 8, Matrix.Translation((0, 0, 2.02)))
    create_obj_from_bm("CryoHazard", bm_h, hazard_mat, uv_scale=1.0, smooth=True)

    # Luminous cyan-teal containment chamber cylinder
    bm_c = bmesh.new()
    bmesh.ops.create_cone(bm_c, cap_ends=True, segments=16, radius1=0.34, radius2=0.34, depth=1.64,
                          matrix=Matrix.Translation((0, 0, 1.20)))
    # Status panel glow on front box
    add_beveled_box(bm_c, (0.24, 0.03, 0.16), center=(0, 0.57, 0.52), bevel=0.004, segs=1)
    create_obj_from_bm("CryoCore", bm_c, core_mat, uv_scale=1.0, smooth=True)

    # Suspended dark-violet artifact crystal rings inside
    bm_sp = bmesh.new()
    add_torus_to_bm(bm_sp, 0.37, 0.018, 16, 6, Matrix.Translation((0, 0, 1.20)))
    create_obj_from_bm("CryoRing", bm_sp, spec_mat, uv_scale=1.0, smooth=True)
    export_glb("cryo_containment_pod.glb")


# =============================================================================
# 21. RESEARCH LAB WORKSTATION (1.72m wide, 1.48m tall, monitors + scanner)
# =============================================================================
def build_lab_workstation():
    clear_scene()
    frame_mat = make_material("LabSteel", (0.24, 0.27, 0.31), 0.74, 0.40)
    top_mat = make_material("LabTop", (0.62, 0.65, 0.68), 0.18, 0.38)
    dark_mat = make_material("LabDark", (0.11, 0.12, 0.14), 0.55, 0.48)
    scr_cyan = make_material("LabCyan", (0.16, 0.84, 0.98), 0.0, 0.14, emission=(0.18, 0.88, 1.0))
    vial_green = make_material("LabVial", (0.22, 0.95, 0.48), 0.0, 0.12, emission=(0.24, 1.0, 0.50))

    # Bench legs, under-desk PC tower, and side support frame
    bm_f = bmesh.new()
    add_beveled_box(bm_f, (0.12, 0.72, 0.82), center=(-0.76, 0, 0.41), bevel=0.012, segs=1)
    add_beveled_box(bm_f, (0.12, 0.72, 0.82), center=(0.76, 0, 0.41), bevel=0.012, segs=1)
    add_beveled_box(bm_f, (1.44, 0.08, 0.54), center=(0, -0.32, 0.52), bevel=0.01, segs=1)
    # Under-desk equipment tower
    add_beveled_box(bm_f, (0.34, 0.54, 0.64), center=(0.48, -0.04, 0.34), bevel=0.014, segs=1)
    create_obj_from_bm("LabFrame", bm_f, frame_mat, uv_scale=1.0, smooth=False)

    # Clean light-gray composite lab countertop
    bm_t = bmesh.new()
    add_beveled_box(bm_t, (1.72, 0.82, 0.07), center=(0, 0, 0.85), bevel=0.012, segs=1)
    create_obj_from_bm("LabTop", bm_t, top_mat, uv_scale=1.0, smooth=False)

    # Dual monitor housings, keyboard, and microscope/scanner stand
    bm_d = bmesh.new()
    add_beveled_box(bm_d, (0.50, 0.07, 0.34), center=(-0.22, -0.18, 1.22), bevel=0.008, segs=1)
    add_beveled_box(bm_d, (0.50, 0.07, 0.34), center=(0.34, -0.14, 1.22), bevel=0.008, segs=1)
    add_beveled_box(bm_d, (0.08, 0.08, 0.24), center=(-0.22, -0.22, 0.98), bevel=0.006, segs=1)
    add_beveled_box(bm_d, (0.08, 0.08, 0.24), center=(0.34, -0.18, 0.98), bevel=0.006, segs=1)
    add_beveled_box(bm_d, (0.56, 0.22, 0.04), center=(0.04, 0.14, 0.90), bevel=0.006, segs=1)
    # Optical scanner / microscope rig on left side
    add_beveled_box(bm_d, (0.24, 0.26, 0.06), center=(-0.64, 0.06, 0.91), bevel=0.008, segs=1)
    add_beveled_box(bm_d, (0.08, 0.08, 0.36), center=(-0.68, -0.02, 1.10), bevel=0.006, segs=1)
    add_beveled_box(bm_d, (0.14, 0.22, 0.12), center=(-0.64, 0.08, 1.24), bevel=0.008, segs=1)
    create_obj_from_bm("LabEquip", bm_d, dark_mat, uv_scale=1.2, smooth=False)

    # Glowing dual screens
    bm_c = bmesh.new()
    add_beveled_box(bm_c, (0.44, 0.025, 0.28), center=(-0.22, -0.142, 1.22), bevel=0.003, segs=1)
    add_beveled_box(bm_c, (0.44, 0.025, 0.28), center=(0.34, -0.102, 1.22), bevel=0.003, segs=1)
    create_obj_from_bm("LabScreens", bm_c, scr_cyan, uv_scale=1.0, smooth=False)

    # Glowing specimen vials in rack on right side
    bm_v = bmesh.new()
    for sx in (0.62, 0.70, 0.78):
        bmesh.ops.create_cone(bm_v, cap_ends=True, segments=8, radius1=0.026, radius2=0.026, depth=0.18,
                              matrix=Matrix.Translation((sx, 0.14, 0.98)))
    create_obj_from_bm("LabVials", bm_v, vial_green, uv_scale=1.0, smooth=True)
    export_glb("lab_workstation.glb")


# =============================================================================
# 22. INDUSTRIAL POWER GENERATOR / REACTOR (1.65m wide, 1.78m tall)
# =============================================================================
def build_power_generator():
    clear_scene()
    steel_mat = make_material("GenSteel", (0.20, 0.22, 0.25), 0.82, 0.40)
    copper_mat = make_material("GenCopper", (0.68, 0.36, 0.16), 0.88, 0.32)
    hazard_mat = make_material("GenHazard", (0.86, 0.62, 0.12), 0.10, 0.50)
    core_mat = make_material("GenCore", (0.20, 0.85, 1.0), 0.0, 0.14, emission=(0.22, 0.90, 1.0))

    # Heavy bolted base skid, end housings, and top exhaust manifold
    bm_s = bmesh.new()
    add_beveled_box(bm_s, (1.64, 1.02, 0.22), center=(0, 0, 0.11), bevel=0.018, segs=1)
    add_beveled_box(bm_s, (0.38, 0.88, 1.38), center=(-0.58, 0, 0.90), bevel=0.018, segs=1)
    add_beveled_box(bm_s, (0.38, 0.88, 1.38), center=(0.58, 0, 0.90), bevel=0.018, segs=1)
    # Central horizontal turbine drum
    bmesh.ops.create_cone(
        bm_s, cap_ends=True, segments=14, radius1=0.42, radius2=0.42, depth=0.84,
        matrix=Matrix.Translation((0, 0, 0.92)) @ Euler((0, math.pi * 0.5, 0), 'XYZ').to_matrix().to_4x4()
    )
    # Top exhaust stacks
    for sx in (-0.54, 0.54):
        bmesh.ops.create_cone(bm_s, cap_ends=True, segments=10, radius1=0.11, radius2=0.09, depth=0.28,
                              matrix=Matrix.Translation((sx, -0.18, 1.66)))
    create_obj_from_bm("GenBody", bm_s, steel_mat, uv_scale=1.0, smooth=False)

    # Copper induction coils wrapping the central turbine
    bm_cu = bmesh.new()
    for sx in (-0.24, 0.0, 0.24):
        add_torus_to_bm(
            bm_cu, 0.45, 0.048, 20, 8,
            Matrix.Translation((sx, 0, 0.92)) @ Euler((0, math.pi * 0.5, 0), 'XYZ').to_matrix().to_4x4()
        )
    create_obj_from_bm("GenCoils", bm_cu, copper_mat, uv_scale=1.2, smooth=True)

    # Yellow hazard bumper rails along base
    bm_h = bmesh.new()
    add_beveled_box(bm_h, (1.52, 0.06, 0.10), center=(0, 0.52, 0.14), bevel=0.008, segs=1)
    add_beveled_box(bm_h, (1.52, 0.06, 0.10), center=(0, -0.52, 0.14), bevel=0.008, segs=1)
    create_obj_from_bm("GenHazard", bm_h, hazard_mat, uv_scale=1.0, smooth=False)

    # Glowing plasma energy conduit strips on front and back
    bm_c = bmesh.new()
    add_beveled_box(bm_c, (0.76, 0.05, 0.14), center=(0, 0.44, 0.92), bevel=0.006, segs=1)
    add_beveled_box(bm_c, (0.76, 0.05, 0.14), center=(0, -0.44, 0.92), bevel=0.006, segs=1)
    create_obj_from_bm("GenPlasma", bm_c, core_mat, uv_scale=1.0, smooth=False)
    export_glb("power_generator.glb")


# =============================================================================
# 23. STANDING SECURITY / COMM TERMINAL KIOSK (0.72m wide, 1.92m tall)
# =============================================================================
def build_comm_terminal():
    clear_scene()
    steel_mat = make_material("CommSteel", (0.22, 0.25, 0.29), 0.76, 0.38)
    dark_mat = make_material("CommDark", (0.10, 0.11, 0.14), 0.52, 0.48)
    scr_cyan = make_material("CommCyan", (0.14, 0.82, 0.98), 0.0, 0.14, emission=(0.16, 0.88, 1.0))
    beacon_amber = make_material("CommAmber", (1.0, 0.62, 0.14), 0.0, 0.14, emission=(1.0, 0.66, 0.16))

    bm_s = bmesh.new()
    # Weighted floor base + tall tapered kiosk column + overhead canopy
    add_beveled_box(bm_s, (0.72, 0.56, 0.10), center=(0, 0, 0.05), bevel=0.014, segs=1)
    add_beveled_box(bm_s, (0.58, 0.34, 1.72), center=(0, -0.06, 0.94), bevel=0.018, segs=1)
    add_beveled_box(bm_s, (0.66, 0.48, 0.12), center=(0, 0.02, 1.84), bevel=0.014, segs=1)
    # Waist keypad ledge
    add_beveled_box(bm_s, (0.60, 0.28, 0.09), center=(0, 0.18, 0.98), bevel=0.01, segs=1)
    create_obj_from_bm("CommBody", bm_s, steel_mat, uv_scale=1.0, smooth=False)

    # Recessed bezel & keypad
    bm_d = bmesh.new()
    add_beveled_box(bm_d, (0.48, 0.06, 0.54), center=(0, 0.11, 1.38), bevel=0.008, segs=1)
    add_beveled_box(bm_d, (0.42, 0.16, 0.04), center=(0, 0.21, 1.04), bevel=0.005, segs=1)
    create_obj_from_bm("CommBezel", bm_d, dark_mat, uv_scale=1.2, smooth=False)

    # Glowing main touchscreen
    bm_c = bmesh.new()
    add_beveled_box(bm_c, (0.40, 0.03, 0.44), center=(0, 0.142, 1.38), bevel=0.004, segs=1)
    create_obj_from_bm("CommScreen", bm_c, scr_cyan, uv_scale=1.0, smooth=False)

    # Overhead amber beacon strip & card reader indicator
    bm_a = bmesh.new()
    add_beveled_box(bm_a, (0.46, 0.04, 0.04), center=(0, 0.25, 1.84), bevel=0.004, segs=1)
    add_beveled_box(bm_a, (0.08, 0.03, 0.03), center=(0.20, 0.14, 1.10), bevel=0.003, segs=1)
    create_obj_from_bm("CommBeacon", bm_a, beacon_amber, uv_scale=1.0, smooth=False)
    export_glb("comm_terminal.glb")


if __name__ == "__main__":
    only_dread = "--only-dread" in sys.argv
    only_facility = "--only-facility" in sys.argv
    print(f"Building architectural & facility .glb kit into {OUT_DIR}...")
    if not only_dread and not only_facility:
        build_gothic_pillar()
        build_vault_arch()
        build_wall_sconce()
        build_standing_brazier()
        build_iron_portcullis()
        build_hanging_chain()
        build_stone_sarcophagus()
        build_bone_cluster()
    if not only_facility:
        build_hanging_cage()
        build_fallen_challenger()
        build_ritual_altar()
        build_skull_pile_brazier()
    build_facility_console()
    build_supply_crate()
    build_server_rack()
    build_fluorescent_fixture()
    build_emergency_case()
    build_wall_monitor_bank()
    build_holo_table()
    build_cryo_containment_pod()
    build_lab_workstation()
    build_power_generator()
    build_comm_terminal()
    print("Blender .glb kit built successfully.")
