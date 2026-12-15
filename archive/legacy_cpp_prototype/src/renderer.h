#pragma once

#include "math.h"
#include "gl_loader.h"
#include "game.h"
#include <vector>
#include <string>

namespace dfps {

enum class PrimType : uint8_t {
    Box = 0,
    Cylinder,
    Pyramid,
    Icosphere,
    Quad,
    Capsule,
    Cone,
    CurvedHorn,
    Skull,
    FlutedColumn,
    BeveledBox,
    Torus,
    Blade,
    Count
};

enum InstMat : int {
    MAT_INST_STONE  = 0,
    MAT_INST_BONE   = 1,
    MAT_INST_FLESH  = 2,
    MAT_INST_METAL  = 3,
    MAT_INST_WOOD   = 4,
    MAT_INST_ENERGY = 5
};

struct InstanceData {
    Mat4 model;
    Vec4 color;       // rgb = color, a = emissive
    float flash = 0.0f;
    float matId = 0.0f;
};

struct SpriteInstance {
    Vec4 posSize;     // xyz = center, w = size
    Vec4 colorAlpha;  // rgb = color, a = alpha / intensity
    Vec4 params;      // x = type (0=ember,1=smoke,2=flame,3=blood,4=starburst), y = ageFrac, z = rot, w = aspect
};

struct HudVertex {
    float x, y;
    float r, g, b, a;
};

class Renderer {
public:
    Renderer() = default;
    ~Renderer();

    bool init(int width, int height, const Dungeon& dungeon);
    void shutdown();
    void resize(int width, int height);

    void renderFrame(const Game& game, GLuint targetFbo = 0);

    bool enableShadows = true;

private:
    struct SectorGL {
        GLuint vao = 0;
        GLuint vbo = 0;
        GLsizei count = 0;
        AABB bounds;
    };

    struct PrimGL {
        GLuint vao = 0;
        GLuint vbo = 0;
        GLuint instVbo = 0;
        GLsizei vertCount = 0;
        GLsizei instCapacity = 0;
    };

    GLuint compileShader(GLenum type, const char* src, const char* label);
    GLuint linkProgram(const char* vs, const char* fs, const char* label);
    void createNoiseTexture();
    void createPrimitives();
    void createSpriteMesh();
    void uploadDungeon(const Dungeon& dungeon);
    void createSceneFbo(int width, int height);
    void createShadowFbo();

    void drawInstanced(PrimType prim, const std::vector<InstanceData>& instances,
                       GLuint prog, bool shadowOnly = false);
    void drawSprites(const std::vector<SpriteInstance>& sprites, bool additive);
    void appendEnemyInstances(const Enemy& e, float time);
    void appendViewmodelInstances(const PlayerState& pl, float time);

    // 2D Vector HUD helpers
    void hudClear();
    void hudQuad(float x, float y, float w, float h, const Vec4& col);
    void hudLine(float x0, float y0, float x1, float y1, float thickness, const Vec4& col);
    void hudText(float x, float y, float scale, const std::string& text, const Vec4& col);
    void hudFlush(int width, int height);
    void buildHud(const Game& game, int width, int height);

    int width_ = 1280;
    int height_ = 720;

    GLuint progWorld_ = 0;
    GLuint progInstanced_ = 0;
    GLuint progSprite_ = 0;
    GLuint progDecal_ = 0;
    GLuint progShadowWorld_ = 0;
    GLuint progShadowInst_ = 0;
    GLuint progPost_ = 0;
    GLuint progHud_ = 0;

    GLuint noiseTex_ = 0;
    GLuint postVao_ = 0;

    GLuint sceneFbo_ = 0;
    GLuint sceneColorTex_ = 0;
    GLuint sceneDepthRbo_ = 0;

    GLuint shadowFbo_ = 0;
    GLuint shadowDepthTex_ = 0;
    static constexpr int SHADOW_RES = 1024;

    GLuint spriteVao_ = 0;
    GLuint spriteVbo_ = 0;
    GLuint spriteInstVbo_ = 0;
    GLsizei spriteInstCapacity_ = 0;

    GLuint hudVao_ = 0;
    GLuint hudVbo_ = 0;
    std::vector<HudVertex> hudVerts_;

    std::vector<SectorGL> sectorMeshes_;
    PrimGL prims_[static_cast<int>(PrimType::Count)];

    // Reusable per-frame instance buckets
    std::vector<InstanceData> buckets_[static_cast<int>(PrimType::Count)];
    std::vector<InstanceData> decalBucket_;
    std::vector<InstanceData> vmBuckets_[static_cast<int>(PrimType::Count)];
    std::vector<SpriteInstance> spriteAlpha_;
    std::vector<SpriteInstance> spriteAdditive_;
    std::vector<SpriteInstance> vmSprites_;
};

} // namespace dfps
