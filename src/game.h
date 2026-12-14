#pragma once

#include "math.h"
#include "dungeon.h"
#include "platform.h"
#include "audio.h"
#include <vector>
#include <string>

namespace dfps {

constexpr int MAX_ENEMIES = 64;
constexpr int MAX_PROJECTILES = 128;
constexpr int MAX_PARTICLES = 512;
constexpr int MAX_GIBS = 192;
constexpr int MAX_DECALS = 128;
constexpr int MAX_PICKUPS = 48;

enum class GameMode : uint8_t {
    Title = 0,
    Playing,
    Paused,
    Dead,
    Victory
};

enum class WeaponType : uint8_t {
    RunedMace = 0,
    TwinShotgun,
    HellfireCrossbow,
    ArcaneMortar,
    Count
};

struct PointLight {
    Vec3 pos;
    Vec3 color;
    float radius = 10.0f;
    float intensity = 1.0f;
};

enum class EnemyAIState : uint8_t {
    Idle = 0,
    Chase,
    Telegraph,
    Attack,
    Stagger
};

struct Enemy {
    bool active = false;
    SpawnEnemyType type = SpawnEnemyType::SkeletonWarrior;
    EnemyAIState state = EnemyAIState::Idle;
    int sectorId = 0;

    Vec3 pos;
    Vec3 vel;
    float yaw = 0.0f;
    float radius = 0.45f;
    float height = 1.85f;
    float hp = 50.0f;
    float maxHp = 50.0f;
    float speed = 4.0f;

    float stateTimer = 0.0f;
    float attackCooldown = 0.0f;
    float walkPhase = 0.0f;
    float hitFlash = 0.0f;
    float telegraphRatio = 0.0f; // 0..1 glow during windup
    float strafeSign = 1.0f;
    bool enraged = false;
};

enum class ProjKind : uint8_t {
    CrossbowBolt = 0,
    MortarOrb,
    BoneArrow,
    ImpFireball,
    FiendFireball
};

struct Projectile {
    bool active = false;
    ProjKind kind = ProjKind::CrossbowBolt;
    bool fromPlayer = true;
    Vec3 pos;
    Vec3 vel;
    float radius = 0.22f;
    float damage = 25.0f;
    float splashRadius = 0.0f;
    float life = 3.0f;
    bool hasGravity = false;
    Vec3 color = {1.0f, 0.5f, 0.2f};
};

struct Particle {
    bool active = false;
    Vec3 pos;
    Vec3 vel;
    Vec3 color;
    float size = 0.12f;
    float life = 0.5f;
    float maxLife = 0.5f;
    float emissive = 1.0f;
    float gravity = 6.0f;
};

struct Gib {
    bool active = false;
    Vec3 pos;
    Vec3 vel;
    Vec3 rot;
    Vec3 angVel;
    Vec3 scale = {0.22f, 0.22f, 0.22f};
    Vec3 color = {0.65f, 0.12f, 0.10f};
    float life = 9.0f;
    bool isSphere = false;
};

struct BloodDecal {
    bool active = false;
    Vec3 pos;
    float radius = 0.6f;
    float yaw = 0.0f;
    Vec3 color = {0.32f, 0.02f, 0.03f};
};

struct Pickup {
    bool active = false;
    PickupKind kind = PickupKind::Health;
    Vec3 pos;
    int sectorId = 0;
    float bobOffset = 0.0f;
};

struct PlayerState {
    Vec3 pos;
    Vec3 vel;
    float yaw = 0.0f;
    float pitch = 0.0f;
    float eyeHeight = 1.62f;
    float radius = 0.42f;
    float height = 1.85f;
    bool onGround = false;

    float hp = 100.0f;
    float maxHp = 100.0f;
    float armor = 25.0f;
    float maxArmor = 100.0f;

    float dashTimer = 0.0f;
    float dashCooldown = 0.0f;
    Vec3 dashDir;

    float bobPhase = 0.0f;
    float bobAmount = 0.0f;
    float damageFlash = 0.0f;
    float pickupFlash = 0.0f;
    float hitMarkerTimer = 0.0f;
    float stepAccum = 0.0f;
    float lavaTickTimer = 0.0f;

    WeaponType weapon = WeaponType::RunedMace;
    int ammo[static_cast<int>(WeaponType::Count)] = {0, 16, 45, 6};
    int maxAmmo[static_cast<int>(WeaponType::Count)] = {0, 48, 120, 24};
    int shotgunMag = 2;
    float fireCooldown = 0.0f;
    float reloadTimer = 0.0f;
    float recoil = 0.0f;
    float swingTimer = 0.0f;
    float muzzleFlashTimer = 0.0f;
    float weaponSwitchTimer = 0.0f;

    bool hasIronKey = false;
    int currentSector = 0;

    Vec3 eyePos() const {
        float bobY = std::sin(bobPhase * 2.0f) * 0.045f * bobAmount;
        return {pos.x, pos.y + eyeHeight + bobY, pos.z};
    }

    Vec3 forward() const {
        float cp = std::cos(pitch);
        return {std::sin(yaw) * cp, std::sin(pitch), -std::cos(yaw) * cp};
    }

    Vec3 forwardXZ() const { return {std::sin(yaw), 0.0f, -std::cos(yaw)}; }
    Vec3 rightXZ() const { return {std::cos(yaw), 0.0f, std::sin(yaw)}; }
};

class Game {
public:
    void init(AudioEngine* audio);
    void reset();
    void startPlaying();
    void update(float dt, const InputState& input);

    // Public helpers used by combat & headless tests
    bool spawnEnemy(SpawnEnemyType type, const Vec3& pos, int sectorId);
    void triggerSectorEncounter(int sectorId);
    void fireCurrentWeapon();
    void damageEnemy(Enemy& e, float dmg, const Vec3& knockDir, float knockForce);
    void damagePlayer(float dmg);

    const Dungeon& dungeon() const { return dungeon_; }
    Dungeon& dungeonMut() { return dungeon_; }
    const PlayerState& player() const { return player_; }
    PlayerState& playerMut() { return player_; }
    GameMode mode() const { return mode_; }
    void setMode(GameMode m) { mode_ = m; }
    float time() const { return time_; }
    const std::string& statusBanner() const { return statusBanner_; }
    float statusBannerTimer() const { return statusBannerTimer_; }

    const Enemy* enemies() const { return enemies_; }
    Enemy* enemiesMut() { return enemies_; }
    const Projectile* projectiles() const { return projectiles_; }
    const Particle* particles() const { return particles_; }
    const Gib* gibs() const { return gibs_; }
    const BloodDecal* decals() const { return decals_; }
    const Pickup* pickups() const { return pickups_; }

    int activeEnemyCount() const;
    int totalKills() const { return totalKills_; }
    int sectorsTriggeredCount() const;
    const Enemy* activeBoss() const;

    void showBanner(const std::string& msg, float duration = 2.5f);
    void collectDynamicLights(std::vector<PointLight>& outLights) const;

private:
    void updatePlayer(float dt, const InputState& input);
    void updateWeapons(float dt, const InputState& input);
    void updateEnemies(float dt);
    void updateProjectiles(float dt);
    void updateParticlesAndGibs(float dt);
    void updatePickups(float dt);

    void spawnProjectile(ProjKind kind, bool fromPlayer, const Vec3& pos, const Vec3& vel,
                         float damage, float splashRadius, bool hasGravity, const Vec3& color);
    void spawnBurst(const Vec3& pos, const Vec3& color, int count, float speed, float size, float emissive);
    void spawnGibs(const Enemy& e, const Vec3& impulseDir);
    void spawnDecal(const Vec3& pos, float radius, const Vec3& color);
    void explodeAt(const Vec3& pos, float radius, float maxDmg, bool fromPlayer);
    void playSoundAt(SoundId id, const Vec3& worldPos, float baseVol = 1.0f, float pitch = 1.0f) const;

    Dungeon dungeon_;
    PlayerState player_;
    AudioEngine* audio_ = nullptr;
    Rng rng_{0x51A7C0DEu};

    GameMode mode_ = GameMode::Title;
    float time_ = 0.0f;
    std::string statusBanner_;
    float statusBannerTimer_ = 0.0f;

    Enemy enemies_[MAX_ENEMIES];
    Projectile projectiles_[MAX_PROJECTILES];
    Particle particles_[MAX_PARTICLES];
    Gib gibs_[MAX_GIBS];
    BloodDecal decals_[MAX_DECALS];
    Pickup pickups_[MAX_PICKUPS];

    int nextParticle_ = 0;
    int nextGib_ = 0;
    int nextDecal_ = 0;
    bool sectorTriggered_[NUM_SECTORS] = {};
    int totalKills_ = 0;
    float explosionFlashTimer_ = 0.0f;
    Vec3 explosionFlashPos_;
};

} // namespace dfps
