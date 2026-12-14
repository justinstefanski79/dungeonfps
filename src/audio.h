#pragma once

#include <cstdint>

namespace dfps {

enum class SoundId : uint8_t {
    MaceSwing = 0,
    MaceHit,
    ShotgunBlast,
    ShotgunReload,
    CrossbowFire,
    MortarFire,
    Explosion,
    Footstep,
    Dash,
    Jump,
    Pickup,
    KeyPickup,
    GateOpen,
    SecretOpen,
    PlayerHurt,
    EnemyHit,
    EnemyDeath,
    EnemyGrowl,
    EnemyTelegraph,
    BossRoar
};

class AudioEngine {
public:
    AudioEngine();
    ~AudioEngine();

    bool init(bool enabled);
    void shutdown();
    void play(SoundId id, float volume = 1.0f, float pitch = 1.0f, float pan = 0.0f);
    bool isActive() const { return active_; }

private:
    struct Impl;
    Impl* impl_ = nullptr;
    bool active_ = false;
};

} // namespace dfps
