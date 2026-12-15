#include "game.h"
#include <cmath>
#include <algorithm>

namespace dfps {

void Game::init(AudioEngine* audio) {
    audio_ = audio;
    dungeon_.generate();
    reset();
    mode_ = GameMode::Title;
}

void Game::reset() {
    dungeon_.setGateOpen(false);
    dungeon_.setSecretOpen(false);
    player_ = PlayerState{};
    player_.pos = dungeon_.playerStart();
    player_.yaw = 0.0f;
    player_.pitch = 0.0f;
    player_.currentSector = dungeon_.getSectorAt(player_.pos.x, player_.pos.z);

    time_ = 0.0f;
    totalKills_ = 0;
    nextParticle_ = 0;
    nextGib_ = 0;
    nextDecal_ = 0;
    explosionFlashTimer_ = 0.0f;
    statusBanner_.clear();
    statusBannerTimer_ = 0.0f;

    for (auto& e : enemies_) e = Enemy{};
    for (auto& p : projectiles_) p = Projectile{};
    for (auto& pt : particles_) pt = Particle{};
    for (auto& g : gibs_) g = Gib{};
    for (auto& d : decals_) d = BloodDecal{};
    for (auto& pk : pickups_) pk = Pickup{};
    for (int s = 0; s < NUM_SECTORS; ++s) sectorTriggered_[s] = false;

    // Populate pickups from dungeon blueprint
    int idx = 0;
    for (const auto& ps : dungeon_.pickupSpawns()) {
        if (idx >= MAX_PICKUPS) break;
        pickups_[idx].active = true;
        pickups_[idx].kind = ps.kind;
        pickups_[idx].pos = ps.pos;
        pickups_[idx].sectorId = ps.sectorId;
        pickups_[idx].bobOffset = rng_.range(0.0f, TWO_PI);
        ++idx;
    }
}

void Game::startPlaying() {
    if (mode_ == GameMode::Dead || mode_ == GameMode::Victory) {
        reset();
    }
    mode_ = GameMode::Playing;
    showBanner("ENTER THE CRYPTS OF ASH & IRON", 3.0f);
}

void Game::playSoundAt(SoundId id, const Vec3& worldPos, float baseVol, float pitch) const {
    if (!audio_) return;
    Vec3 rel = worldPos - player_.eyePos();
    float dist = rel.length();
    float att = clampf(1.0f - dist / 34.0f, 0.12f, 1.0f);
    att = att * att;
    Vec3 dir = (dist > 0.05f) ? (rel / dist) : Vec3(0.0f);
    float pan = clampf(dot(dir, player_.rightXZ()), -1.0f, 1.0f);
    audio_->play(id, baseVol * att, pitch, pan);
}

void Game::showBanner(const std::string& msg, float duration) {
    statusBanner_ = msg;
    statusBannerTimer_ = duration;
}

bool Game::spawnEnemy(SpawnEnemyType type, const Vec3& pos, int sectorId) {
    for (int i = 0; i < MAX_ENEMIES; ++i) {
        if (enemies_[i].active) continue;
        Enemy& e = enemies_[i];
        e = Enemy{};
        e.active = true;
        e.type = type;
        e.state = EnemyAIState::Chase;
        e.sectorId = sectorId;
        e.pos = pos;
        e.pos.y = dungeon_.getFloorHeightAt(pos.x, pos.z);
        e.strafeSign = (rng_.nextU32() & 1u) ? 1.0f : -1.0f;
        e.walkPhase = rng_.range(0.0f, TWO_PI);
        e.attackCooldown = rng_.range(0.4f, 1.1f);

        switch (type) {
            case SpawnEnemyType::SkeletonWarrior:
                e.hp = e.maxHp = 55.0f;
                e.speed = 4.7f;
                e.radius = 0.42f;
                e.height = 1.80f;
                break;
            case SpawnEnemyType::BoneArcher:
                e.hp = e.maxHp = 45.0f;
                e.speed = 3.3f;
                e.radius = 0.40f;
                e.height = 1.78f;
                break;
            case SpawnEnemyType::StoneBrute:
                e.hp = e.maxHp = 165.0f;
                e.speed = 2.9f;
                e.radius = 0.68f;
                e.height = 2.45f;
                break;
            case SpawnEnemyType::CryptHound:
                e.hp = e.maxHp = 42.0f;
                e.speed = 6.6f;
                e.radius = 0.44f;
                e.height = 1.05f;
                break;
            case SpawnEnemyType::FloatingImp:
                e.hp = e.maxHp = 65.0f;
                e.speed = 3.6f;
                e.radius = 0.46f;
                e.height = 1.65f;
                e.pos.y += 1.4f;
                break;
            case SpawnEnemyType::PitFiend:
                e.hp = e.maxHp = 580.0f;
                e.speed = 3.4f;
                e.radius = 0.92f;
                e.height = 3.35f;
                break;
        }
        return true;
    }
    return false;
}

void Game::triggerSectorEncounter(int sectorId) {
    if (sectorId < 0 || sectorId >= NUM_SECTORS) return;
    if (sectorTriggered_[sectorId]) return;
    sectorTriggered_[sectorId] = true;

    int spawned = 0;
    for (const auto& sp : dungeon_.encounterSpawns()) {
        if (sp.sectorId == sectorId) {
            if (spawnEnemy(sp.type, sp.pos, sectorId)) {
                ++spawned;
            }
        }
    }
    if (spawned > 0) {
        if (sectorId == 6) {
            showBanner("THE HORNED PIT FIEND AWAKENS!", 3.5f);
            if (audio_) audio_->play(SoundId::BossRoar, 1.0f);
        } else {
            if (audio_) audio_->play(SoundId::EnemyGrowl, 0.75f);
        }
    }
}

void Game::update(float dt, const InputState& input) {
    time_ += dt;
    if (statusBannerTimer_ > 0.0f) statusBannerTimer_ = std::max(0.0f, statusBannerTimer_ - dt);
    if (explosionFlashTimer_ > 0.0f) explosionFlashTimer_ = std::max(0.0f, explosionFlashTimer_ - dt);

    if (mode_ == GameMode::Title) {
        if (input.pressed(Key::Enter) || input.pressed(Key::Space) || input.mouseLeftPressed) {
            startPlaying();
        }
        return;
    }

    if (mode_ == GameMode::Paused) {
        if (input.pressed(Key::Escape) || input.pressed(Key::Enter)) {
            mode_ = GameMode::Playing;
        }
        return;
    }

    if (mode_ == GameMode::Dead || mode_ == GameMode::Victory) {
        if (input.pressed(Key::Enter) || input.pressed(Key::R)) {
            startPlaying();
        }
        return;
    }

    if (input.pressed(Key::Escape)) {
        mode_ = GameMode::Paused;
        return;
    }

    updatePlayer(dt, input);
    updateWeapons(dt, input);
    updateEnemies(dt);
    updateProjectiles(dt);
    updatePickups(dt);
    updateParticlesAndGibs(dt);
}

void Game::updatePlayer(float dt, const InputState& input) {
    constexpr float mouseSens = 0.0022f;
    player_.yaw += input.mouseDX * mouseSens;
    player_.pitch = clampf(player_.pitch - input.mouseDY * mouseSens, -1.48f, 1.48f);

    WeaponType prevWep = player_.weapon;
    if (input.pressed(Key::Num1)) player_.weapon = WeaponType::RunedMace;
    if (input.pressed(Key::Num2)) player_.weapon = WeaponType::TwinShotgun;
    if (input.pressed(Key::Num3)) player_.weapon = WeaponType::HellfireCrossbow;
    if (input.pressed(Key::Num4)) player_.weapon = WeaponType::ArcaneMortar;
    if (input.wheelDelta != 0) {
        int cur = static_cast<int>(player_.weapon);
        int cnt = static_cast<int>(WeaponType::Count);
        cur = (cur + (input.wheelDelta > 0 ? 1 : cnt - 1)) % cnt;
        player_.weapon = static_cast<WeaponType>(cur);
    }
    if (player_.weapon != prevWep) {
        player_.weaponSwitchTimer = 0.22f;
        player_.reloadTimer = 0.0f;
    }

    Vec3 fwd = player_.forwardXZ();
    Vec3 right = player_.rightXZ();
    Vec3 wish(0.0f);
    if (input.down(Key::W)) wish += fwd;
    if (input.down(Key::S)) wish -= fwd;
    if (input.down(Key::D)) wish += right;
    if (input.down(Key::A)) wish -= right;
    if (wish.lengthSq() > 1e-4f) wish = wish.normalized();

    player_.dashCooldown = std::max(0.0f, player_.dashCooldown - dt);
    if (input.pressed(Key::Shift) && player_.dashCooldown <= 0.0f) {
        player_.dashDir = (wish.lengthSq() > 1e-4f) ? wish : fwd;
        player_.dashTimer = 0.16f;
        player_.dashCooldown = 1.15f;
        if (audio_) audio_->play(SoundId::Dash, 0.7f);
    }

    if (player_.dashTimer > 0.0f) {
        player_.dashTimer -= dt;
        player_.vel.x = player_.dashDir.x * 18.5f;
        player_.vel.z = player_.dashDir.z * 18.5f;
    } else {
        float maxSpeed = 7.4f;
        float accel = player_.onGround ? 48.0f : 14.0f;
        float friction = player_.onGround ? 10.5f : 1.5f;

        float speed = std::sqrt(player_.vel.x * player_.vel.x + player_.vel.z * player_.vel.z);
        if (speed > 0.001f) {
            float drop = speed * friction * dt;
            float newSpeed = std::max(0.0f, speed - drop) / speed;
            player_.vel.x *= newSpeed;
            player_.vel.z *= newSpeed;
        }

        player_.vel.x += wish.x * accel * dt;
        player_.vel.z += wish.z * accel * dt;
        float newHoriz = std::sqrt(player_.vel.x * player_.vel.x + player_.vel.z * player_.vel.z);
        if (newHoriz > maxSpeed) {
            float s = maxSpeed / newHoriz;
            player_.vel.x *= s;
            player_.vel.z *= s;
        }
    }

    if (input.pressed(Key::Space) && player_.onGround) {
        player_.vel.y = 6.9f;
        player_.onGround = false;
        if (audio_) audio_->play(SoundId::Jump, 0.55f);
    }
    player_.vel.y -= 18.5f * dt;

    player_.pos.x += player_.vel.x * dt;
    player_.pos.z += player_.vel.z * dt;
    constexpr float stepHeight = 0.55f;
    dungeon_.resolveCylinder(player_.pos, player_.radius, player_.height, stepHeight);

    player_.pos.y += player_.vel.y * dt;
    float floorY = dungeon_.getFloorHeightAt(player_.pos.x, player_.pos.z);
    float ceilY = dungeon_.getCeilHeightAt(player_.pos.x, player_.pos.z);

    if (player_.pos.y <= floorY + 0.01f) {
        player_.pos.y = floorY;
        if (player_.vel.y < 0.0f) player_.vel.y = 0.0f;
        player_.onGround = true;
    } else if (player_.onGround && player_.pos.y - floorY <= stepHeight && player_.vel.y <= 0.0f) {
        player_.pos.y = floorY;
        player_.vel.y = 0.0f;
    } else {
        player_.onGround = false;
    }

    if (player_.pos.y + player_.height > ceilY) {
        player_.pos.y = ceilY - player_.height;
        if (player_.vel.y > 0.0f) player_.vel.y = 0.0f;
    }

    // Lava hazard
    if (dungeon_.isLavaAt(player_.pos.x, player_.pos.z) && player_.pos.y <= floorY + 0.35f) {
        player_.lavaTickTimer -= dt;
        if (player_.lavaTickTimer <= 0.0f) {
            player_.lavaTickTimer = 0.45f;
            damagePlayer(12.0f);
        }
    } else {
        player_.lavaTickTimer = 0.0f;
    }

    // Interact with secret wall or locked gate
    if (input.pressed(Key::E)) {
        if (!dungeon_.isSecretOpen() && distXZ(player_.pos, dungeon_.secretPos()) < 3.2f) {
            dungeon_.setSecretOpen(true);
            showBanner("SECRET ALCOVE UNCOVERED!", 2.5f);
            spawnBurst(dungeon_.secretPos() + Vec3(0, 1.5f, 0), {0.65f, 0.35f, 1.0f}, 20, 4.5f, 0.14f, 2.0f);
            playSoundAt(SoundId::SecretOpen, dungeon_.secretPos(), 0.9f);
        }
        if (!dungeon_.isGateOpen() && distXZ(player_.pos, dungeon_.gatePos()) < 3.6f) {
            if (player_.hasIronKey) {
                dungeon_.setGateOpen(true);
                showBanner("IRON PORTCULLIS UNLOCKED!", 2.5f);
                playSoundAt(SoundId::GateOpen, dungeon_.gatePos(), 0.95f);
            } else {
                showBanner("LOCKED: FIND THE IRON KEY IN THE BONE OSSUARY", 2.5f);
            }
        }
    }

    // Auto-unlock gate if player walks right up to it with Iron Key
    if (!dungeon_.isGateOpen() && player_.hasIronKey && distXZ(player_.pos, dungeon_.gatePos()) < 2.4f) {
        dungeon_.setGateOpen(true);
        showBanner("IRON PORTCULLIS UNLOCKED!", 2.5f);
        playSoundAt(SoundId::GateOpen, dungeon_.gatePos(), 0.95f);
    }

    float horizSpeed = std::sqrt(player_.vel.x * player_.vel.x + player_.vel.z * player_.vel.z);
    if (player_.onGround && horizSpeed > 0.4f) {
        player_.bobAmount = lerpf(player_.bobAmount, clampf(horizSpeed / 7.4f, 0.0f, 1.0f), dt * 10.0f);
        player_.bobPhase += dt * (4.2f + horizSpeed * 0.45f);
        player_.stepAccum += horizSpeed * dt;
        if (player_.stepAccum >= 2.2f) {
            player_.stepAccum = 0.0f;
            if (audio_) audio_->play(SoundId::Footstep, 0.35f, rng_.range(0.9f, 1.12f));
        }
    } else {
        player_.bobAmount = lerpf(player_.bobAmount, 0.0f, dt * 8.0f);
    }

    player_.damageFlash = std::max(0.0f, player_.damageFlash - dt * 2.2f);
    player_.pickupFlash = std::max(0.0f, player_.pickupFlash - dt * 2.8f);
    player_.hitMarkerTimer = std::max(0.0f, player_.hitMarkerTimer - dt * 4.0f);
    player_.muzzleFlashTimer = std::max(0.0f, player_.muzzleFlashTimer - dt);
    player_.recoil = std::max(0.0f, player_.recoil - dt * 4.5f);
    player_.swingTimer = std::max(0.0f, player_.swingTimer - dt);
    player_.weaponSwitchTimer = std::max(0.0f, player_.weaponSwitchTimer - dt);

    // Track sector & trigger pooled encounter streaming
    int sec = dungeon_.getSectorAt(player_.pos.x, player_.pos.z);
    if (sec != player_.currentSector) {
        player_.currentSector = sec;
        if (sec >= 0 && sec < static_cast<int>(dungeon_.sectors().size())) {
            showBanner(dungeon_.sectors()[sec].name, 2.2f);
        }
        triggerSectorEncounter(sec);
    }
}

void Game::updateWeapons(float dt, const InputState& input) {
    player_.fireCooldown = std::max(0.0f, player_.fireCooldown - dt);

    if (player_.reloadTimer > 0.0f) {
        player_.reloadTimer -= dt;
        if (player_.reloadTimer <= 0.0f) {
            player_.reloadTimer = 0.0f;
            int shellsIdx = static_cast<int>(WeaponType::TwinShotgun);
            player_.shotgunMag = std::min(2, player_.ammo[shellsIdx]);
        }
        return;
    }

    if (input.pressed(Key::R) && player_.weapon == WeaponType::TwinShotgun) {
        int shellsIdx = static_cast<int>(WeaponType::TwinShotgun);
        if (player_.shotgunMag < 2 && player_.ammo[shellsIdx] > player_.shotgunMag) {
            player_.reloadTimer = 0.65f;
            if (audio_) audio_->play(SoundId::ShotgunReload, 0.7f);
            return;
        }
    }

    bool wantFire = (player_.weapon == WeaponType::HellfireCrossbow)
                    ? input.mouseLeft
                    : (input.mouseLeft || input.mouseLeftPressed);

    if (wantFire && player_.fireCooldown <= 0.0f && player_.weaponSwitchTimer <= 0.05f) {
        fireCurrentWeapon();
    }
}

void Game::fireCurrentWeapon() {
    Vec3 eye = player_.eyePos();
    Vec3 fwd = player_.forward();
    Vec3 right = cross(fwd, Vec3(0, 1, 0)).normalized();
    Vec3 up = cross(right, fwd).normalized();

    int wIdx = static_cast<int>(player_.weapon);

    if (player_.weapon == WeaponType::RunedMace) {
        player_.fireCooldown = 0.44f;
        player_.swingTimer = 0.34f;
        player_.recoil = 0.55f;
        if (audio_) audio_->play(SoundId::MaceSwing, 0.8f);

        bool hitAny = false;
        for (auto& e : enemies_) {
            if (!e.active) continue;
            Vec3 toE = (e.pos + Vec3(0, e.height * 0.5f, 0)) - eye;
            float dist = toE.length();
            if (dist <= 3.35f + e.radius) {
                Vec3 dir = toE / std::max(dist, 0.001f);
                if (dot(dir, fwd) > 0.42f) {
                    damageEnemy(e, 52.0f, dir, 7.5f);
                    hitAny = true;
                }
            }
        }
        if (hitAny && audio_) audio_->play(SoundId::MaceHit, 0.9f);

    } else if (player_.weapon == WeaponType::TwinShotgun) {
        if (player_.ammo[wIdx] <= 0) return;
        if (player_.shotgunMag <= 0) {
            player_.reloadTimer = 0.65f;
            if (audio_) audio_->play(SoundId::ShotgunReload, 0.7f);
            return;
        }
        player_.ammo[wIdx] -= 1;
        player_.shotgunMag -= 1;
        player_.fireCooldown = 0.42f;
        player_.recoil = 1.0f;
        player_.muzzleFlashTimer = 0.09f;
        if (audio_) audio_->play(SoundId::ShotgunBlast, 0.95f);

        constexpr int PELLETS = 9;
        for (int p = 0; p < PELLETS; ++p) {
            float sx = rng_.range(-0.085f, 0.085f);
            float sy = rng_.range(-0.065f, 0.065f);
            Vec3 dir = (fwd + right * sx + up * sy).normalized();

            float wallDist = 42.0f;
            Vec3 wallNorm(0, 1, 0);
            bool hitWall = dungeon_.raycast(eye, dir, 42.0f, wallDist, wallNorm);

            // Check closest enemy intersection along ray
            float bestDist = wallDist;
            Enemy* hitEnemy = nullptr;
            for (auto& e : enemies_) {
                if (!e.active) continue;
                Vec3 center = e.pos + Vec3(0, e.height * 0.52f, 0);
                Vec3 oc = center - eye;
                float proj = dot(oc, dir);
                if (proj < 0.0f || proj > bestDist) continue;
                Vec3 closest = eye + dir * proj;
                float dx = closest.x - center.x;
                float dz = closest.z - center.z;
                float dy = std::abs(closest.y - center.y);
                if (dx * dx + dz * dz <= (e.radius + 0.16f) * (e.radius + 0.16f) &&
                    dy <= e.height * 0.58f) {
                    bestDist = proj;
                    hitEnemy = &e;
                }
            }

            if (hitEnemy) {
                damageEnemy(*hitEnemy, 16.0f, dir, 2.2f);
                spawnBurst(eye + dir * bestDist, {0.85f, 0.12f, 0.10f}, 3, 3.0f, 0.08f, 0.4f);
            } else if (hitWall) {
                spawnBurst(eye + dir * wallDist, {0.95f, 0.72f, 0.35f}, 2, 2.5f, 0.06f, 1.5f);
            }
        }

        if (player_.shotgunMag == 0 && player_.ammo[wIdx] > 0) {
            player_.reloadTimer = 0.65f;
            if (audio_) audio_->play(SoundId::ShotgunReload, 0.7f);
        }

    } else if (player_.weapon == WeaponType::HellfireCrossbow) {
        if (player_.ammo[wIdx] <= 0) return;
        player_.ammo[wIdx] -= 1;
        player_.fireCooldown = 0.16f;
        player_.recoil = 0.38f;
        player_.muzzleFlashTimer = 0.05f;
        if (audio_) audio_->play(SoundId::CrossbowFire, 0.75f, rng_.range(0.95f, 1.08f));

        Vec3 spawnPos = eye + fwd * 0.55f + right * 0.16f - up * 0.10f;
        spawnProjectile(ProjKind::CrossbowBolt, true, spawnPos, fwd * 38.0f,
                        28.0f, 0.0f, false, {1.0f, 0.42f, 0.12f});

    } else if (player_.weapon == WeaponType::ArcaneMortar) {
        if (player_.ammo[wIdx] <= 0) return;
        player_.ammo[wIdx] -= 1;
        player_.fireCooldown = 0.88f;
        player_.recoil = 0.95f;
        player_.muzzleFlashTimer = 0.11f;
        if (audio_) audio_->play(SoundId::MortarFire, 0.9f);

        Vec3 spawnPos = eye + fwd * 0.65f + right * 0.14f - up * 0.08f;
        Vec3 vel = fwd * 19.5f + Vec3(0.0f, 3.8f, 0.0f);
        spawnProjectile(ProjKind::MortarOrb, true, spawnPos, vel,
                        115.0f, 4.8f, true, {0.65f, 0.32f, 1.0f});
    }
}

void Game::damageEnemy(Enemy& e, float dmg, const Vec3& knockDir, float knockForce) {
    if (!e.active) return;
    e.hp -= dmg;
    e.hitFlash = 1.0f;
    player_.hitMarkerTimer = 1.0f;

    float resist = (e.type == SpawnEnemyType::PitFiend) ? 0.15f :
                   (e.type == SpawnEnemyType::StoneBrute ? 0.35f : 1.0f);
    e.vel.x += knockDir.x * knockForce * resist;
    e.vel.z += knockDir.z * knockForce * resist;

    if (e.type == SpawnEnemyType::PitFiend && !e.enraged && e.hp <= e.maxHp * 0.5f && e.hp > 0.0f) {
        e.enraged = true;
        e.speed *= 1.35f;
        showBanner("THE PIT FIEND ENRAGES!", 2.5f);
        playSoundAt(SoundId::BossRoar, e.pos, 1.0f, 1.15f);
    }

    if (e.hp <= 0.0f) {
        e.active = false;
        totalKills_++;
        spawnGibs(e, knockDir);
        Vec3 decalCol = (e.type == SpawnEnemyType::FloatingImp || e.type == SpawnEnemyType::PitFiend)
                        ? Vec3(0.28f, 0.04f, 0.32f)
                        : Vec3(0.36f, 0.02f, 0.03f);
        spawnDecal(e.pos, e.radius * 1.9f, decalCol);
        spawnBurst(e.pos + Vec3(0, e.height * 0.5f, 0), {0.72f, 0.08f, 0.08f}, 14, 4.6f, 0.16f, 0.25f);
        playSoundAt(SoundId::EnemyDeath, e.pos, 0.9f, rng_.range(0.85f, 1.15f));

        if (e.type == SpawnEnemyType::PitFiend) {
            mode_ = GameMode::Victory;
            showBanner("THE PIT FIEND IS SLAIN - VICTORY!", 5.0f);
        }
    } else {
        playSoundAt(SoundId::EnemyHit, e.pos, 0.65f, rng_.range(0.9f, 1.15f));
    }
}

void Game::damagePlayer(float dmg) {
    if (player_.dashTimer > 0.0f) return; // Dash i-frames
    if (mode_ != GameMode::Playing) return;

    float absorbed = std::min(player_.armor, dmg * 0.55f);
    player_.armor -= absorbed;
    player_.hp = std::max(0.0f, player_.hp - (dmg - absorbed));
    player_.damageFlash = clampf(player_.damageFlash + 0.65f, 0.0f, 1.0f);
    if (audio_) audio_->play(SoundId::PlayerHurt, 0.85f);

    if (player_.hp <= 0.0f) {
        mode_ = GameMode::Dead;
        showBanner("YOU HAVE FALLEN IN THE CRYPTS", 4.0f);
    }
}

void Game::updateEnemies(float dt) {
    Vec3 pPos = player_.pos;

    for (auto& e : enemies_) {
        if (!e.active) continue;
        e.hitFlash = std::max(0.0f, e.hitFlash - dt * 6.0f);
        e.attackCooldown = std::max(0.0f, e.attackCooldown - dt);

        Vec3 toP = pPos - e.pos;
        float dist = std::sqrt(toP.x * toP.x + toP.z * toP.z);
        Vec3 dirXZ = dist > 1e-4f ? Vec3(toP.x / dist, 0.0f, toP.z / dist) : Vec3(0, 0, -1);

        // Smoothly face player
        float targetYaw = std::atan2(dirXZ.x, dirXZ.z);
        e.yaw = targetYaw;

        bool isRanged = (e.type == SpawnEnemyType::BoneArcher || e.type == SpawnEnemyType::FloatingImp);
        bool isBoss = (e.type == SpawnEnemyType::PitFiend);
        float meleeRange = e.radius + player_.radius + (isBoss ? 1.4f : 0.85f);
        float rangedRange = isBoss ? 18.0f : 16.0f;

        if (e.state == EnemyAIState::Chase) {
            e.telegraphRatio = 0.0f;
            Vec3 moveDir = dirXZ;

            if (isRanged && dist < 8.5f) {
                // Strafe around player
                Vec3 side(-dirXZ.z * e.strafeSign, 0.0f, dirXZ.x * e.strafeSign);
                moveDir = (dist < 4.5f ? -dirXZ * 0.6f + side : side).normalized();
            }

            // Separation from sibling enemies
            for (const auto& o : enemies_) {
                if (!o.active || &o == &e) continue;
                Vec3 diff = e.pos - o.pos;
                diff.y = 0.0f;
                float d2 = diff.lengthSq();
                float minSep = e.radius + o.radius + 0.3f;
                if (d2 > 1e-5f && d2 < minSep * minSep) {
                    moveDir += diff.normalized() * 0.9f;
                }
            }
            if (moveDir.lengthSq() > 1e-4f) moveDir = moveDir.normalized();

            e.vel.x = lerpf(e.vel.x, moveDir.x * e.speed, dt * 7.0f);
            e.vel.z = lerpf(e.vel.z, moveDir.z * e.speed, dt * 7.0f);
            e.walkPhase += dt * (4.0f + e.speed * 0.9f);

            // Check attack trigger
            if (e.attackCooldown <= 0.0f) {
                if (!isRanged && dist <= meleeRange + (e.type == SpawnEnemyType::CryptHound ? 2.2f : 0.0f)) {
                    e.state = EnemyAIState::Telegraph;
                    e.stateTimer = (e.type == SpawnEnemyType::StoneBrute || isBoss) ? 0.55f : 0.28f;
                    playSoundAt(SoundId::EnemyTelegraph, e.pos, 0.65f, rng_.range(0.9f, 1.1f));
                } else if ((isRanged || isBoss) && dist <= rangedRange) {
                    // Verify line of sight
                    float rDist = 0.0f;
                    Vec3 rNorm;
                    Vec3 eyeE = e.pos + Vec3(0, e.height * 0.65f, 0);
                    Vec3 aimDir = (player_.eyePos() - eyeE).normalized();
                    bool blocked = dungeon_.raycast(eyeE, aimDir, dist - 0.5f, rDist, rNorm);
                    if (!blocked) {
                        e.state = EnemyAIState::Telegraph;
                        e.stateTimer = isBoss ? (e.enraged ? 0.42f : 0.60f) : 0.48f;
                        playSoundAt(SoundId::EnemyTelegraph, e.pos, 0.6f, rng_.range(0.9f, 1.1f));
                    }
                }
            }
        } else if (e.state == EnemyAIState::Telegraph) {
            e.vel.x *= std::max(0.0f, 1.0f - dt * 8.0f);
            e.vel.z *= std::max(0.0f, 1.0f - dt * 8.0f);
            e.stateTimer -= dt;
            e.telegraphRatio = clampf(1.0f - e.stateTimer / 0.5f, 0.2f, 1.0f);
            if (e.stateTimer <= 0.0f) {
                e.state = EnemyAIState::Attack;
                e.stateTimer = 0.18f;

                Vec3 eyeE = e.pos + Vec3(0, e.height * 0.65f, 0);
                Vec3 toEye = (player_.eyePos() - eyeE).normalized();

                if (e.type == SpawnEnemyType::BoneArcher) {
                    spawnProjectile(ProjKind::BoneArrow, false, eyeE + toEye * 0.6f, toEye * 20.0f,
                                    11.0f, 0.0f, false, {0.92f, 0.88f, 0.72f});
                    e.attackCooldown = 1.65f;
                } else if (e.type == SpawnEnemyType::FloatingImp) {
                    spawnProjectile(ProjKind::ImpFireball, false, eyeE + toEye * 0.6f, toEye * 15.5f,
                                    14.0f, 0.0f, false, {1.0f, 0.42f, 0.12f});
                    e.attackCooldown = 1.85f;
                } else if (e.type == SpawnEnemyType::PitFiend) {
                    if (dist <= meleeRange + 1.5f) {
                        // Ground slam shockwave + billowing ash
                        spawnBurst(e.pos + Vec3(0, 0.3f, 0), {1.0f, 0.35f, 0.10f}, 20, 7.2f, 0.20f, 2.2f);
                        spawnBurst(e.pos + Vec3(0, 0.4f, 0), {0.35f, 0.32f, 0.34f}, 12, 3.8f, 0.26f, 0.0f);
                        if (dist <= 4.2f) damagePlayer(24.0f);
                        playSoundAt(SoundId::Explosion, e.pos, 0.85f);
                    } else {
                        // 3-way (or 5-way when enraged) fireball fan
                        int count = e.enraged ? 5 : 3;
                        float spread = 0.22f;
                        Vec3 right(-toEye.z, 0.0f, toEye.x);
                        for (int k = 0; k < count; ++k) {
                            float off = (k - (count - 1) * 0.5f) * spread;
                            Vec3 d = (toEye + right * off).normalized();
                            spawnProjectile(ProjKind::FiendFireball, false, eyeE + d * 1.0f, d * 17.5f,
                                            16.0f, 1.5f, false, {1.0f, 0.25f, 0.08f});
                        }
                    }
                    e.attackCooldown = e.enraged ? 1.15f : 1.75f;
                } else {
                    // Melee / Lunge / Brute Slam
                    if (e.type == SpawnEnemyType::CryptHound) {
                        e.vel.x = dirXZ.x * 13.0f;
                        e.vel.z = dirXZ.z * 13.0f;
                    }
                    float hitDist = (e.type == SpawnEnemyType::StoneBrute) ? 3.2f : (meleeRange + 0.65f);
                    if (dist <= hitDist) {
                        float dmg = (e.type == SpawnEnemyType::StoneBrute) ? 20.0f :
                                    (e.type == SpawnEnemyType::CryptHound ? 10.0f : 12.0f);
                        damagePlayer(dmg);
                    }
                    if (e.type == SpawnEnemyType::StoneBrute) {
                        spawnBurst(e.pos + Vec3(0, 0.2f, 0), {0.75f, 0.65f, 0.55f}, 12, 4.5f, 0.15f, 0.3f);
                    }
                    e.attackCooldown = (e.type == SpawnEnemyType::CryptHound) ? 1.05f : 1.35f;
                }
            }
        } else if (e.state == EnemyAIState::Attack) {
            e.stateTimer -= dt;
            e.telegraphRatio = 0.0f;
            if (e.stateTimer <= 0.0f) {
                e.state = EnemyAIState::Chase;
            }
        }

        // Integrate enemy position
        e.pos.x += e.vel.x * dt;
        e.pos.z += e.vel.z * dt;
        dungeon_.resolveCylinder(e.pos, e.radius, e.height, 0.65f);

        float floorY = dungeon_.getFloorHeightAt(e.pos.x, e.pos.z);
        if (e.type == SpawnEnemyType::FloatingImp) {
            float targetY = floorY + 1.5f + std::sin(time_ * 3.2f + e.walkPhase) * 0.28f;
            e.pos.y = lerpf(e.pos.y, targetY, dt * 5.0f);
        } else {
            e.pos.y = lerpf(e.pos.y, floorY, dt * 14.0f);
        }
    }
}

void Game::spawnProjectile(ProjKind kind, bool fromPlayer, const Vec3& pos, const Vec3& vel,
                           float damage, float splashRadius, bool hasGravity, const Vec3& color) {
    for (int i = 0; i < MAX_PROJECTILES; ++i) {
        if (projectiles_[i].active) continue;
        Projectile& p = projectiles_[i];
        p.active = true;
        p.kind = kind;
        p.fromPlayer = fromPlayer;
        p.pos = pos;
        p.vel = vel;
        p.damage = damage;
        p.splashRadius = splashRadius;
        p.hasGravity = hasGravity;
        p.color = color;
        p.radius = (kind == ProjKind::MortarOrb || kind == ProjKind::FiendFireball) ? 0.28f : 0.18f;
        p.life = 4.0f;
        return;
    }
}

void Game::explodeAt(const Vec3& pos, float radius, float maxDmg, bool fromPlayer) {
    spawnBurst(pos, fromPlayer ? Vec3(0.75f, 0.38f, 1.0f) : Vec3(1.0f, 0.42f, 0.12f),
               22, 6.8f, 0.18f, 2.5f);
    spawnBurst(pos, {0.28f, 0.26f, 0.30f}, 10, 3.2f, 0.28f, 0.0f);
    explosionFlashPos_ = pos;
    explosionFlashTimer_ = 0.22f;
    playSoundAt(SoundId::Explosion, pos, 1.0f);

    if (fromPlayer) {
        for (auto& e : enemies_) {
            if (!e.active) continue;
            Vec3 center = e.pos + Vec3(0, e.height * 0.5f, 0);
            Vec3 diff = center - pos;
            float d = diff.length();
            if (d <= radius + e.radius) {
                float falloff = clampf(1.0f - d / (radius + e.radius), 0.25f, 1.0f);
                damageEnemy(e, maxDmg * falloff, diff.normalized(), 9.0f * falloff);
            }
        }
    } else {
        float d = (player_.eyePos() - pos).length();
        if (d <= radius) {
            damagePlayer(maxDmg * clampf(1.0f - d / radius, 0.3f, 1.0f));
        }
    }
}

void Game::updateProjectiles(float dt) {
    for (auto& p : projectiles_) {
        if (!p.active) continue;
        p.life -= dt;
        if (p.life <= 0.0f) {
            p.active = false;
            continue;
        }
        if (p.hasGravity) {
            p.vel.y -= 15.0f * dt;
        }
        Vec3 next = p.pos + p.vel * dt;

        // Trail particle
        if ((rng_.nextU32() & 3u) == 0) {
            spawnBurst(p.pos, p.color, 1, 0.8f, 0.07f, 2.0f);
        }

        // World collision
        int gx, gz;
        dungeon_.worldToGrid(next, gx, gz);
        float fy = dungeon_.getFloorHeightAt(next.x, next.z);
        float cy = dungeon_.getCeilHeightAt(next.x, next.z);
        bool hitWorld = !dungeon_.isCellPassable(gx, gz) || next.y <= fy + 0.05f || next.y >= cy - 0.05f;
        if (hitWorld) {
            if (p.splashRadius > 0.0f) {
                explodeAt(p.pos, p.splashRadius, p.damage, p.fromPlayer);
            } else {
                spawnBurst(p.pos, p.color, 6, 3.2f, 0.08f, 1.8f);
            }
            p.active = false;
            continue;
        }

        p.pos = next;

        // Entity collision
        if (p.fromPlayer) {
            for (auto& e : enemies_) {
                if (!e.active) continue;
                Vec3 center = e.pos + Vec3(0, e.height * 0.52f, 0);
                float dx = p.pos.x - center.x;
                float dz = p.pos.z - center.z;
                float dy = std::abs(p.pos.y - center.y);
                float rr = e.radius + p.radius;
                if (dx * dx + dz * dz <= rr * rr && dy <= e.height * 0.56f) {
                    if (p.splashRadius > 0.0f) {
                        explodeAt(p.pos, p.splashRadius, p.damage, true);
                    } else {
                        damageEnemy(e, p.damage, p.vel.normalized(), 3.0f);
                        spawnBurst(p.pos, p.color, 7, 3.8f, 0.09f, 1.8f);
                    }
                    p.active = false;
                    break;
                }
            }
        } else {
            Vec3 pCenter = player_.pos + Vec3(0, player_.height * 0.5f, 0);
            float dx = p.pos.x - pCenter.x;
            float dz = p.pos.z - pCenter.z;
            float dy = std::abs(p.pos.y - pCenter.y);
            float rr = player_.radius + p.radius;
            if (dx * dx + dz * dz <= rr * rr && dy <= player_.height * 0.55f) {
                if (p.splashRadius > 0.0f) {
                    explodeAt(p.pos, p.splashRadius, p.damage, false);
                } else {
                    damagePlayer(p.damage);
                }
                p.active = false;
            }
        }
    }
}

void Game::updatePickups(float dt) {
    (void)dt;
    for (auto& pk : pickups_) {
        if (!pk.active) continue;
        if (distXZ(player_.pos, pk.pos) < 1.35f && std::abs(player_.pos.y + 0.8f - pk.pos.y) < 1.8f) {
            bool taken = false;
            switch (pk.kind) {
                case PickupKind::Health:
                    if (player_.hp < player_.maxHp) {
                        player_.hp = std::min(player_.maxHp, player_.hp + 30.0f);
                        taken = true;
                        showBanner("+30 HEALTH", 1.5f);
                    }
                    break;
                case PickupKind::Armor:
                    if (player_.armor < player_.maxArmor) {
                        player_.armor = std::min(player_.maxArmor, player_.armor + 35.0f);
                        taken = true;
                        showBanner("+35 ARMOR", 1.5f);
                    }
                    break;
                case PickupKind::Shells: {
                    int idx = static_cast<int>(WeaponType::TwinShotgun);
                    if (player_.ammo[idx] < player_.maxAmmo[idx]) {
                        player_.ammo[idx] = std::min(player_.maxAmmo[idx], player_.ammo[idx] + 10);
                        taken = true;
                        showBanner("+10 SHOTGUN SHELLS", 1.5f);
                    }
                    break;
                }
                case PickupKind::Bolts: {
                    int idx = static_cast<int>(WeaponType::HellfireCrossbow);
                    if (player_.ammo[idx] < player_.maxAmmo[idx]) {
                        player_.ammo[idx] = std::min(player_.maxAmmo[idx], player_.ammo[idx] + 25);
                        taken = true;
                        showBanner("+25 HELLFIRE BOLTS", 1.5f);
                    }
                    break;
                }
                case PickupKind::MortarOrbs: {
                    int idx = static_cast<int>(WeaponType::ArcaneMortar);
                    if (player_.ammo[idx] < player_.maxAmmo[idx]) {
                        player_.ammo[idx] = std::min(player_.maxAmmo[idx], player_.ammo[idx] + 4);
                        taken = true;
                        showBanner("+4 ARCANE MORTAR ORBS", 1.5f);
                    }
                    break;
                }
                case PickupKind::IronKey:
                    player_.hasIronKey = true;
                    taken = true;
                    showBanner("IRON GATE KEY ACQUIRED!", 3.0f);
                    if (audio_) audio_->play(SoundId::KeyPickup, 0.95f);
                    break;
            }
            if (taken) {
                pk.active = false;
                player_.pickupFlash = 0.85f;
                if (pk.kind != PickupKind::IronKey && audio_) {
                    audio_->play(SoundId::Pickup, 0.7f);
                }
            }
        }
    }
}

void Game::spawnBurst(const Vec3& pos, const Vec3& color, int count, float speed, float size, float emissive) {
    for (int i = 0; i < count; ++i) {
        Particle& pt = particles_[nextParticle_];
        nextParticle_ = (nextParticle_ + 1) % MAX_PARTICLES;
        pt.active = true;
        pt.pos = pos;
        pt.vel = {
            rng_.range(-1.0f, 1.0f) * speed,
            rng_.range(0.15f, 1.15f) * speed,
            rng_.range(-1.0f, 1.0f) * speed
        };
        pt.color = color;
        pt.size = size * rng_.range(0.7f, 1.35f);
        pt.maxLife = pt.life = rng_.range(0.22f, 0.55f);
        pt.emissive = emissive;
        pt.gravity = 9.0f;
    }
}

void Game::spawnGibs(const Enemy& e, const Vec3& impulseDir) {
    int count = (e.type == SpawnEnemyType::PitFiend) ? 16 : 7;
    Vec3 baseCol = {0.72f, 0.68f, 0.58f}; // bone
    if (e.type == SpawnEnemyType::StoneBrute) baseCol = {0.38f, 0.34f, 0.34f};
    else if (e.type == SpawnEnemyType::CryptHound) baseCol = {0.42f, 0.14f, 0.14f};
    else if (e.type == SpawnEnemyType::FloatingImp || e.type == SpawnEnemyType::PitFiend) baseCol = {0.52f, 0.12f, 0.14f};

    for (int i = 0; i < count; ++i) {
        Gib& g = gibs_[nextGib_];
        nextGib_ = (nextGib_ + 1) % MAX_GIBS;
        g.active = true;
        g.pos = e.pos + Vec3(rng_.range(-0.3f, 0.3f), rng_.range(0.3f, e.height * 0.85f), rng_.range(-0.3f, 0.3f));
        g.vel = impulseDir * rng_.range(2.5f, 6.0f) +
                Vec3(rng_.range(-3.5f, 3.5f), rng_.range(2.5f, 6.5f), rng_.range(-3.5f, 3.5f));
        g.rot = {rng_.range(0, TWO_PI), rng_.range(0, TWO_PI), rng_.range(0, TWO_PI)};
        g.angVel = {rng_.range(-8, 8), rng_.range(-8, 8), rng_.range(-8, 8)};
        g.isSphere = (i == 0); // skull/head chunk
        float s = (e.type == SpawnEnemyType::PitFiend) ? 0.36f : 0.20f;
        g.scale = g.isSphere ? Vec3(s * 1.15f) : Vec3(s * 1.4f, s * 0.65f, s * 0.7f);
        g.color = (i % 2 == 0) ? baseCol : Vec3(0.48f, 0.06f, 0.07f);
        g.life = 10.0f;
    }
}

void Game::spawnDecal(const Vec3& pos, float radius, const Vec3& color) {
    BloodDecal& d = decals_[nextDecal_];
    nextDecal_ = (nextDecal_ + 1) % MAX_DECALS;
    d.active = true;
    d.pos = pos;
    d.pos.y = dungeon_.getFloorHeightAt(pos.x, pos.z) + 0.02f;
    d.radius = radius;
    d.yaw = rng_.range(0.0f, TWO_PI);
    d.color = color;
}

void Game::updateParticlesAndGibs(float dt) {
    for (auto& pt : particles_) {
        if (!pt.active) continue;
        pt.life -= dt;
        if (pt.life <= 0.0f) { pt.active = false; continue; }
        pt.vel.y -= pt.gravity * dt;
        pt.pos += pt.vel * dt;
    }

    for (auto& g : gibs_) {
        if (!g.active) continue;
        g.life -= dt;
        if (g.life <= 0.0f) { g.active = false; continue; }
        g.vel.y -= 17.0f * dt;
        g.pos += g.vel * dt;
        g.rot += g.angVel * dt;
        float fy = dungeon_.getFloorHeightAt(g.pos.x, g.pos.z) + g.scale.y * 0.5f;
        if (g.pos.y < fy) {
            g.pos.y = fy;
            g.vel.y = -g.vel.y * 0.38f;
            g.vel.x *= 0.65f;
            g.vel.z *= 0.65f;
            g.angVel *= 0.6f;
            if (std::abs(g.vel.y) < 0.3f) {
                g.vel.y = 0.0f;
                g.angVel = {0, 0, 0};
            }
        }
    }
}

int Game::activeEnemyCount() const {
    int n = 0;
    for (const auto& e : enemies_) if (e.active) ++n;
    return n;
}

int Game::sectorsTriggeredCount() const {
    int n = 0;
    for (int s = 0; s < NUM_SECTORS; ++s) if (sectorTriggered_[s]) ++n;
    return n;
}

const Enemy* Game::activeBoss() const {
    for (const auto& e : enemies_) {
        if (e.active && e.type == SpawnEnemyType::PitFiend) return &e;
    }
    return nullptr;
}

void Game::collectDynamicLights(std::vector<PointLight>& outLights) const {
    outLights.clear();

    if (player_.muzzleFlashTimer > 0.0f) {
        Vec3 pos = player_.eyePos() + player_.forward() * 0.8f;
        outLights.push_back({pos, {1.0f, 0.72f, 0.32f}, 11.0f, 2.2f});
    }
    if (explosionFlashTimer_ > 0.0f) {
        outLights.push_back({explosionFlashPos_, {0.85f, 0.45f, 1.0f}, 16.0f, 2.8f * (explosionFlashTimer_ / 0.22f)});
    }

    // Active glowing projectiles
    for (const auto& p : projectiles_) {
        if (!p.active || outLights.size() >= 6) continue;
        if (p.kind == ProjKind::BoneArrow) continue;
        outLights.push_back({p.pos, p.color, 7.5f, 1.4f});
    }

    // Flickering dungeon torches sorted by distance to player (fill up to 16 total)
    struct RankedLight {
        float distSq;
        PointLight light;
    };
    std::vector<RankedLight> ranked;
    ranked.reserve(dungeon_.torchLights().size());
    Vec3 cam = player_.eyePos();

    for (const auto& tl : dungeon_.torchLights()) {
        float d2 = (tl.pos - cam).lengthSq();
        float flicker = 0.88f + 0.12f * std::sin(time_ * 7.3f + tl.phase)
                             + 0.07f * std::sin(time_ * 17.9f + tl.phase * 2.3f);
        ranked.push_back({d2, {tl.pos, tl.color, tl.radius, 1.35f * flicker}});
    }

    std::sort(ranked.begin(), ranked.end(), [](const RankedLight& a, const RankedLight& b) {
        return a.distSq < b.distSq;
    });

    for (const auto& rl : ranked) {
        if (outLights.size() >= 16) break;
        outLights.push_back(rl.light);
    }
}

} // namespace dfps
