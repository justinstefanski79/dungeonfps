#pragma once

#include "math.h"
#include <cstdint>
#include <vector>
#include <string>

namespace dfps {

constexpr int GRID_W = 44;
constexpr int GRID_H = 44;
constexpr float CELL_SIZE = 2.6f;
constexpr int NUM_SECTORS = 7;

enum MaterialId : uint8_t {
    MAT_STONE_BRICK = 0,
    MAT_FLAGSTONE   = 1,
    MAT_MOSS_STONE  = 2,
    MAT_IRON_GRATE  = 3,
    MAT_LAVA        = 4,
    MAT_DARK_SLATE  = 5,
    MAT_RUNE_STONE  = 6,
    MAT_SECRET_WALL = 7
};

enum class CellType : uint8_t {
    Solid = 0,
    Floor,
    Lava,
    StairsN, // ascends toward -Z (gy - 1)
    StairsS, // ascends toward +Z (gy + 1)
    StairsE, // ascends toward +X (gx + 1)
    StairsW, // ascends toward -X (gx - 1)
    Pillar,
    LockedGate,
    SecretWall
};

struct Cell {
    CellType type = CellType::Solid;
    float floorH = 0.0f;
    float ceilH = 4.2f;
    uint8_t sectorId = 0;
    uint8_t wallMat = MAT_STONE_BRICK;
    uint8_t floorMat = MAT_FLAGSTONE;
    uint8_t ceilMat = MAT_DARK_SLATE;
};

struct WorldVertex {
    Vec3 pos;
    Vec3 normal;
    float matId;
    float ao;
};

struct SectorMesh {
    int sectorId = 0;
    std::string name;
    AABB bounds;
    std::vector<WorldVertex> vertices;
};

enum class PropKind : uint8_t {
    Pillar = 0,
    PillarCap,
    TorchMount,
    TorchFlame,
    Chain,
    BonePile,
    BoneSkull,
    Brazier,
    IronGateBar,
    SecretBlock
};

struct StaticProp {
    PropKind kind;
    Mat4 transform;
    Vec4 color;
    float emissive = 0.0f;
    int sectorId = 0;
    int gridX = 0;
    int gridZ = 0;
};

struct TorchLight {
    Vec3 pos;
    Vec3 color;
    float radius = 11.0f;
    float phase = 0.0f;
    int sectorId = 0;
};

enum class SpawnEnemyType : uint8_t {
    SkeletonWarrior = 0,
    BoneArcher,
    StoneBrute,
    CryptHound,
    FloatingImp,
    PitFiend
};

struct EncounterSpawn {
    int sectorId = 0;
    SpawnEnemyType type = SpawnEnemyType::SkeletonWarrior;
    Vec3 pos;
};

enum class PickupKind : uint8_t {
    Health = 0,
    Armor,
    Shells,
    Bolts,
    MortarOrbs,
    IronKey
};

struct PickupSpawn {
    PickupKind kind;
    Vec3 pos;
    int sectorId = 0;
};

class Dungeon {
public:
    void generate();

    const Cell& cell(int gx, int gz) const { return cells_[gz * GRID_W + gx]; }
    Cell& cell(int gx, int gz) { return cells_[gz * GRID_W + gx]; }
    bool inBounds(int gx, int gz) const { return gx >= 0 && gx < GRID_W && gz >= 0 && gz < GRID_H; }

    Vec3 cellCenter(int gx, int gz) const {
        float h = inBounds(gx, gz) ? cell(gx, gz).floorH : 0.0f;
        return {(gx + 0.5f) * CELL_SIZE, h, (gz + 0.5f) * CELL_SIZE};
    }

    void worldToGrid(const Vec3& p, int& gx, int& gz) const {
        gx = static_cast<int>(std::floor(p.x / CELL_SIZE));
        gz = static_cast<int>(std::floor(p.z / CELL_SIZE));
    }

    bool isCellPassable(int gx, int gz, bool ignoreLockedGate = false, bool ignoreSecretWall = false) const;
    float getFloorHeightAt(float x, float z) const;
    float getCeilHeightAt(float x, float z) const;
    bool isLavaAt(float x, float z) const;
    int getSectorAt(float x, float z) const;

    // Resolves horizontal cylinder collision against solid walls and ledges higher than stepHeight.
    // Returns true if collided with a wall.
    bool resolveCylinder(Vec3& pos, float radius, float height, float stepHeight) const;

    // Raycast against extruded dungeon cells.
    bool raycast(const Vec3& origin, const Vec3& dir, float maxDist,
                 float& outDist, Vec3& outNormal) const;

    void setGateOpen(bool open) { gateOpen_ = open; }
    bool isGateOpen() const { return gateOpen_; }

    void setSecretOpen(bool open) { secretOpen_ = open; }
    bool isSecretOpen() const { return secretOpen_; }

    const Vec3& playerStart() const { return playerStart_; }
    const Vec3& gatePos() const { return gatePos_; }
    const Vec3& secretPos() const { return secretPos_; }
    const Vec3& keyPos() const { return keyPos_; }
    const Vec3& bossPos() const { return bossPos_; }

    const std::vector<SectorMesh>& sectors() const { return sectors_; }
    const std::vector<StaticProp>& props() const { return props_; }
    const std::vector<TorchLight>& torchLights() const { return torchLights_; }
    const std::vector<EncounterSpawn>& encounterSpawns() const { return encounterSpawns_; }
    const std::vector<PickupSpawn>& pickupSpawns() const { return pickupSpawns_; }

private:
    void carveRect(int x0, int z0, int x1, int z1, float floorH, float ceilH,
                   uint8_t sectorId, uint8_t wallMat, uint8_t floorMat, uint8_t ceilMat,
                   CellType type = CellType::Floor);
    void extrudeGeometry();
    void generateProps();

    std::vector<Cell> cells_;
    std::vector<SectorMesh> sectors_;
    std::vector<StaticProp> props_;
    std::vector<TorchLight> torchLights_;
    std::vector<EncounterSpawn> encounterSpawns_;
    std::vector<PickupSpawn> pickupSpawns_;

    Vec3 playerStart_;
    Vec3 gatePos_;
    Vec3 secretPos_;
    Vec3 keyPos_;
    Vec3 bossPos_;
    bool gateOpen_ = false;
    bool secretOpen_ = false;
};

} // namespace dfps
