#include "dungeon.h"
#include <cmath>
#include <algorithm>

namespace dfps {

void Dungeon::carveRect(int x0, int z0, int x1, int z1, float floorH, float ceilH,
                        uint8_t sectorId, uint8_t wallMat, uint8_t floorMat, uint8_t ceilMat,
                        CellType type) {
    for (int z = z0; z <= z1; ++z) {
        for (int x = x0; x <= x1; ++x) {
            if (!inBounds(x, z)) continue;
            Cell& c = cell(x, z);
            c.type = type;
            c.floorH = floorH;
            c.ceilH = ceilH;
            c.sectorId = sectorId;
            c.wallMat = wallMat;
            c.floorMat = floorMat;
            c.ceilMat = ceilMat;
        }
    }
}

void Dungeon::generate() {
    cells_.assign(GRID_W * GRID_H, Cell{});
    sectors_.clear();
    props_.clear();
    torchLights_.clear();
    encounterSpawns_.clear();
    pickupSpawns_.clear();
    gateOpen_ = false;
    secretOpen_ = false;

    const char* sectorNames[NUM_SECTORS] = {
        "Entrance Crypt",
        "Pillared Nave",
        "Mossy Catacombs",
        "Lava Chasm",
        "Bone Ossuary",
        "Iron Gate Corridor",
        "Vaulted Pit Fiend Arena"
    };
    sectors_.resize(NUM_SECTORS);
    for (int i = 0; i < NUM_SECTORS; ++i) {
        sectors_[i].sectorId = i;
        sectors_[i].name = sectorNames[i];
    }

    // =========================================================================
    // 1. SECTOR 0: ENTRANCE CRYPT (x: 4..9, z: 34..39, floor 0.0, ceil 4.5)
    // =========================================================================
    carveRect(4, 34, 9, 39, 0.0f, 4.5f, 0, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Corridor north into Pillared Nave
    carveRect(6, 31, 7, 33, 0.0f, 4.0f, 0, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);

    playerStart_ = cellCenter(6, 37);
    playerStart_.x += 0.5f * CELL_SIZE; // centered between x=6 and x=7

    // =========================================================================
    // 2. SECTOR 1: PILLARED NAVE (x: 3..14, z: 20..30, floor 0.0, ceil 6.5)
    // =========================================================================
    carveRect(3, 20, 14, 30, 0.0f, 6.5f, 1, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Pillars in the Nave
    int navePillars[][2] = {{5, 22}, {12, 22}, {5, 25}, {12, 25}, {5, 28}, {12, 28}};
    for (auto& p : navePillars) {
        cell(p[0], p[1]).type = CellType::Pillar;
    }

    // =========================================================================
    // 3. SECTOR 2: MOSSY CATACOMBS + SECRET ALCOVE (west/north of Nave)
    // =========================================================================
    // North corridor from Nave to Catacombs
    carveRect(6, 17, 7, 19, 0.0f, 4.0f, 2, MAT_MOSS_STONE, MAT_MOSS_STONE, MAT_DARK_SLATE);
    // Main mossy chamber (x: 3..12, z: 9..16)
    carveRect(3, 9, 12, 16, 0.0f, 4.8f, 2, MAT_MOSS_STONE, MAT_MOSS_STONE, MAT_DARK_SLATE);
    // Divider pillars in catacombs
    cell(6, 12).type = CellType::Pillar;
    cell(9, 12).type = CellType::Pillar;

    // Secret Alcove tucked to the west of Catacombs (x: 1..2, z: 10..12) behind SecretWall at (2,11)
    carveRect(1, 10, 1, 13, 0.0f, 3.8f, 2, MAT_RUNE_STONE, MAT_FLAGSTONE, MAT_DARK_SLATE);
    cell(2, 11).type = CellType::SecretWall;
    cell(2, 11).floorH = 0.0f;
    cell(2, 11).ceilH = 3.8f;
    cell(2, 11).sectorId = 2;
    cell(2, 11).wallMat = MAT_SECRET_WALL;
    secretPos_ = cellCenter(2, 11);

    // =========================================================================
    // 4. SECTOR 3: LAVA CHASM (x: 15..29, z: 20..30)
    // =========================================================================
    // Bridge / entrance from Nave (east side of Nave)
    carveRect(15, 24, 16, 26, 0.0f, 5.5f, 3, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Lava Pit Basin
    carveRect(17, 20, 28, 30, -1.8f, 7.5f, 3, MAT_STONE_BRICK, MAT_LAVA, MAT_DARK_SLATE, CellType::Lava);
    // Stone bridge across the lava chasm (z: 24..26)
    carveRect(17, 24, 28, 26, 0.0f, 7.5f, 3, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Side observation ledge north of lava (z: 20..21) connected by narrow causeway at x=22..23
    carveRect(22, 21, 23, 23, 0.0f, 7.5f, 3, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    carveRect(19, 20, 26, 21, 0.0f, 7.5f, 3, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Connection from Mossy Catacombs east into Lava Chasm north ledge (x: 13..18, z: 12..14 -> stairs/turn)
    carveRect(13, 12, 22, 14, 0.0f, 4.2f, 3, MAT_MOSS_STONE, MAT_FLAGSTONE, MAT_DARK_SLATE);
    carveRect(21, 15, 23, 19, 0.0f, 4.8f, 3, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);

    // =========================================================================
    // 5. SECTOR 4: BONE OSSUARY (elevated floorH = 1.6f, x: 30..40, z: 20..33)
    // =========================================================================
    // Stairs ascending East from Lava Chasm (x=29..30, z=24..26)
    carveRect(29, 24, 29, 26, 0.0f, 5.5f, 4, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE, CellType::StairsE);
    carveRect(30, 24, 30, 26, 0.8f, 5.8f, 4, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE, CellType::StairsE);
    // Elevated Ossuary Hall
    carveRect(31, 20, 40, 32, 1.6f, 6.8f, 4, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Ossuary pillars
    cell(33, 22).type = CellType::Pillar;
    cell(38, 22).type = CellType::Pillar;
    cell(33, 29).type = CellType::Pillar;
    cell(38, 29).type = CellType::Pillar;
    // Key Pedestal area at south end of Ossuary
    keyPos_ = cellCenter(35, 31);
    keyPos_.y = 1.6f;

    // =========================================================================
    // 6. SECTOR 5: IRON GATE CORRIDOR (north from Ossuary toward Pit Fiend Arena)
    // =========================================================================
    // Descending stairs going North (z=19..18, x=34..36) from 1.6 down to 0.0
    carveRect(34, 19, 36, 19, 0.8f, 5.8f, 5, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE, CellType::StairsS);
    carveRect(34, 18, 36, 18, 0.0f, 5.0f, 5, MAT_STONE_BRICK, MAT_FLAGSTONE, MAT_DARK_SLATE, CellType::StairsS);
    // Corridor with Locked Iron Gate at z=16
    carveRect(34, 14, 36, 17, 0.0f, 4.6f, 5, MAT_RUNE_STONE, MAT_FLAGSTONE, MAT_DARK_SLATE);
    for (int x = 34; x <= 36; ++x) {
        cell(x, 16).type = CellType::LockedGate;
        cell(x, 16).wallMat = MAT_IRON_GRATE;
    }
    gatePos_ = cellCenter(35, 16);

    // =========================================================================
    // 7. SECTOR 6: VAULTED PIT FIEND ARENA (x: 26..41, z: 2..13)
    // =========================================================================
    carveRect(26, 2, 41, 13, 0.0f, 9.0f, 6, MAT_RUNE_STONE, MAT_FLAGSTONE, MAT_DARK_SLATE);
    // Corner lava pools inside the arena
    carveRect(26, 2, 27, 3, -1.2f, 9.0f, 6, MAT_RUNE_STONE, MAT_LAVA, MAT_DARK_SLATE, CellType::Lava);
    carveRect(40, 2, 41, 3, -1.2f, 9.0f, 6, MAT_RUNE_STONE, MAT_LAVA, MAT_DARK_SLATE, CellType::Lava);
    carveRect(26, 12, 27, 13, -1.2f, 9.0f, 6, MAT_RUNE_STONE, MAT_LAVA, MAT_DARK_SLATE, CellType::Lava);
    carveRect(40, 12, 41, 13, -1.2f, 9.0f, 6, MAT_RUNE_STONE, MAT_LAVA, MAT_DARK_SLATE, CellType::Lava);
    // Arena cover pillars
    cell(30, 5).type = CellType::Pillar;
    cell(37, 5).type = CellType::Pillar;
    cell(30, 10).type = CellType::Pillar;
    cell(37, 10).type = CellType::Pillar;

    bossPos_ = cellCenter(33, 6);
    bossPos_.x += 0.5f * CELL_SIZE;

    // =========================================================================
    // ENCOUNTER SPAWNS (Pooled per sector)
    // =========================================================================
    auto addSpawn = [&](int sec, SpawnEnemyType t, int gx, int gz) {
        Vec3 p = cellCenter(gx, gz);
        encounterSpawns_.push_back({sec, t, p});
    };

    // Sector 1: Pillared Nave (Undead ambush)
    addSpawn(1, SpawnEnemyType::SkeletonWarrior, 7, 24);
    addSpawn(1, SpawnEnemyType::SkeletonWarrior, 10, 26);
    addSpawn(1, SpawnEnemyType::SkeletonWarrior, 8, 22);
    addSpawn(1, SpawnEnemyType::BoneArcher, 4, 21);
    addSpawn(1, SpawnEnemyType::BoneArcher, 13, 21);

    // Sector 2: Mossy Catacombs (Hounds + Skeletons + Brute)
    addSpawn(2, SpawnEnemyType::CryptHound, 5, 14);
    addSpawn(2, SpawnEnemyType::CryptHound, 10, 14);
    addSpawn(2, SpawnEnemyType::SkeletonWarrior, 8, 10);
    addSpawn(2, SpawnEnemyType::StoneBrute, 11, 10);

    // Sector 3: Lava Chasm (Floating Imps + Bone Archers + Hound)
    addSpawn(3, SpawnEnemyType::FloatingImp, 21, 25);
    addSpawn(3, SpawnEnemyType::FloatingImp, 26, 25);
    addSpawn(3, SpawnEnemyType::FloatingImp, 23, 20);
    addSpawn(3, SpawnEnemyType::BoneArcher, 27, 24);
    addSpawn(3, SpawnEnemyType::CryptHound, 18, 25);

    // Sector 4: Bone Ossuary (Brutes + Archers + Skeletons guarding the Key)
    addSpawn(4, SpawnEnemyType::StoneBrute, 35, 25);
    addSpawn(4, SpawnEnemyType::StoneBrute, 36, 29);
    addSpawn(4, SpawnEnemyType::SkeletonWarrior, 32, 26);
    addSpawn(4, SpawnEnemyType::SkeletonWarrior, 39, 26);
    addSpawn(4, SpawnEnemyType::BoneArcher, 32, 31);
    addSpawn(4, SpawnEnemyType::BoneArcher, 39, 31);

    // Sector 6: Vaulted Pit Fiend Arena (Mini-boss + Demon retinue)
    addSpawn(6, SpawnEnemyType::PitFiend, 33, 6);
    addSpawn(6, SpawnEnemyType::FloatingImp, 29, 4);
    addSpawn(6, SpawnEnemyType::FloatingImp, 38, 4);
    addSpawn(6, SpawnEnemyType::CryptHound, 29, 9);
    addSpawn(6, SpawnEnemyType::CryptHound, 38, 9);

    // =========================================================================
    // PICKUP SPAWNS
    // =========================================================================
    auto addPickup = [&](PickupKind k, int gx, int gz, int sec) {
        Vec3 p = cellCenter(gx, gz);
        p.y += 0.55f;
        pickupSpawns_.push_back({k, p, sec});
    };

    // Entrance Crypt
    addPickup(PickupKind::Shells, 5, 35, 0);
    addPickup(PickupKind::Armor, 8, 35, 0);

    // Pillared Nave
    addPickup(PickupKind::Health, 4, 29, 1);
    addPickup(PickupKind::Shells, 13, 29, 1);
    addPickup(PickupKind::Bolts, 13, 23, 1);

    // Mossy Catacombs + Secret Alcove
    addPickup(PickupKind::Health, 4, 15, 2);
    addPickup(PickupKind::Bolts, 11, 15, 2);
    // Secret alcove treasure!
    addPickup(PickupKind::Armor, 1, 10, 2);
    addPickup(PickupKind::MortarOrbs, 1, 12, 2);
    addPickup(PickupKind::Health, 1, 13, 2);

    // Lava Chasm
    addPickup(PickupKind::Shells, 20, 20, 3);
    addPickup(PickupKind::MortarOrbs, 25, 20, 3);

    // Bone Ossuary (including Iron Key)
    addPickup(PickupKind::IronKey, 35, 31, 4);
    addPickup(PickupKind::Health, 32, 21, 4);
    addPickup(PickupKind::Armor, 39, 21, 4);
    addPickup(PickupKind::Shells, 32, 28, 4);
    addPickup(PickupKind::Bolts, 39, 28, 4);

    // Arena pre-fight supplies
    addPickup(PickupKind::Health, 28, 8, 6);
    addPickup(PickupKind::Health, 39, 8, 6);
    addPickup(PickupKind::Armor, 33, 12, 6);
    addPickup(PickupKind::Shells, 28, 6, 6);
    addPickup(PickupKind::Bolts, 39, 6, 6);
    addPickup(PickupKind::MortarOrbs, 34, 3, 6);

    extrudeGeometry();
    generateProps();
}

static void pushQuad(std::vector<WorldVertex>& verts,
                     const Vec3& a, const Vec3& b, const Vec3& c, const Vec3& d,
                     const Vec3& n, float matId, float aoA = 1.0f, float aoB = 1.0f,
                     float aoC = 1.0f, float aoD = 1.0f) {
    verts.push_back({a, n, matId, aoA});
    verts.push_back({b, n, matId, aoB});
    verts.push_back({c, n, matId, aoC});
    verts.push_back({a, n, matId, aoA});
    verts.push_back({c, n, matId, aoC});
    verts.push_back({d, n, matId, aoD});
}

void Dungeon::extrudeGeometry() {
    for (int gz = 0; gz < GRID_H; ++gz) {
        for (int gx = 0; gx < GRID_W; ++gx) {
            const Cell& c = cell(gx, gz);
            if (c.type == CellType::Solid) continue;

            SectorMesh& sm = sectors_[c.sectorId];
            float x0 = gx * CELL_SIZE;
            float x1 = (gx + 1) * CELL_SIZE;
            float z0 = gz * CELL_SIZE;
            float z1 = (gz + 1) * CELL_SIZE;
            float fy = c.floorH;
            float cy = c.ceilH;

            sm.bounds.expand({x0, fy - 0.5f, z0});
            sm.bounds.expand({x1, cy + 0.5f, z1});

            // Floor or Stairs
            bool isStair = (c.type == CellType::StairsN || c.type == CellType::StairsS ||
                            c.type == CellType::StairsE || c.type == CellType::StairsW);
            if (isStair) {
                const int steps = 4;
                float stepRise = 0.8f / steps;
                for (int s = 0; s < steps; ++s) {
                    float t0 = static_cast<float>(s) / steps;
                    float t1 = static_cast<float>(s + 1) / steps;
                    float yTop = fy + (s + 1) * stepRise;
                    float yBot = fy + s * stepRise;
                    float sx0 = x0, sx1 = x1, sz0 = z0, sz1 = z1;
                    Vec3 riserN(0, 0, 1);
                    if (c.type == CellType::StairsE) {
                        sx0 = lerpf(x0, x1, t0);
                        sx1 = lerpf(x0, x1, t1);
                        riserN = {-1, 0, 0};
                        pushQuad(sm.vertices, {sx0, yBot, z1}, {sx0, yBot, z0}, {sx0, yTop, z0}, {sx0, yTop, z1}, riserN, c.floorMat, 0.7f, 0.7f, 1.0f, 1.0f);
                    } else if (c.type == CellType::StairsW) {
                        sx1 = lerpf(x1, x0, t0);
                        sx0 = lerpf(x1, x0, t1);
                        riserN = {1, 0, 0};
                        pushQuad(sm.vertices, {sx1, yBot, z0}, {sx1, yBot, z1}, {sx1, yTop, z1}, {sx1, yTop, z0}, riserN, c.floorMat, 0.7f, 0.7f, 1.0f, 1.0f);
                    } else if (c.type == CellType::StairsS) {
                        sz0 = lerpf(z0, z1, t0);
                        sz1 = lerpf(z0, z1, t1);
                        riserN = {0, 0, -1};
                        pushQuad(sm.vertices, {x0, yBot, sz0}, {x1, yBot, sz0}, {x1, yTop, sz0}, {x0, yTop, sz0}, riserN, c.floorMat, 0.7f, 0.7f, 1.0f, 1.0f);
                    } else if (c.type == CellType::StairsN) {
                        sz1 = lerpf(z1, z0, t0);
                        sz0 = lerpf(z1, z0, t1);
                        riserN = {0, 0, 1};
                        pushQuad(sm.vertices, {x1, yBot, sz1}, {x0, yBot, sz1}, {x0, yTop, sz1}, {x1, yTop, sz1}, riserN, c.floorMat, 0.7f, 0.7f, 1.0f, 1.0f);
                    }
                    pushQuad(sm.vertices, {sx0, yTop, sz1}, {sx1, yTop, sz1}, {sx1, yTop, sz0}, {sx0, yTop, sz0}, {0, 1, 0}, c.floorMat, 0.95f, 0.95f, 0.95f, 0.95f);
                }
            } else {
                // Flat floor
                float mat = (c.type == CellType::Lava) ? static_cast<float>(MAT_LAVA) : static_cast<float>(c.floorMat);
                pushQuad(sm.vertices, {x0, fy, z1}, {x1, fy, z1}, {x1, fy, z0}, {x0, fy, z0}, {0, 1, 0}, mat);
            }

            // Ceiling
            pushQuad(sm.vertices, {x0, cy, z0}, {x1, cy, z0}, {x1, cy, z1}, {x0, cy, z1}, {0, -1, 0}, c.ceilMat, 0.8f, 0.8f, 0.8f, 0.8f);

            // Adjacent walls (N, S, W, E)
            auto checkNeighbor = [&](int nx, int nz, const Vec3& p0, const Vec3& p1, const Vec3& normal) {
                bool solidNeighbor = !inBounds(nx, nz) || cell(nx, nz).type == CellType::Solid;
                if (solidNeighbor) {
                    pushQuad(sm.vertices,
                             {p0.x, fy, p0.z}, {p1.x, fy, p1.z}, {p1.x, cy, p1.z}, {p0.x, cy, p0.z},
                             normal, c.wallMat, 0.55f, 0.55f, 0.85f, 0.85f);
                } else {
                    const Cell& nc = cell(nx, nz);
                    // Lower step wall if neighbor floor is higher than ours
                    if (nc.floorH > fy + 0.01f) {
                        pushQuad(sm.vertices,
                                 {p0.x, fy, p0.z}, {p1.x, fy, p1.z}, {p1.x, nc.floorH, p1.z}, {p0.x, nc.floorH, p0.z},
                                 normal, c.wallMat, 0.6f, 0.6f, 0.95f, 0.95f);
                    }
                    // Upper lintel wall if neighbor ceiling is lower than ours
                    if (nc.ceilH < cy - 0.01f) {
                        pushQuad(sm.vertices,
                                 {p0.x, nc.ceilH, p0.z}, {p1.x, nc.ceilH, p1.z}, {p1.x, cy, p1.z}, {p0.x, cy, p0.z},
                                 normal, c.wallMat, 0.7f, 0.7f, 0.85f, 0.85f);
                    }
                }
            };

            // North (-Z): edge along z0, facing +Z
            checkNeighbor(gx, gz - 1, {x0, 0, z0}, {x1, 0, z0}, {0, 0, 1});
            // South (+Z): edge along z1, facing -Z
            checkNeighbor(gx, gz + 1, {x1, 0, z1}, {x0, 0, z1}, {0, 0, -1});
            // West (-X): edge along x0, facing +X
            checkNeighbor(gx - 1, gz, {x0, 0, z1}, {x0, 0, z0}, {1, 0, 0});
            // East (+X): edge along x1, facing -X
            checkNeighbor(gx + 1, gz, {x1, 0, z0}, {x1, 0, z1}, {-1, 0, 0});
        }
    }
}

void Dungeon::generateProps() {
    Rng rng(0xD006E041u);

    for (int gz = 0; gz < GRID_H; ++gz) {
        for (int gx = 0; gx < GRID_W; ++gx) {
            const Cell& c = cell(gx, gz);
            Vec3 center = cellCenter(gx, gz);

            if (c.type == CellType::Pillar) {
                float h = c.ceilH - c.floorH;
                // Fluted Gothic stone column shaft
                Mat4 shaft = Mat4::translate({center.x, c.floorH + h * 0.5f, center.z}) *
                             Mat4::scale({1.15f, h - 0.7f, 1.15f});
                props_.push_back({PropKind::Pillar, shaft, {0.37f, 0.35f, 0.34f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                // Beveled stone plinth & capital
                Mat4 base = Mat4::translate({center.x, c.floorH + 0.24f, center.z}) *
                            Mat4::scale({1.50f, 0.48f, 1.50f});
                props_.push_back({PropKind::PillarCap, base, {0.29f, 0.27f, 0.26f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                Mat4 baseRing = Mat4::translate({center.x, c.floorH + 0.52f, center.z}) *
                                Mat4::scale({1.28f, 0.16f, 1.28f});
                props_.push_back({PropKind::PillarCap, baseRing, {0.33f, 0.31f, 0.30f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                Mat4 cap = Mat4::translate({center.x, c.ceilH - 0.24f, center.z}) *
                           Mat4::scale({1.50f, 0.48f, 1.50f});
                props_.push_back({PropKind::PillarCap, cap, {0.29f, 0.27f, 0.26f, 1.0f}, 0.0f, c.sectorId, gx, gz});
            } else if (c.type == CellType::LockedGate) {
                // Forged iron portcullis bars
                float h = c.ceilH - c.floorH;
                for (int b = -2; b <= 2; ++b) {
                    float bx = center.x + b * 0.48f;
                    Mat4 bar = Mat4::translate({bx, c.floorH + h * 0.5f, center.z}) *
                               Mat4::scale({0.13f, h, 0.13f});
                    props_.push_back({PropKind::IronGateBar, bar, {0.26f, 0.25f, 0.29f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                }
                // Horizontal crossbars
                for (int r = 1; r <= 3; ++r) {
                    Mat4 bar = Mat4::translate({center.x, c.floorH + r * (h * 0.25f), center.z}) *
                               Mat4::scale({CELL_SIZE, 0.14f, 0.16f});
                    props_.push_back({PropKind::IronGateBar, bar, {0.22f, 0.21f, 0.25f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                }
            } else if (c.type == CellType::SecretWall) {
                float h = c.ceilH - c.floorH;
                Mat4 blk = Mat4::translate({center.x, c.floorH + h * 0.5f, center.z}) *
                           Mat4::scale({CELL_SIZE, h, CELL_SIZE});
                props_.push_back({PropKind::SecretBlock, blk, {0.34f, 0.30f, 0.38f, 1.0f}, 0.12f, c.sectorId, gx, gz});
            } else if (c.type == CellType::Floor) {
                // Hanging iron chains made of alternating torus links in tall halls
                if (c.ceilH >= 6.0f && ((gx * 7 + gz * 13) % 19 == 0)) {
                    int links = 5 + ((gx + gz) % 4);
                    for (int l = 0; l < links; ++l) {
                        float ly = c.ceilH - 0.24f - l * 0.28f;
                        Mat4 ch = Mat4::translate({center.x, ly, center.z}) *
                                  Mat4::rotateY((l & 1) ? PI * 0.5f : 0.0f) *
                                  Mat4::rotateX(PI * 0.5f) *
                                  Mat4::scale({0.20f, 0.28f, 0.14f});
                        props_.push_back({PropKind::Chain, ch, {0.24f, 0.23f, 0.27f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                    }
                }
                // Scattered bone piles (tapered femurs + skulls) in crypt/ossuary
                if ((c.sectorId == 0 || c.sectorId == 4 || c.sectorId == 2) &&
                    ((gx * 11 + gz * 5) % 17 == 0)) {
                    for (int i = 0; i < 3; ++i) {
                        float ox = rng.range(-0.55f, 0.55f);
                        float oz = rng.range(-0.55f, 0.55f);
                        Mat4 bone = Mat4::translate({center.x + ox, c.floorH + 0.06f, center.z + oz}) *
                                    Mat4::rotateY(rng.range(0.0f, TWO_PI)) *
                                    Mat4::rotateZ(PI * 0.5f) *
                                    Mat4::scale({0.10f, 0.52f, 0.10f});
                        props_.push_back({PropKind::BonePile, bone, {0.76f, 0.71f, 0.60f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                    }
                    Mat4 sk = Mat4::translate({center.x + rng.range(-0.35f, 0.35f), c.floorH + 0.14f, center.z + rng.range(-0.35f, 0.35f)}) *
                              Mat4::rotateY(rng.range(0.0f, TWO_PI)) *
                              Mat4::rotateX(rng.range(-0.25f, 0.35f)) *
                              Mat4::scale({0.26f, 0.28f, 0.28f});
                    props_.push_back({PropKind::BoneSkull, sk, {0.78f, 0.73f, 0.62f, 1.0f}, 0.0f, c.sectorId, gx, gz});
                }
            }
        }
    }

    // Curated wall torches & braziers for dramatic lighting across all 7 sectors
    auto addTorch = [&](int gx, int gz, float ox, float oz, const Vec3& col, float radius) {
        if (!inBounds(gx, gz)) return;
        const Cell& c = cell(gx, gz);
        Vec3 base = cellCenter(gx, gz);
        base.x += ox;
        base.z += oz;
        base.y = c.floorH + 2.3f;

        // Tapered iron sconce shaft
        Mat4 sconce = Mat4::translate({base.x, base.y - 0.38f, base.z}) *
                      Mat4::scale({0.11f, 0.62f, 0.11f});
        props_.push_back({PropKind::TorchMount, sconce, {0.22f, 0.21f, 0.24f, 1.0f}, 0.0f, c.sectorId, gx, gz});

        // Iron brazier cup ring
        Mat4 cup = Mat4::translate({base.x, base.y - 0.06f, base.z}) *
                   Mat4::scale({0.28f, 0.16f, 0.28f});
        props_.push_back({PropKind::Brazier, cup, {0.26f, 0.22f, 0.20f, 1.0f}, 0.0f, c.sectorId, gx, gz});

        // Torch flame anchor (rendered as animated procedural flame billboard)
        Mat4 flame = Mat4::translate({base.x, base.y + 0.18f, base.z}) *
                     Mat4::scale({0.46f, 0.68f, 0.46f});
        props_.push_back({PropKind::TorchFlame, flame, {col.x, col.y, col.z, 1.0f}, 2.4f, c.sectorId, gx, gz});

        torchLights_.push_back({base, col, radius, rng.range(0.0f, TWO_PI), c.sectorId});
    };

    const Vec3 warmFlame(1.0f, 0.56f, 0.20f);
    const Vec3 eerieGreen(0.32f, 0.92f, 0.45f);
    const Vec3 hellFire(1.0f, 0.32f, 0.10f);
    const Vec3 arcanePurple(0.68f, 0.35f, 1.0f);

    // Sector 0: Entrance Crypt
    addTorch(4, 36, -0.9f, 0.0f, warmFlame, 13.0f);
    addTorch(9, 36,  0.9f, 0.0f, warmFlame, 13.0f);

    // Sector 1: Pillared Nave
    addTorch(3, 28, -0.9f, 0.0f, warmFlame, 14.0f);
    addTorch(14, 28, 0.9f, 0.0f, warmFlame, 14.0f);
    addTorch(3, 22, -0.9f, 0.0f, warmFlame, 14.0f);
    addTorch(14, 22, 0.9f, 0.0f, warmFlame, 14.0f);

    // Sector 2: Mossy Catacombs + Secret
    addTorch(4, 15, -0.8f, 0.0f, eerieGreen, 12.0f);
    addTorch(11, 10, 0.8f, 0.0f, eerieGreen, 12.0f);
    addTorch(1, 11, -0.6f, 0.0f, arcanePurple, 10.0f);

    // Sector 3: Lava Chasm
    addTorch(19, 25, 0.0f, 0.9f, hellFire, 16.0f);
    addTorch(25, 25, 0.0f, -0.9f, hellFire, 16.0f);
    addTorch(22, 20, 0.0f, -0.8f, hellFire, 14.0f);

    // Sector 4: Bone Ossuary
    addTorch(31, 24, -0.9f, 0.0f, warmFlame, 14.0f);
    addTorch(40, 24,  0.9f, 0.0f, warmFlame, 14.0f);
    addTorch(35, 31,  0.0f, 0.9f, arcanePurple, 13.0f);

    // Sector 5: Iron Gate Corridor
    addTorch(34, 17, -0.9f, 0.0f, arcanePurple, 11.0f);

    // Sector 6: Vaulted Pit Fiend Arena
    addTorch(28, 4,  0.0f, 0.0f, hellFire, 18.0f);
    addTorch(39, 4,  0.0f, 0.0f, hellFire, 18.0f);
    addTorch(28, 11, 0.0f, 0.0f, hellFire, 18.0f);
    addTorch(39, 11, 0.0f, 0.0f, hellFire, 18.0f);
}

bool Dungeon::isCellPassable(int gx, int gz, bool ignoreLockedGate, bool ignoreSecretWall) const {
    if (!inBounds(gx, gz)) return false;
    const Cell& c = cell(gx, gz);
    if (c.type == CellType::Solid || c.type == CellType::Pillar) return false;
    if (c.type == CellType::LockedGate && !gateOpen_ && !ignoreLockedGate) return false;
    if (c.type == CellType::SecretWall && !secretOpen_ && !ignoreSecretWall) return false;
    return true;
}

float Dungeon::getFloorHeightAt(float x, float z) const {
    int gx = static_cast<int>(std::floor(x / CELL_SIZE));
    int gz = static_cast<int>(std::floor(z / CELL_SIZE));
    if (!inBounds(gx, gz)) return 0.0f;
    const Cell& c = cell(gx, gz);
    float fx = clampf((x - gx * CELL_SIZE) / CELL_SIZE, 0.0f, 1.0f);
    float fz = clampf((z - gz * CELL_SIZE) / CELL_SIZE, 0.0f, 1.0f);
    switch (c.type) {
        case CellType::StairsE: return c.floorH + fx * 0.8f;
        case CellType::StairsW: return c.floorH + (1.0f - fx) * 0.8f;
        case CellType::StairsS: return c.floorH + fz * 0.8f;
        case CellType::StairsN: return c.floorH + (1.0f - fz) * 0.8f;
        default: return c.floorH;
    }
}

float Dungeon::getCeilHeightAt(float x, float z) const {
    int gx = static_cast<int>(std::floor(x / CELL_SIZE));
    int gz = static_cast<int>(std::floor(z / CELL_SIZE));
    if (!inBounds(gx, gz)) return 4.0f;
    return cell(gx, gz).ceilH;
}

bool Dungeon::isLavaAt(float x, float z) const {
    int gx = static_cast<int>(std::floor(x / CELL_SIZE));
    int gz = static_cast<int>(std::floor(z / CELL_SIZE));
    if (!inBounds(gx, gz)) return false;
    return cell(gx, gz).type == CellType::Lava;
}

int Dungeon::getSectorAt(float x, float z) const {
    int gx = static_cast<int>(std::floor(x / CELL_SIZE));
    int gz = static_cast<int>(std::floor(z / CELL_SIZE));
    if (!inBounds(gx, gz)) return 0;
    return cell(gx, gz).sectorId;
}

bool Dungeon::resolveCylinder(Vec3& pos, float radius, float height, float stepHeight) const {
    bool hit = false;
    // Two iterations for clean corner sliding
    for (int iter = 0; iter < 2; ++iter) {
        int minX = static_cast<int>(std::floor((pos.x - radius) / CELL_SIZE));
        int maxX = static_cast<int>(std::floor((pos.x + radius) / CELL_SIZE));
        int minZ = static_cast<int>(std::floor((pos.z - radius) / CELL_SIZE));
        int maxZ = static_cast<int>(std::floor((pos.z + radius) / CELL_SIZE));

        for (int gz = minZ; gz <= maxZ; ++gz) {
            for (int gx = minX; gx <= maxX; ++gx) {
                bool blocked = !isCellPassable(gx, gz);
                if (!blocked && inBounds(gx, gz)) {
                    const Cell& c = cell(gx, gz);
                    // Block if ledge is too high to step up, or ceiling too low
                    if (c.floorH > pos.y + stepHeight &&
                        c.type != CellType::StairsE && c.type != CellType::StairsW &&
                        c.type != CellType::StairsN && c.type != CellType::StairsS) {
                        blocked = true;
                    }
                    if (c.ceilH < pos.y + height - 0.1f) {
                        blocked = true;
                    }
                }
                if (!blocked) continue;

                float bx0 = gx * CELL_SIZE;
                float bx1 = (gx + 1) * CELL_SIZE;
                float bz0 = gz * CELL_SIZE;
                float bz1 = (gz + 1) * CELL_SIZE;

                float cx = clampf(pos.x, bx0, bx1);
                float cz = clampf(pos.z, bz0, bz1);
                float dx = pos.x - cx;
                float dz = pos.z - cz;
                float distSq = dx * dx + dz * dz;

                if (distSq < radius * radius) {
                    hit = true;
                    float dist = std::sqrt(distSq);
                    if (dist > 1e-5f) {
                        float push = radius - dist;
                        pos.x += (dx / dist) * push;
                        pos.z += (dz / dist) * push;
                    } else {
                        // Push out along nearest face
                        float dl = std::abs(pos.x - bx0);
                        float dr = std::abs(bx1 - pos.x);
                        float dt = std::abs(pos.z - bz0);
                        float db = std::abs(bz1 - pos.z);
                        float m = std::min({dl, dr, dt, db});
                        if (m == dl) pos.x = bx0 - radius;
                        else if (m == dr) pos.x = bx1 + radius;
                        else if (m == dt) pos.z = bz0 - radius;
                        else pos.z = bz1 + radius;
                    }
                }
            }
        }
    }
    return hit;
}

bool Dungeon::raycast(const Vec3& origin, const Vec3& dir, float maxDist,
                      float& outDist, Vec3& outNormal) const {
    Vec3 d = dir.normalized();
    const float step = 0.08f;
    float t = 0.0f;
    Vec3 prev = origin;
    while (t <= maxDist) {
        Vec3 p = origin + d * t;
        int gx, gz;
        worldToGrid(p, gx, gz);
        if (!isCellPassable(gx, gz)) {
            outDist = t;
            // Approximate normal from axis crossing
            int pgx, pgz;
            worldToGrid(prev, pgx, pgz);
            if (pgx < gx) outNormal = {-1, 0, 0};
            else if (pgx > gx) outNormal = {1, 0, 0};
            else if (pgz < gz) outNormal = {0, 0, -1};
            else if (pgz > gz) outNormal = {0, 0, 1};
            else outNormal = -d;
            return true;
        }
        float fy = getFloorHeightAt(p.x, p.z);
        float cy = getCeilHeightAt(p.x, p.z);
        if (p.y <= fy) {
            outDist = t;
            outNormal = {0, 1, 0};
            return true;
        }
        if (p.y >= cy) {
            outDist = t;
            outNormal = {0, -1, 0};
            return true;
        }
        prev = p;
        t += step;
    }
    return false;
}

} // namespace dfps
