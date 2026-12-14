# Enemy Realism Pipeline — Lessons Learned (Skeleton Warrior Case Study)

This document captures the technical lessons learned while upgrading the **Skeleton Warrior** from a stylized procedural mesh to a realistic, PS4-grade character in Godot 4.8 Forward+, so the same workflow can be repeated for other enemies (**Bone Archer, Stone Brute, Crypt Hound, Floating Imp, Ashen Acolyte, Pit Fiend, and Malakor**).

---

## 1. What Actually Separates "Cartoony" from "Realistic" in Godot 4.8

Godot 4.8 Forward+ itself is not the bottleneck. The stylized/toy look came from four specific causes:

1. **Primitive geometry silhouettes**: Spheres, tapered cylinders, and beveled boxes read as "action figures" up close, even with good textures. Real scanned or sculpted topology (5k–25k tris) with asymmetrical organic forms immediately fixes the silhouette.
2. **Generic tiling triplanar textures vs. asset-specific 2K UV maps**: Triplanar textures apply uniform noise everywhere, leaving eye sockets, teeth gaps, and crevices just as bright as exposed bone. UV-mapped **BaseColor + Normal + Roughness + AO** maps anchor dirt, pores, and micro-relief to actual anatomical landmarks.
3. **Over-bright Fresnel rim lighting**: A strong rim (`rim_strength = 0.32`) creates a cartoon outline. Dialing rim down to **`0.05–0.09`** (and gating it by AO) keeps silhouettes readable in dark crypts without glowing.
4. **Rigid 1-joint limb pivots vs. skinned `Skeleton3D` rigs**: Real multi-bone deformation (`Pelvis → Spine1–4 → Neck → Head`, `Thigh → Calf → Foot`, `UpperArm → Forearm → Hand`) gives natural weight, hunch, and recoil.

---

## 2. Two Proven Upgrade Paths

### Path B (Preferred for Hero / Humanoid Enemies): Rigged FBX/GLB + 2K UV PBR
Used for `Archetype.SKELETON_WARRIOR` (`godot/models/skeleton-animated/source/Skeleton animated.fbx`):

- **Native Import**: Godot 4.8 imports `.fbx` natively via `ufbx` (preserving `Skeleton3D` and `AnimationPlayer`). In Blender 5.0 headless scripts, use the native C++ importer `bpy.ops.wm.fbx_import(...)` (the legacy Python FBX addon requires `numpy`).
- **Generating Missing PBR Maps**: If a source asset only ships a `BaseColor` texture, derive matching 2K maps from it:
  - **Normal map**: Multi-scale Sobel filter (fine pores + medium form, OpenGL `+Y` up for Godot).
  - **AO map**: Local high-pass cavity darkening + luminance weighting to crush sockets, teeth, and crevices.
  - **Roughness map**: Matte crevices/pores (`~0.94`), slightly worn specular bone ridges (`~0.48–0.55`).
- **Unified Shader Support**: `godot/assets/shaders/enemy_pbr.gdshader` supports `use_uv_maps = true`, so UV-mapped FBX/GLB enemies automatically inherit **hit flash, telegraph glow, burn-to-ash, corrosive melt, and arcane shatter** death VFX.

### Path A (Fast Upgrade for Remaining Procedural Enemies & Props): Baked Raytraced Vertex AO
Implemented in `godot/tools/build_characters_and_weapons.py`:

- `bake_vertex_ao_and_grime()` builds a unified world-space `BVHTree` across all scene meshes and bakes:
  - `R`: Cross-mesh raytraced ambient occlusion
  - `G`: Local ridge/crease curvature
  - `B`: Organic bottom-up grave-soil grime
- `export_glb_hierarchical()` exports this as glTF `COLOR_0`, and `enemy_pbr.gdshader` (`vertex_ao_strength = 1.0`) uses it to stain cavities, highlight worn ridges, and shadow-gate the Fresnel rim.
- Use this immediately on any procedural enemy or prop that does not yet have a sculpted replacement.

---

## 3. Critical Rigging & Attachment Pitfalls (Always Inspect First)

Never guess bone orientations, scales, or facing directions on external rigs — dump them in a 1-second headless Godot check first:

1. **Facing Direction**: Godot enemies face **`-Z`**. Many external FBX rigs (including 3ds Max `Bip01`) face **`+Z`**, requiring `_model_root.rotation.y = PI`.
2. **Non-Meter Rig Scale**: `Bip01` rigs often author bones in **inches** (`0.0254` parent node scale). Any `BoneAttachment3D` prop (sword, shield, staff) placed under `Skeleton3D` must either compensate with `scale = Vector3(39.37, 39.37, 39.37)` and inch offsets, or be placed on a meter-scaled node.
3. **Bone Local Axes**: `Bip01` runs local `+X` down the length of each bone (not `+Y`). Always inspect `get_bone_global_rest(idx).basis` before attaching gear:
   - On `Bip01_R_Hand`, `-Z` points forward out the thumb side of the fist (so sword blades rotate `-82°` around X, not `+90°`).
   - On `Bip01_L_Forearm`, `+X` runs elbow→wrist (`~10.6 in`) and `+Z` points outward away from the arm (mounting a buckler at `(7.4, 0, 2.5)` keeps it flush outside the wrist with zero elbow clipping).
4. **Dynamic Grounding**: Compute `_bip_base_y` at setup from the rest-pose `Bip01_L_Foot` / `Bip01_R_Foot` world Y so feet rest squarely on `y = 0`.

---

## 4. Character-Space Procedural Animation on Any `Skeleton3D`

When an external FBX only includes a single animation (e.g., `Take 001` death collapse) or lacks combat clips:

- **Convert character-space rotations into each bone's rest frame** (implemented in `EnemyBase._lerp_bip_bone`):
  ```gdscript
  var local_axis := (inv_global_rest_basis * axis).normalized()
  skel.set_bone_pose_rotation(idx, rest_local_q * Quaternion(local_axis, angle))
  ```
- This lets us author **Idle, Stalk/Run, Attack Telegraph, Attack Cleave, Stagger, and Head Tracking** in clean character-space coordinates (`+X` left, `+Y` up, `+Z` forward) regardless of the rig's internal bone roll.
- **Keep built-in death clips**: Trigger `AnimationPlayer.play("Take 001")` inside `_die_burn_ash()` and `_die_melt()` so the skeleton physically collapses while dissolving or melting.
- **Keep gear in `_pbr_mats`**: Register all attached weapon/shield `ShaderMaterial`s in `_pbr_mats` so they flash on hit and dissolve/melt cleanly with the body.

---

## 5. Side-by-Side Verification Workflow

Before promoting any upgraded enemy into `EnemyBase.CONFIG`:

1. Test it in the interactive comparison scene (`godot/scenes/skeleton_compare.tscn` / `godot/scripts/skeleton_compare.gd`):
   ```bash
   godot --path /home/justin/Documents/dungeonfps/godot res://scenes/skeleton_compare.tscn
   ```
2. Check it under **both** lighting environments (**Crypt Torchlight** and **Surface Facility Daylight**), close-up (`2`/`4`), and across all combat states (**Idle, Stalk, Attack, Death**).
3. After wiring into `enemy_base.gd`, run all three checks:
   - `godot --headless --path godot --script res://scripts/verify_phase2.gd` (verifies limbs, PBR materials, hit detection, death VFX)
   - `godot --headless --path godot --script res://scripts/verify_campaign.gd` (verifies all 9 campaign levels)
   - `godot --path godot --quit-after 3` (verifies Vulkan Forward+ shader compilation)
