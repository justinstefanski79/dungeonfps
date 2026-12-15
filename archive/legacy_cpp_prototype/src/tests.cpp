#include "tests.h"
#include "dungeon.h"
#include "game.h"
#include "platform.h"
#include "renderer.h"
#include "gl_loader.h"

#include <cstdio>
#include <queue>
#include <vector>
#include <cmath>

namespace dfps {

static bool check(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "  [FAIL] %s\n", msg);
        return false;
    }
    return true;
}

static bool testDungeonConnectivity() {
    Dungeon d;
    d.generate();

    int sx, sz;
    d.worldToGrid(d.playerStart(), sx, sz);

    auto bfs = [&](bool ignoreGate, bool ignoreSecret) {
        std::vector<uint8_t> vis(GRID_W * GRID_H, 0);
        std::queue<std::pair<int, int>> q;
        if (d.isCellPassable(sx, sz, ignoreGate, ignoreSecret)) {
            vis[sz * GRID_W + sx] = 1;
            q.push({sx, sz});
        }
        const int dirs[4][2] = {{1,0},{-1,0},{0,1},{0,-1}};
        while (!q.empty()) {
            auto [x, z] = q.front();
            q.pop();
            for (auto& dir : dirs) {
                int nx = x + dir[0], nz = z + dir[1];
                if (!d.inBounds(nx, nz) || vis[nz * GRID_W + nx]) continue;
                if (!d.isCellPassable(nx, nz, ignoreGate, ignoreSecret)) continue;
                if (d.cell(nx, nz).type == CellType::Lava) continue;
                vis[nz * GRID_W + nx] = 1;
                q.push({nx, nz});
            }
        }
        return vis;
    };

    bool ok = true;
    auto visLocked = bfs(false, false);
    int kx, kz, bx, bz;
    d.worldToGrid(d.keyPos(), kx, kz);
    d.worldToGrid(d.bossPos(), bx, bz);

    ok &= check(visLocked[kz * GRID_W + kx] == 1, "Iron Key in Bone Ossuary must be reachable before unlocking gate");
    ok &= check(visLocked[bz * GRID_W + bx] == 0, "Pit Fiend Arena must be sealed behind locked Iron Gate initially");

    auto visAll = bfs(true, true);
    ok &= check(visAll[bz * GRID_W + bx] == 1, "Pit Fiend Arena must be reachable once Iron Gate opens");
    ok &= check(visAll[11 * GRID_W + 1] == 1, "Secret alcove interior must be reachable once secret wall opens");

    bool sectorReached[NUM_SECTORS] = {};
    for (int z = 0; z < GRID_H; ++z) {
        for (int x = 0; x < GRID_W; ++x) {
            if (visAll[z * GRID_W + x]) {
                sectorReached[d.cell(x, z).sectorId] = true;
            }
        }
    }
    for (int s = 0; s < NUM_SECTORS; ++s) {
        if (!sectorReached[s]) {
            std::fprintf(stderr, "  [FAIL] Sector %d was not reachable\n", s);
            ok = false;
        }
    }

    size_t totalVerts = 0;
    for (const auto& sm : d.sectors()) totalVerts += sm.vertices.size();
    ok &= check(totalVerts > 1000, "Extruded dungeon should have substantial geometry");

    if (ok) std::printf("  [PASS] testDungeonConnectivity (verts=%zu, torches=%zu, spawns=%zu)\n",
                        totalVerts, d.torchLights().size(), d.encounterSpawns().size());
    return ok;
}

static bool testCollisionAndStairs() {
    Game g;
    g.init(nullptr);
    g.startPlaying();

    bool ok = true;
    InputState in;
    in.keys[static_cast<int>(Key::A)] = true;
    for (int i = 0; i < 240; ++i) {
        g.update(1.0f / 60.0f, in);
    }
    float minWallX = 4.0f * CELL_SIZE + g.player().radius - 0.05f;
    ok &= check(g.player().pos.x >= minWallX, "Player must not clip through solid west wall");

    g.playerMut().pos = {28.5f * CELL_SIZE, 0.0f, 25.5f * CELL_SIZE};
    g.playerMut().vel = {0, 0, 0};
    g.playerMut().yaw = PI * 0.5f;
    InputState walkFwd;
    walkFwd.keys[static_cast<int>(Key::W)] = true;
    for (int i = 0; i < 180; ++i) {
        g.update(1.0f / 60.0f, walkFwd);
    }
    ok &= check(g.player().pos.y >= 1.55f, "Player must smoothly climb stairs up to Bone Ossuary (y >= 1.55)");

    g.playerMut().pos = g.dungeon().playerStart();
    g.playerMut().pos.y = 2.0f;
    g.playerMut().vel = {0, 0, 0};
    g.playerMut().onGround = false;
    InputState idle;
    for (int i = 0; i < 90; ++i) {
        g.update(1.0f / 60.0f, idle);
    }
    ok &= check(g.player().onGround && std::abs(g.player().pos.y) < 0.05f, "Player must fall under gravity and land on floor");

    if (ok) std::printf("  [PASS] testCollisionAndStairs\n");
    return ok;
}

static bool testWeaponsAndCombat() {
    Game g;
    g.init(nullptr);
    g.startPlaying();

    bool ok = true;
    Vec3 start = g.player().pos;
    g.playerMut().yaw = 0.0f; // facing -Z
    g.playerMut().pitch = 0.0f;

    // 1. Runed Mace cleave test
    ok &= check(g.spawnEnemy(SpawnEnemyType::SkeletonWarrior, start + Vec3(0, 0, -2.2f), 0), "Spawn Skeleton for Mace test");
    float hpBefore = g.enemies()[0].hp;
    g.playerMut().weapon = WeaponType::RunedMace;
    g.fireCurrentWeapon();
    ok &= check(g.enemies()[0].hp < hpBefore, "Runed Mace must damage enemy within cleave arc");

    // 2. Twin-Barrel Shotgun burst kills skeleton & spawns gibs
    int shellsBefore = g.player().ammo[static_cast<int>(WeaponType::TwinShotgun)];
    g.playerMut().weapon = WeaponType::TwinShotgun;
    g.playerMut().fireCooldown = 0.0f;
    g.fireCurrentWeapon();
    ok &= check(g.player().ammo[static_cast<int>(WeaponType::TwinShotgun)] == shellsBefore - 1, "Shotgun must consume 1 shell");
    ok &= check(!g.enemies()[0].active && g.totalKills() >= 1, "Close-range shotgun blast must finish Skeleton");

    int activeGibs = 0;
    for (int i = 0; i < MAX_GIBS; ++i) if (g.gibs()[i].active) ++activeGibs;
    ok &= check(activeGibs > 0, "Killing enemy must spawn physics gibs");

    // 3. Hellfire Crossbow projectile hit test
    ok &= check(g.spawnEnemy(SpawnEnemyType::StoneBrute, start + Vec3(0, 0, -5.0f), 0), "Spawn Brute for Crossbow test");
    float bruteHp = g.enemies()[0].hp;
    g.playerMut().weapon = WeaponType::HellfireCrossbow;
    g.playerMut().fireCooldown = 0.0f;
    g.fireCurrentWeapon();
    InputState idle;
    for (int i = 0; i < 30; ++i) g.update(1.0f / 60.0f, idle);
    ok &= check(g.enemies()[0].hp < bruteHp, "Hellfire Crossbow bolt must hit and damage Brute");

    // 4. Arcane Mortar splash damage test
    float bruteHp2 = g.enemies()[0].hp;
    g.playerMut().weapon = WeaponType::ArcaneMortar;
    g.playerMut().fireCooldown = 0.0f;
    g.playerMut().pitch = -0.15f;
    g.fireCurrentWeapon();
    for (int i = 0; i < 90; ++i) g.update(1.0f / 60.0f, idle);
    ok &= check(!g.enemies()[0].active || g.enemies()[0].hp < bruteHp2 - 40.0f, "Arcane Mortar explosion must deal heavy splash damage");

    if (ok) std::printf("  [PASS] testWeaponsAndCombat (kills=%d, gibs=%d)\n", g.totalKills(), activeGibs);
    return ok;
}

static bool testAIAndEncounters() {
    Game g;
    g.init(nullptr);
    g.startPlaying();

    bool ok = true;
    // Trigger Sector 1 encounter
    g.triggerSectorEncounter(1);
    ok &= check(g.activeEnemyCount() == 5, "Sector 1 (Pillared Nave) should spawn 5 enemies");

    // Verify AI state transitions: place player near an active skeleton and simulate until Telegraph/Attack
    Enemy* first = nullptr;
    for (int i = 0; i < MAX_ENEMIES; ++i) {
        if (g.enemies()[i].active && g.enemies()[i].type == SpawnEnemyType::SkeletonWarrior) {
            first = &g.enemiesMut()[i];
            break;
        }
    }
    ok &= check(first != nullptr, "Should find active SkeletonWarrior in Sector 1");
    if (first) {
        g.playerMut().pos = first->pos + Vec3(0, 0, 1.4f);
        first->attackCooldown = 0.0f;
        bool sawTelegraph = false;
        InputState idle;
        for (int i = 0; i < 90; ++i) {
            g.update(1.0f / 60.0f, idle);
            if (first->state == EnemyAIState::Telegraph || first->state == EnemyAIState::Attack) {
                sawTelegraph = true;
                break;
            }
        }
        ok &= check(sawTelegraph, "Enemy must transition from Chase -> Telegraph/Attack when player is in range");
    }

    // Verify Iron Key pickup and Pit Fiend victory condition
    g.playerMut().pos = g.dungeon().keyPos();
    InputState idle;
    g.update(1.0f / 60.0f, idle);
    ok &= check(g.player().hasIronKey, "Walking onto Iron Key must grant hasIronKey");

    g.triggerSectorEncounter(6);
    const Enemy* bossConst = g.activeBoss();
    ok &= check(bossConst != nullptr, "Triggering Sector 6 must spawn Horned Pit Fiend boss");
    if (bossConst) {
        Enemy* boss = const_cast<Enemy*>(bossConst);
        g.damageEnemy(*boss, boss->maxHp + 50.0f, {0, 0, -1}, 1.0f);
        ok &= check(g.mode() == GameMode::Victory, "Slaying the Pit Fiend must trigger GameMode::Victory");
    }

    if (ok) std::printf("  [PASS] testAIAndEncounters\n");
    return ok;
}

int runSimulationTests() {
    std::printf("Running headless simulation tests (--test)...\n");
    bool ok = true;
    ok &= testDungeonConnectivity();
    ok &= testCollisionAndStairs();
    ok &= testWeaponsAndCombat();
    ok &= testAIAndEncounters();
    if (ok) {
        std::printf("ALL SIMULATION TESTS PASSED.\n");
        return 0;
    }
    std::fprintf(stderr, "SOME SIMULATION TESTS FAILED.\n");
    return 1;
}

int runSmokeTest() {
    std::printf("Running offscreen OpenGL 3.3 smoke test (--smoke)...\n");
    constexpr int W = 640;
    constexpr int H = 360;

    Platform plat;
    if (!plat.init(W, H, "SmokeTest", /*offscreen=*/true)) {
        std::fprintf(stderr, "  [FAIL] Failed to initialize offscreen X11/GLX 3.3 context.\n");
        return 1;
    }

    Game game;
    game.init(nullptr);
    game.startPlaying();
    // Spawn a couple enemies in front of the player so articulated rendering & viewmodels are exercised
    game.spawnEnemy(SpawnEnemyType::SkeletonWarrior, game.player().pos + Vec3(-1.2f, 0, -4.0f), 0);
    game.spawnEnemy(SpawnEnemyType::PitFiend, game.player().pos + Vec3(1.4f, 0, -6.5f), 0);
    game.playerMut().weapon = WeaponType::TwinShotgun;

    Renderer renderer;
    if (!renderer.init(W, H, game.dungeon())) {
        std::fprintf(stderr, "  [FAIL] Renderer::init failed (shader compilation or FBO setup).\n");
        return 1;
    }

    GLuint outFbo = 0, outTex = 0;
    gl.GenFramebuffers(1, &outFbo);
    gl.BindFramebuffer(GL_FRAMEBUFFER, outFbo);
    glGenTextures(1, &outTex);
    glBindTexture(GL_TEXTURE_2D, outTex);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, W, H, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    gl.FramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, outTex, 0);

    GLenum status = gl.CheckFramebufferStatus(GL_FRAMEBUFFER);
    if (status != GL_FRAMEBUFFER_COMPLETE) {
        std::fprintf(stderr, "  [FAIL] Offscreen smoke FBO incomplete: 0x%x\n", status);
        return 1;
    }

    InputState in;
    in.keys[static_cast<int>(Key::W)] = true;
    for (int f = 0; f < 5; ++f) {
        game.update(1.0f / 60.0f, in);
        renderer.renderFrame(game, outFbo);
    }

    GLenum err = glGetError();
    if (err != GL_NO_ERROR) {
        std::fprintf(stderr, "  [FAIL] OpenGL error during smoke render: 0x%x\n", err);
        return 1;
    }

    std::vector<uint8_t> pixels(W * H * 4);
    gl.BindFramebuffer(GL_FRAMEBUFFER, outFbo);
    glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
    gl.BindFramebuffer(GL_FRAMEBUFFER, 0);

    double sumLum = 0.0;
    double sumLumSq = 0.0;
    int nonBlack = 0;
    for (int i = 0; i < W * H; ++i) {
        double r = pixels[i * 4 + 0];
        double g = pixels[i * 4 + 1];
        double b = pixels[i * 4 + 2];
        double lum = 0.299 * r + 0.587 * g + 0.114 * b;
        sumLum += lum;
        sumLumSq += lum * lum;
        if (lum > 4.0) ++nonBlack;
    }
    double mean = sumLum / (W * H);
    double var = (sumLumSq / (W * H)) - mean * mean;

    glDeleteTextures(1, &outTex);
    gl.DeleteFramebuffers(1, &outFbo);
    renderer.shutdown();
    plat.shutdown();

    bool ok = (nonBlack > (W * H) / 10) && (mean > 4.0) && (var > 10.0);
    std::printf("  [%s] Smoke render stats: meanLum=%.2f, variance=%.2f, nonBlack=%d/%d\n",
                ok ? "PASS" : "FAIL", mean, var, nonBlack, W * H);
    return ok ? 0 : 1;
}

} // namespace dfps
