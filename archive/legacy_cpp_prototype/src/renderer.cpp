#include "renderer.h"
#include "shaders.h"
#include <cstdio>
#include <cmath>
#include <cctype>
#include <algorithm>
#include <cstring>

namespace dfps {

struct PrimVertex {
    Vec3 pos;
    Vec3 normal;
};

struct SpriteVertex {
    float x, y;
    float u, v;
};

static void appendBox(std::vector<PrimVertex>& out) {
    const float h = 0.5f;
    struct Face { Vec3 n; Vec3 v[4]; };
    Face faces[6] = {
        {{ 0, 0, 1}, {{-h,-h, h}, { h,-h, h}, { h, h, h}, {-h, h, h}}},
        {{ 0, 0,-1}, {{ h,-h,-h}, {-h,-h,-h}, {-h, h,-h}, { h, h,-h}}},
        {{ 1, 0, 0}, {{ h,-h, h}, { h,-h,-h}, { h, h,-h}, { h, h, h}}},
        {{-1, 0, 0}, {{-h,-h,-h}, {-h,-h, h}, {-h, h, h}, {-h, h,-h}}},
        {{ 0, 1, 0}, {{-h, h, h}, { h, h, h}, { h, h,-h}, {-h, h,-h}}},
        {{ 0,-1, 0}, {{-h,-h,-h}, { h,-h,-h}, { h,-h, h}, {-h,-h, h}}},
    };
    for (const auto& f : faces) {
        out.push_back({f.v[0], f.n}); out.push_back({f.v[1], f.n}); out.push_back({f.v[2], f.n});
        out.push_back({f.v[0], f.n}); out.push_back({f.v[2], f.n}); out.push_back({f.v[3], f.n});
    }
}

static void appendCylinder(std::vector<PrimVertex>& out, int segs = 14) {
    const float r = 0.5f, h = 0.5f;
    for (int i = 0; i < segs; ++i) {
        float a0 = TWO_PI * i / segs;
        float a1 = TWO_PI * (i + 1) / segs;
        float c0 = std::cos(a0), s0 = std::sin(a0);
        float c1 = std::cos(a1), s1 = std::sin(a1);
        Vec3 n0(c0, 0, s0), n1(c1, 0, s1);
        Vec3 b0(c0 * r, -h, s0 * r), b1(c1 * r, -h, s1 * r);
        Vec3 t0(c0 * r,  h, s0 * r), t1(c1 * r,  h, s1 * r);
        out.push_back({b0, n0}); out.push_back({b1, n1}); out.push_back({t1, n1});
        out.push_back({b0, n0}); out.push_back({t1, n1}); out.push_back({t0, n0});
        out.push_back({{0, h, 0}, {0, 1, 0}}); out.push_back({t0, {0, 1, 0}}); out.push_back({t1, {0, 1, 0}});
        out.push_back({{0,-h, 0}, {0,-1, 0}}); out.push_back({b1, {0,-1, 0}}); out.push_back({b0, {0,-1, 0}});
    }
}

static void appendPyramid(std::vector<PrimVertex>& out) {
    Vec3 apex(0, 0.5f, 0);
    Vec3 v[4] = {{-0.5f,-0.5f, 0.5f}, {0.5f,-0.5f, 0.5f}, {0.5f,-0.5f,-0.5f}, {-0.5f,-0.5f,-0.5f}};
    for (int i = 0; i < 4; ++i) {
        Vec3 a = v[i], b = v[(i + 1) % 4];
        Vec3 n = cross(b - a, apex - a).normalized();
        out.push_back({a, n}); out.push_back({b, n}); out.push_back({apex, n});
    }
    out.push_back({v[0], {0,-1,0}}); out.push_back({v[2], {0,-1,0}}); out.push_back({v[1], {0,-1,0}});
    out.push_back({v[0], {0,-1,0}}); out.push_back({v[3], {0,-1,0}}); out.push_back({v[2], {0,-1,0}});
}

static void appendSphere(std::vector<PrimVertex>& out, int stacks = 10, int slices = 16) {
    const float r = 0.5f;
    for (int i = 0; i < stacks; ++i) {
        float phi0 = PI * (-0.5f + static_cast<float>(i) / stacks);
        float phi1 = PI * (-0.5f + static_cast<float>(i + 1) / stacks);
        for (int j = 0; j < slices; ++j) {
            float th0 = TWO_PI * static_cast<float>(j) / slices;
            float th1 = TWO_PI * static_cast<float>(j + 1) / slices;
            auto pt = [&](float phi, float th) {
                Vec3 n(std::cos(phi) * std::cos(th), std::sin(phi), std::cos(phi) * std::sin(th));
                return PrimVertex{n * r, n};
            };
            PrimVertex a = pt(phi0, th0), b = pt(phi0, th1);
            PrimVertex c = pt(phi1, th1), d = pt(phi1, th0);
            out.push_back(a); out.push_back(b); out.push_back(c);
            out.push_back(a); out.push_back(c); out.push_back(d);
        }
    }
}

static void appendQuad(std::vector<PrimVertex>& out) {
    const float h = 0.5f;
    Vec3 n(0, 1, 0);
    out.push_back({{-h, 0,  h}, n}); out.push_back({{ h, 0,  h}, n}); out.push_back({{ h, 0, -h}, n});
    out.push_back({{-h, 0,  h}, n}); out.push_back({{ h, 0, -h}, n}); out.push_back({{-h, 0, -h}, n});
}

// Smooth unit capsule: diameter 1.0, total height 1.0 (-0.5..+0.5)
static void appendCapsule(std::vector<PrimVertex>& out, int segs = 12, int capStacks = 4) {
    const float r = 0.5f;
    const float bodyHalf = 0.25f;
    const float capH = 0.25f;

    // Cylinder middle
    for (int i = 0; i < segs; ++i) {
        float a0 = TWO_PI * i / segs;
        float a1 = TWO_PI * (i + 1) / segs;
        float c0 = std::cos(a0), s0 = std::sin(a0);
        float c1 = std::cos(a1), s1 = std::sin(a1);
        Vec3 n0(c0, 0, s0), n1(c1, 0, s1);
        Vec3 b0(c0 * r, -bodyHalf, s0 * r), b1(c1 * r, -bodyHalf, s1 * r);
        Vec3 t0(c0 * r,  bodyHalf, s0 * r), t1(c1 * r,  bodyHalf, s1 * r);
        out.push_back({b0, n0}); out.push_back({b1, n1}); out.push_back({t1, n1});
        out.push_back({b0, n0}); out.push_back({t1, n1}); out.push_back({t0, n0});
    }
    // Top & bottom rounded endcaps
    auto emitCap = [&](float signY) {
        for (int i = 0; i < capStacks; ++i) {
            float p0 = (PI * 0.5f) * static_cast<float>(i) / capStacks;
            float p1 = (PI * 0.5f) * static_cast<float>(i + 1) / capStacks;
            for (int j = 0; j < segs; ++j) {
                float th0 = TWO_PI * static_cast<float>(j) / segs;
                float th1 = TWO_PI * static_cast<float>(j + 1) / segs;
                auto pt = [&](float phi, float th) {
                    float cp = std::cos(phi), sp = std::sin(phi);
                    Vec3 pos(cp * std::cos(th) * r, signY * (bodyHalf + sp * capH), cp * std::sin(th) * r);
                    Vec3 n(cp * std::cos(th) / r, signY * sp / capH, cp * std::sin(th) / r);
                    return PrimVertex{pos, n.normalized()};
                };
                PrimVertex a = pt(p0, th0), b = pt(p0, th1);
                PrimVertex c = pt(p1, th1), d = pt(p1, th0);
                if (signY > 0.0f) {
                    out.push_back(a); out.push_back(b); out.push_back(c);
                    out.push_back(a); out.push_back(c); out.push_back(d);
                } else {
                    out.push_back(a); out.push_back(c); out.push_back(b);
                    out.push_back(a); out.push_back(d); out.push_back(c);
                }
            }
        }
    };
    emitCap(1.0f);
    emitCap(-1.0f);
}

static void appendCone(std::vector<PrimVertex>& out, int segs = 12) {
    const float r = 0.5f;
    Vec3 apex(0, 0.5f, 0);
    for (int i = 0; i < segs; ++i) {
        float a0 = TWO_PI * i / segs;
        float a1 = TWO_PI * (i + 1) / segs;
        float c0 = std::cos(a0), s0 = std::sin(a0);
        float c1 = std::cos(a1), s1 = std::sin(a1);
        Vec3 b0(c0 * r, -0.5f, s0 * r);
        Vec3 b1(c1 * r, -0.5f, s1 * r);
        Vec3 n0 = Vec3(c0, 0.5f, s0).normalized();
        Vec3 n1 = Vec3(c1, 0.5f, s1).normalized();
        Vec3 nTop = Vec3((c0 + c1) * 0.5f, 0.5f, (s0 + s1) * 0.5f).normalized();
        out.push_back({b0, n0}); out.push_back({b1, n1}); out.push_back({apex, nTop});
        out.push_back({{0, -0.5f, 0}, {0, -1, 0}});
        out.push_back({b1, {0, -1, 0}});
        out.push_back({b0, {0, -1, 0}});
    }
}

// Tapered curved demon horn / fang (curves upward + outward + slightly back)
static void appendCurvedHorn(std::vector<PrimVertex>& out, int segs = 10, int rings = 9) {
    auto spine = [](float t) -> Vec3 {
        float x = 0.34f * std::sin(t * PI * 0.72f);
        float y = -0.5f + t * 0.98f;
        float z = -0.22f * t * t;
        return {x, y, z};
    };
    auto radiusAt = [](float t) -> float {
        return std::max(0.015f, 0.44f * std::pow(1.0f - t, 0.85f));
    };

    for (int r = 0; r < rings; ++r) {
        float t0 = static_cast<float>(r) / rings;
        float t1 = static_cast<float>(r + 1) / rings;
        Vec3 p0 = spine(t0), p1 = spine(t1);
        Vec3 tan0 = (spine(std::min(1.0f, t0 + 0.02f)) - spine(std::max(0.0f, t0 - 0.02f))).normalized();
        Vec3 tan1 = (spine(std::min(1.0f, t1 + 0.02f)) - spine(std::max(0.0f, t1 - 0.02f))).normalized();
        Vec3 ref(0, 0, 1);
        Vec3 u0 = cross(tan0, ref).normalized(), v0 = cross(u0, tan0).normalized();
        Vec3 u1 = cross(tan1, ref).normalized(), v1 = cross(u1, tan1).normalized();
        float r0 = radiusAt(t0), r1 = radiusAt(t1);

        for (int s = 0; s < segs; ++s) {
            float a0 = TWO_PI * s / segs;
            float a1 = TWO_PI * (s + 1) / segs;
            float ca0 = std::cos(a0), sa0 = std::sin(a0);
            float ca1 = std::cos(a1), sa1 = std::sin(a1);

            Vec3 n00 = (u0 * ca0 + v0 * sa0).normalized();
            Vec3 n01 = (u0 * ca1 + v0 * sa1).normalized();
            Vec3 n10 = (u1 * ca0 + v1 * sa0).normalized();
            Vec3 n11 = (u1 * ca1 + v1 * sa1).normalized();

            Vec3 v00 = p0 + n00 * r0;
            Vec3 v01 = p0 + n01 * r0;
            Vec3 v10 = p1 + n10 * r1;
            Vec3 v11 = p1 + n11 * r1;

            out.push_back({v00, n00}); out.push_back({v01, n01}); out.push_back({v11, n11});
            out.push_back({v00, n00}); out.push_back({v11, n11}); out.push_back({v10, n10});
        }
    }
}

// Anatomically sculpted cranium with brow ridge, eye sockets, cheekbones, and narrower jaw
static void appendSkull(std::vector<PrimVertex>& out, int stacks = 12, int slices = 16) {
    auto evalSkull = [](float phi, float th) -> Vec3 {
        float cp = std::cos(phi), sp = std::sin(phi);
        float x = cp * std::sin(th);
        float y = sp;
        float z = cp * std::cos(th); // +Z is face forward

        // Base cranium proportions
        float rx = 0.44f;
        float ry = 0.50f;
        float rz = 0.48f;

        // Taper lower jaw & chin
        if (y < -0.10f) {
            float jawT = clampf((-y - 0.10f) / 0.85f, 0.0f, 1.0f);
            rx *= (1.0f - 0.36f * jawT);
            rz *= (1.0f - 0.18f * jawT);
            if (z > 0.0f) rz += 0.06f * (1.0f - jawT) * z;
        }
        // Pronounced brow ridge
        if (z > 0.25f) {
            float brow = std::exp(-std::pow((y - 0.18f) * 5.2f, 2.0f)) * smoothstep(0.25f, 0.75f, z);
            rz += 0.07f * brow;
            // Recessed eye sockets
            float eyeY = std::exp(-std::pow((y - 0.02f) * 7.5f, 2.0f));
            float eyeX = std::exp(-std::pow((std::abs(x) - 0.34f) * 6.5f, 2.0f));
            rz -= 0.13f * eyeY * eyeX * smoothstep(0.35f, 0.8f, z);
            // Cheekbones
            float cheekY = std::exp(-std::pow((y + 0.12f) * 6.0f, 2.0f));
            float cheekX = std::exp(-std::pow((std::abs(x) - 0.52f) * 5.0f, 2.0f));
            rx += 0.07f * cheekY * cheekX;
            rz += 0.04f * cheekY * cheekX;
        }
        return {x * rx, y * ry, z * rz};
    };

    auto evalNormal = [&](float phi, float th) -> Vec3 {
        float eps = 0.02f;
        Vec3 p = evalSkull(phi, th);
        Vec3 dp = evalSkull(clampf(phi + eps, -PI * 0.499f, PI * 0.499f), th) - p;
        Vec3 dt = evalSkull(phi, th + eps) - p;
        Vec3 n = cross(dt, dp);
        if (n.lengthSq() < 1e-8f) return {0.0f, phi > 0.0f ? 1.0f : -1.0f, 0.0f};
        return n.normalized();
    };

    for (int i = 0; i < stacks; ++i) {
        float phi0 = PI * (-0.5f + static_cast<float>(i) / stacks);
        float phi1 = PI * (-0.5f + static_cast<float>(i + 1) / stacks);
        for (int j = 0; j < slices; ++j) {
            float th0 = TWO_PI * static_cast<float>(j) / slices;
            float th1 = TWO_PI * static_cast<float>(j + 1) / slices;
            PrimVertex a{evalSkull(phi0, th0), evalNormal(phi0, th0)};
            PrimVertex b{evalSkull(phi0, th1), evalNormal(phi0, th1)};
            PrimVertex c{evalSkull(phi1, th1), evalNormal(phi1, th1)};
            PrimVertex d{evalSkull(phi1, th0), evalNormal(phi1, th0)};
            out.push_back(a); out.push_back(c); out.push_back(b);
            out.push_back(a); out.push_back(d); out.push_back(c);
        }
    }
}

// Carved Gothic fluted stone column shaft
static void appendFlutedColumn(std::vector<PrimVertex>& out, int flutes = 12) {
    int segs = flutes * 3;
    auto colPt = [&](float a, float y) -> PrimVertex {
        float r = 0.46f + 0.04f * std::cos(flutes * a);
        float dr = -0.04f * flutes * std::sin(flutes * a);
        float c = std::cos(a), s = std::sin(a);
        Vec3 pos(c * r, y, s * r);
        // Outward normal accounting for flute slope
        Vec3 tang(-s * r + c * dr, 0.0f, c * r + s * dr);
        Vec3 n = cross(Vec3(0, 1, 0), tang).normalized();
        return {pos, n};
    };
    for (int i = 0; i < segs; ++i) {
        float a0 = TWO_PI * i / segs;
        float a1 = TWO_PI * (i + 1) / segs;
        PrimVertex b0 = colPt(a0, -0.5f), b1 = colPt(a1, -0.5f);
        PrimVertex t0 = colPt(a0,  0.5f), t1 = colPt(a1,  0.5f);
        out.push_back(b0); out.push_back(b1); out.push_back(t1);
        out.push_back(b0); out.push_back(t1); out.push_back(t0);
    }
}

// Chamfered / beveled box with smooth rounded edges (eliminates harsh Minecraft corners)
static void appendBeveledBox(std::vector<PrimVertex>& out, float bevel = 0.12f) {
    const int stacks = 8;
    const int slices = 16;
    const float inner = 0.5f - bevel;
    auto evalBevel = [&](float phi, float th) -> PrimVertex {
        float cp = std::cos(phi), sp = std::sin(phi);
        Vec3 d(cp * std::cos(th), sp, cp * std::sin(th));
        // Project onto cube surface then pull inward by bevel and round with normal
        float m = std::max({std::abs(d.x), std::abs(d.y), std::abs(d.z), 1e-4f});
        Vec3 cPos = d * (0.5f / m);
        Vec3 clamped(clampf(cPos.x, -inner, inner),
                     clampf(cPos.y, -inner, inner),
                     clampf(cPos.z, -inner, inner));
        Vec3 off = cPos - clamped;
        Vec3 n = (off.lengthSq() > 1e-6f) ? off.normalized() : d.normalized();
        Vec3 pos = clamped + n * bevel;
        return {pos, n};
    };
    for (int i = 0; i < stacks; ++i) {
        float phi0 = PI * (-0.5f + static_cast<float>(i) / stacks);
        float phi1 = PI * (-0.5f + static_cast<float>(i + 1) / stacks);
        for (int j = 0; j < slices; ++j) {
            float th0 = TWO_PI * static_cast<float>(j) / slices;
            float th1 = TWO_PI * static_cast<float>(j + 1) / slices;
            PrimVertex a = evalBevel(phi0, th0), b = evalBevel(phi0, th1);
            PrimVertex c = evalBevel(phi1, th1), d = evalBevel(phi1, th0);
            out.push_back(a); out.push_back(b); out.push_back(c);
            out.push_back(a); out.push_back(c); out.push_back(d);
        }
    }
}

static void appendTorus(std::vector<PrimVertex>& out, int majorSegs = 16, int minorSegs = 8) {
    const float R = 0.36f;
    const float r = 0.14f;
    for (int i = 0; i < majorSegs; ++i) {
        float u0 = TWO_PI * i / majorSegs;
        float u1 = TWO_PI * (i + 1) / majorSegs;
        for (int j = 0; j < minorSegs; ++j) {
            float v0 = TWO_PI * j / minorSegs;
            float v1 = TWO_PI * (j + 1) / minorSegs;
            auto pt = [&](float u, float v) -> PrimVertex {
                float cu = std::cos(u), su = std::sin(u);
                float cv = std::cos(v), sv = std::sin(v);
                Vec3 n(cu * cv, sv, su * cv);
                Vec3 pos((R + r * cv) * cu, r * sv, (R + r * cv) * su);
                return {pos, n.normalized()};
            };
            PrimVertex a = pt(u0, v0), b = pt(u1, v0), c = pt(u1, v1), d = pt(u0, v1);
            out.push_back(a); out.push_back(b); out.push_back(c);
            out.push_back(a); out.push_back(c); out.push_back(d);
        }
    }
}

// Tapered double-edged weapon blade / wing rib
static void appendBlade(std::vector<PrimVertex>& out) {
    Vec3 tip(0.0f, 0.50f, 0.0f);
    Vec3 base(0.0f, -0.50f, 0.0f);
    Vec3 mF(0.0f, -0.18f,  0.14f);
    Vec3 mB(0.0f, -0.18f, -0.14f);
    Vec3 mL(-0.48f, -0.22f, 0.0f);
    Vec3 mR( 0.48f, -0.22f, 0.0f);
    auto tri = [&](const Vec3& a, const Vec3& b, const Vec3& c) {
        Vec3 n = cross(b - a, c - a).normalized();
        out.push_back({a, n}); out.push_back({b, n}); out.push_back({c, n});
    };
    // Upper tapered blade faces
    tri(mL, mF, tip);
    tri(mF, mR, tip);
    tri(mR, mB, tip);
    tri(mB, mL, tip);
    // Lower tang taper
    tri(mF, mL, base);
    tri(mR, mF, base);
    tri(mB, mR, base);
    tri(mL, mB, base);
}

Renderer::~Renderer() {
    shutdown();
}

GLuint Renderer::compileShader(GLenum type, const char* src, const char* label) {
    GLuint s = gl.CreateShader(type);
    gl.ShaderSource(s, 1, &src, nullptr);
    gl.CompileShader(s);
    GLint ok = 0;
    gl.GetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[1024];
        gl.GetShaderInfoLog(s, sizeof(log), nullptr, log);
        std::fprintf(stderr, "Shader compile error (%s):\n%s\n", label, log);
        gl.DeleteShader(s);
        return 0;
    }
    return s;
}

GLuint Renderer::linkProgram(const char* vs, const char* fs, const char* label) {
    GLuint v = compileShader(GL_VERTEX_SHADER, vs, label);
    GLuint f = compileShader(GL_FRAGMENT_SHADER, fs, label);
    if (!v || !f) {
        if (v) gl.DeleteShader(v);
        if (f) gl.DeleteShader(f);
        return 0;
    }
    GLuint p = gl.CreateProgram();
    gl.AttachShader(p, v);
    gl.AttachShader(p, f);
    gl.LinkProgram(p);
    gl.DeleteShader(v);
    gl.DeleteShader(f);
    GLint ok = 0;
    gl.GetProgramiv(p, GL_LINK_STATUS, &ok);
    if (!ok) {
        char log[1024];
        gl.GetProgramInfoLog(p, sizeof(log), nullptr, log);
        std::fprintf(stderr, "Program link error (%s):\n%s\n", label, log);
        gl.DeleteProgram(p);
        return 0;
    }
    return p;
}

static float hash2D(int x, int y, int period) {
    x = ((x % period) + period) % period;
    y = ((y % period) + period) % period;
    uint32_t h = static_cast<uint32_t>(x * 374761393u + y * 668265263u);
    h = (h ^ (h >> 13)) * 1274126177u;
    return static_cast<float>((h ^ (h >> 16)) & 0xFFFFu) / 65535.0f;
}

static float valueNoiseTile(float u, float v, int period) {
    float x = u * period;
    float y = v * period;
    int ix = static_cast<int>(std::floor(x));
    int iy = static_cast<int>(std::floor(y));
    float fx = x - ix;
    float fy = y - iy;
    fx = fx * fx * (3.0f - 2.0f * fx);
    fy = fy * fy * (3.0f - 2.0f * fy);
    float a = hash2D(ix, iy, period);
    float b = hash2D(ix + 1, iy, period);
    float c = hash2D(ix, iy + 1, period);
    float d = hash2D(ix + 1, iy + 1, period);
    return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy);
}

void Renderer::createNoiseTexture() {
    constexpr int N = 128;
    std::vector<uint8_t> pixels(N * N * 4);
    for (int y = 0; y < N; ++y) {
        for (int x = 0; x < N; ++x) {
            float u = static_cast<float>(x) / N;
            float v = static_cast<float>(y) / N;
            float r = valueNoiseTile(u, v, 8);
            float g = valueNoiseTile(u, v, 8) * 0.5f +
                      valueNoiseTile(u, v, 16) * 0.3f +
                      valueNoiseTile(u, v, 32) * 0.2f;
            float minD = 10.0f;
            int cells = 8;
            float cx = u * cells, cy = v * cells;
            int ix = static_cast<int>(std::floor(cx));
            int iy = static_cast<int>(std::floor(cy));
            for (int dy = -1; dy <= 1; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    float px = ix + dx + hash2D(ix + dx, iy + dy, cells);
                    float py = iy + dy + hash2D(ix + dx + 37, iy + dy + 91, cells);
                    float d = std::sqrt((cx - px) * (cx - px) + (cy - py) * (cy - py));
                    if (d < minD) minD = d;
                }
            }
            float b = clampf(1.0f - minD, 0.0f, 1.0f);
            float a = valueNoiseTile(u, v, 64);

            int idx = (y * N + x) * 4;
            pixels[idx + 0] = static_cast<uint8_t>(clampf(r, 0.0f, 1.0f) * 255.0f);
            pixels[idx + 1] = static_cast<uint8_t>(clampf(g, 0.0f, 1.0f) * 255.0f);
            pixels[idx + 2] = static_cast<uint8_t>(clampf(b, 0.0f, 1.0f) * 255.0f);
            pixels[idx + 3] = static_cast<uint8_t>(clampf(a, 0.0f, 1.0f) * 255.0f);
        }
    }

    glGenTextures(1, &noiseTex_);
    glBindTexture(GL_TEXTURE_2D, noiseTex_);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, N, N, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    gl.GenerateMipmap(GL_TEXTURE_2D);
}

void Renderer::createPrimitives() {
    std::vector<PrimVertex> verts[static_cast<int>(PrimType::Count)];
    appendBox(verts[static_cast<int>(PrimType::Box)]);
    appendCylinder(verts[static_cast<int>(PrimType::Cylinder)], 14);
    appendPyramid(verts[static_cast<int>(PrimType::Pyramid)]);
    appendSphere(verts[static_cast<int>(PrimType::Icosphere)], 10, 16);
    appendQuad(verts[static_cast<int>(PrimType::Quad)]);
    appendCapsule(verts[static_cast<int>(PrimType::Capsule)], 12, 4);
    appendCone(verts[static_cast<int>(PrimType::Cone)], 12);
    appendCurvedHorn(verts[static_cast<int>(PrimType::CurvedHorn)], 10, 9);
    appendSkull(verts[static_cast<int>(PrimType::Skull)], 12, 16);
    appendFlutedColumn(verts[static_cast<int>(PrimType::FlutedColumn)], 12);
    appendBeveledBox(verts[static_cast<int>(PrimType::BeveledBox)], 0.12f);
    appendTorus(verts[static_cast<int>(PrimType::Torus)], 16, 8);
    appendBlade(verts[static_cast<int>(PrimType::Blade)]);

    for (int i = 0; i < static_cast<int>(PrimType::Count); ++i) {
        PrimGL& p = prims_[i];
        p.vertCount = static_cast<GLsizei>(verts[i].size());
        p.instCapacity = 256;

        gl.GenVertexArrays(1, &p.vao);
        gl.BindVertexArray(p.vao);

        gl.GenBuffers(1, &p.vbo);
        gl.BindBuffer(GL_ARRAY_BUFFER, p.vbo);
        gl.BufferData(GL_ARRAY_BUFFER, verts[i].size() * sizeof(PrimVertex), verts[i].data(), GL_STATIC_DRAW);

        gl.EnableVertexAttribArray(0);
        gl.VertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(PrimVertex), reinterpret_cast<void*>(0));
        gl.EnableVertexAttribArray(1);
        gl.VertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, sizeof(PrimVertex), reinterpret_cast<void*>(sizeof(Vec3)));

        gl.GenBuffers(1, &p.instVbo);
        gl.BindBuffer(GL_ARRAY_BUFFER, p.instVbo);
        gl.BufferData(GL_ARRAY_BUFFER, p.instCapacity * sizeof(InstanceData), nullptr, GL_DYNAMIC_DRAW);

        for (int col = 0; col < 4; ++col) {
            gl.EnableVertexAttribArray(2 + col);
            gl.VertexAttribPointer(2 + col, 4, GL_FLOAT, GL_FALSE, sizeof(InstanceData),
                                   reinterpret_cast<void*>(col * 4 * sizeof(float)));
            gl.VertexAttribDivisor(2 + col, 1);
        }
        gl.EnableVertexAttribArray(6);
        gl.VertexAttribPointer(6, 4, GL_FLOAT, GL_FALSE, sizeof(InstanceData),
                               reinterpret_cast<void*>(sizeof(Mat4)));
        gl.VertexAttribDivisor(6, 1);

        gl.EnableVertexAttribArray(7);
        gl.VertexAttribPointer(7, 2, GL_FLOAT, GL_FALSE, sizeof(InstanceData),
                               reinterpret_cast<void*>(sizeof(Mat4) + sizeof(Vec4)));
        gl.VertexAttribDivisor(7, 1);
    }
    gl.BindVertexArray(0);
}

void Renderer::createSpriteMesh() {
    static const SpriteVertex quad[6] = {
        {-0.5f, -0.5f, 0.0f, 0.0f},
        { 0.5f, -0.5f, 1.0f, 0.0f},
        { 0.5f,  0.5f, 1.0f, 1.0f},
        {-0.5f, -0.5f, 0.0f, 0.0f},
        { 0.5f,  0.5f, 1.0f, 1.0f},
        {-0.5f,  0.5f, 0.0f, 1.0f}
    };
    spriteInstCapacity_ = 512;

    gl.GenVertexArrays(1, &spriteVao_);
    gl.BindVertexArray(spriteVao_);

    gl.GenBuffers(1, &spriteVbo_);
    gl.BindBuffer(GL_ARRAY_BUFFER, spriteVbo_);
    gl.BufferData(GL_ARRAY_BUFFER, sizeof(quad), quad, GL_STATIC_DRAW);

    gl.EnableVertexAttribArray(0);
    gl.VertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(SpriteVertex), reinterpret_cast<void*>(0));
    gl.EnableVertexAttribArray(1);
    gl.VertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(SpriteVertex), reinterpret_cast<void*>(8));

    gl.GenBuffers(1, &spriteInstVbo_);
    gl.BindBuffer(GL_ARRAY_BUFFER, spriteInstVbo_);
    gl.BufferData(GL_ARRAY_BUFFER, spriteInstCapacity_ * sizeof(SpriteInstance), nullptr, GL_DYNAMIC_DRAW);

    gl.EnableVertexAttribArray(2);
    gl.VertexAttribPointer(2, 4, GL_FLOAT, GL_FALSE, sizeof(SpriteInstance), reinterpret_cast<void*>(0));
    gl.VertexAttribDivisor(2, 1);
    gl.EnableVertexAttribArray(3);
    gl.VertexAttribPointer(3, 4, GL_FLOAT, GL_FALSE, sizeof(SpriteInstance), reinterpret_cast<void*>(16));
    gl.VertexAttribDivisor(3, 1);
    gl.EnableVertexAttribArray(4);
    gl.VertexAttribPointer(4, 4, GL_FLOAT, GL_FALSE, sizeof(SpriteInstance), reinterpret_cast<void*>(32));
    gl.VertexAttribDivisor(4, 1);

    gl.BindVertexArray(0);
}

void Renderer::uploadDungeon(const Dungeon& dungeon) {
    for (auto& s : sectorMeshes_) {
        if (s.vbo) gl.DeleteBuffers(1, &s.vbo);
        if (s.vao) gl.DeleteVertexArrays(1, &s.vao);
    }
    sectorMeshes_.clear();

    for (const auto& sm : dungeon.sectors()) {
        SectorGL sg;
        sg.bounds = sm.bounds;
        sg.count = static_cast<GLsizei>(sm.vertices.size());
        if (sg.count > 0) {
            gl.GenVertexArrays(1, &sg.vao);
            gl.BindVertexArray(sg.vao);
            gl.GenBuffers(1, &sg.vbo);
            gl.BindBuffer(GL_ARRAY_BUFFER, sg.vbo);
            gl.BufferData(GL_ARRAY_BUFFER, sm.vertices.size() * sizeof(WorldVertex),
                          sm.vertices.data(), GL_STATIC_DRAW);
            gl.EnableVertexAttribArray(0);
            gl.VertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(WorldVertex), reinterpret_cast<void*>(0));
            gl.EnableVertexAttribArray(1);
            gl.VertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, sizeof(WorldVertex), reinterpret_cast<void*>(12));
            gl.EnableVertexAttribArray(2);
            gl.VertexAttribPointer(2, 1, GL_FLOAT, GL_FALSE, sizeof(WorldVertex), reinterpret_cast<void*>(24));
            gl.EnableVertexAttribArray(3);
            gl.VertexAttribPointer(3, 1, GL_FLOAT, GL_FALSE, sizeof(WorldVertex), reinterpret_cast<void*>(28));
        }
        sectorMeshes_.push_back(sg);
    }
    gl.BindVertexArray(0);
}

void Renderer::createSceneFbo(int width, int height) {
    if (sceneColorTex_) { glDeleteTextures(1, &sceneColorTex_); sceneColorTex_ = 0; }
    if (sceneDepthRbo_) { gl.DeleteRenderbuffers(1, &sceneDepthRbo_); sceneDepthRbo_ = 0; }
    if (sceneFbo_) { gl.DeleteFramebuffers(1, &sceneFbo_); sceneFbo_ = 0; }

    gl.GenFramebuffers(1, &sceneFbo_);
    gl.BindFramebuffer(GL_FRAMEBUFFER, sceneFbo_);

    glGenTextures(1, &sceneColorTex_);
    glBindTexture(GL_TEXTURE_2D, sceneColorTex_);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA16F, width, height, 0, GL_RGBA, GL_FLOAT, nullptr);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    gl.FramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, sceneColorTex_, 0);

    gl.GenRenderbuffers(1, &sceneDepthRbo_);
    gl.BindRenderbuffer(GL_RENDERBUFFER, sceneDepthRbo_);
    gl.RenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, width, height);
    gl.FramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, sceneDepthRbo_);

    gl.BindFramebuffer(GL_FRAMEBUFFER, 0);
}

void Renderer::createShadowFbo() {
    gl.GenFramebuffers(1, &shadowFbo_);
    gl.BindFramebuffer(GL_FRAMEBUFFER, shadowFbo_);

    glGenTextures(1, &shadowDepthTex_);
    glBindTexture(GL_TEXTURE_2D, shadowDepthTex_);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT24, SHADOW_RES, SHADOW_RES, 0,
                 GL_DEPTH_COMPONENT, GL_FLOAT, nullptr);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_BORDER);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_BORDER);
    float border[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    glTexParameterfv(GL_TEXTURE_2D, GL_TEXTURE_BORDER_COLOR, border);

    gl.FramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, shadowDepthTex_, 0);
    glDrawBuffer(GL_NONE);
    glReadBuffer(GL_NONE);
    gl.BindFramebuffer(GL_FRAMEBUFFER, 0);
}

bool Renderer::init(int width, int height, const Dungeon& dungeon) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);

    progWorld_ = linkProgram(WORLD_VERT_SRC, WORLD_FRAG_SRC, "World");
    progInstanced_ = linkProgram(INSTANCED_VERT_SRC, INSTANCED_FRAG_SRC, "Instanced");
    progSprite_ = linkProgram(SPRITE_VERT_SRC, SPRITE_FRAG_SRC, "Sprite");
    progDecal_ = linkProgram(DECAL_VERT_SRC, DECAL_FRAG_SRC, "Decal");
    progShadowWorld_ = linkProgram(SHADOW_WORLD_VERT_SRC, SHADOW_FRAG_SRC, "ShadowWorld");
    progShadowInst_ = linkProgram(SHADOW_INSTANCED_VERT_SRC, SHADOW_FRAG_SRC, "ShadowInstanced");
    progPost_ = linkProgram(POST_VERT_SRC, POST_FRAG_SRC, "PostProcess");
    progHud_ = linkProgram(HUD_VERT_SRC, HUD_FRAG_SRC, "HUD");

    if (!progWorld_ || !progInstanced_ || !progSprite_ || !progDecal_ ||
        !progShadowWorld_ || !progShadowInst_ || !progPost_ || !progHud_) {
        return false;
    }

    gl.GenVertexArrays(1, &postVao_);

    gl.GenVertexArrays(1, &hudVao_);
    gl.BindVertexArray(hudVao_);
    gl.GenBuffers(1, &hudVbo_);
    gl.BindBuffer(GL_ARRAY_BUFFER, hudVbo_);
    gl.BufferData(GL_ARRAY_BUFFER, 4096 * sizeof(HudVertex), nullptr, GL_DYNAMIC_DRAW);
    gl.EnableVertexAttribArray(0);
    gl.VertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(HudVertex), reinterpret_cast<void*>(0));
    gl.EnableVertexAttribArray(1);
    gl.VertexAttribPointer(1, 4, GL_FLOAT, GL_FALSE, sizeof(HudVertex), reinterpret_cast<void*>(8));
    gl.BindVertexArray(0);

    createNoiseTexture();
    createPrimitives();
    createSpriteMesh();
    uploadDungeon(dungeon);
    createSceneFbo(width_, height_);
    createShadowFbo();

    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);
    glCullFace(GL_BACK);
    return glGetError() == GL_NO_ERROR;
}

void Renderer::shutdown() {
    for (auto& s : sectorMeshes_) {
        if (s.vbo) gl.DeleteBuffers(1, &s.vbo);
        if (s.vao) gl.DeleteVertexArrays(1, &s.vao);
    }
    sectorMeshes_.clear();

    for (auto& p : prims_) {
        if (p.instVbo) gl.DeleteBuffers(1, &p.instVbo);
        if (p.vbo) gl.DeleteBuffers(1, &p.vbo);
        if (p.vao) gl.DeleteVertexArrays(1, &p.vao);
        p = PrimGL{};
    }
    if (spriteInstVbo_) { gl.DeleteBuffers(1, &spriteInstVbo_); spriteInstVbo_ = 0; }
    if (spriteVbo_) { gl.DeleteBuffers(1, &spriteVbo_); spriteVbo_ = 0; }
    if (spriteVao_) { gl.DeleteVertexArrays(1, &spriteVao_); spriteVao_ = 0; }
    if (hudVbo_) { gl.DeleteBuffers(1, &hudVbo_); hudVbo_ = 0; }
    if (hudVao_) { gl.DeleteVertexArrays(1, &hudVao_); hudVao_ = 0; }
    if (postVao_) { gl.DeleteVertexArrays(1, &postVao_); postVao_ = 0; }
    if (noiseTex_) { glDeleteTextures(1, &noiseTex_); noiseTex_ = 0; }
    if (sceneColorTex_) { glDeleteTextures(1, &sceneColorTex_); sceneColorTex_ = 0; }
    if (sceneDepthRbo_) { gl.DeleteRenderbuffers(1, &sceneDepthRbo_); sceneDepthRbo_ = 0; }
    if (sceneFbo_) { gl.DeleteFramebuffers(1, &sceneFbo_); sceneFbo_ = 0; }
    if (shadowDepthTex_) { glDeleteTextures(1, &shadowDepthTex_); shadowDepthTex_ = 0; }
    if (shadowFbo_) { gl.DeleteFramebuffers(1, &shadowFbo_); shadowFbo_ = 0; }

    auto delProg = [](GLuint& p) { if (p) { gl.DeleteProgram(p); p = 0; } };
    delProg(progWorld_);
    delProg(progInstanced_);
    delProg(progSprite_);
    delProg(progDecal_);
    delProg(progShadowWorld_);
    delProg(progShadowInst_);
    delProg(progPost_);
    delProg(progHud_);
}

void Renderer::resize(int width, int height) {
    width = std::max(width, 1);
    height = std::max(height, 1);
    if (width == width_ && height == height_) return;
    width_ = width;
    height_ = height;
    createSceneFbo(width_, height_);
}

void Renderer::drawInstanced(PrimType prim, const std::vector<InstanceData>& instances,
                             GLuint prog, bool shadowOnly) {
    if (instances.empty()) return;
    PrimGL& p = prims_[static_cast<int>(prim)];
    gl.BindVertexArray(p.vao);
    gl.BindBuffer(GL_ARRAY_BUFFER, p.instVbo);
    if (static_cast<GLsizei>(instances.size()) > p.instCapacity) {
        p.instCapacity = static_cast<GLsizei>(instances.size()) * 2;
        gl.BufferData(GL_ARRAY_BUFFER, p.instCapacity * sizeof(InstanceData), nullptr, GL_DYNAMIC_DRAW);
    }
    gl.BufferSubData(GL_ARRAY_BUFFER, 0, instances.size() * sizeof(InstanceData), instances.data());
    gl.DrawArraysInstanced(GL_TRIANGLES, 0, p.vertCount, static_cast<GLsizei>(instances.size()));
    (void)prog;
    (void)shadowOnly;
}

void Renderer::drawSprites(const std::vector<SpriteInstance>& sprites, bool additive) {
    if (sprites.empty()) return;
    glEnable(GL_BLEND);
    glDepthMask(GL_FALSE);
    glDisable(GL_CULL_FACE);
    if (additive) {
        glBlendFunc(GL_SRC_ALPHA, GL_ONE);
    } else {
        glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    }

    gl.BindVertexArray(spriteVao_);
    gl.BindBuffer(GL_ARRAY_BUFFER, spriteInstVbo_);
    if (static_cast<GLsizei>(sprites.size()) > spriteInstCapacity_) {
        spriteInstCapacity_ = static_cast<GLsizei>(sprites.size()) * 2;
        gl.BufferData(GL_ARRAY_BUFFER, spriteInstCapacity_ * sizeof(SpriteInstance), nullptr, GL_DYNAMIC_DRAW);
    }
    gl.BufferSubData(GL_ARRAY_BUFFER, 0, sprites.size() * sizeof(SpriteInstance), sprites.data());
    gl.DrawArraysInstanced(GL_TRIANGLES, 0, 6, static_cast<GLsizei>(sprites.size()));

    glDepthMask(GL_TRUE);
    glEnable(GL_CULL_FACE);
    glDisable(GL_BLEND);
}

void Renderer::renderFrame(const Game& game, GLuint targetFbo) {
    const PlayerState& pl = game.player();
    const Dungeon& dung = game.dungeon();

    Vec3 eye = pl.eyePos();
    Vec3 fwd = pl.forward();
    Vec3 camRight = cross(fwd, Vec3(0.0f, 1.0f, 0.0f)).normalized();
    Vec3 camUp = cross(camRight, fwd).normalized();
    float aspect = static_cast<float>(width_) / static_cast<float>(height_);
    Mat4 proj = Mat4::perspective(74.0f * DEG2RAD, aspect, 0.1f, 110.0f);
    Mat4 view = Mat4::lookAt(eye, eye + fwd, {0.0f, 1.0f, 0.0f});
    Mat4 vp = proj * view;

    Frustum frustum;
    frustum.extract(vp);

    // Light space matrix centered on player
    Vec3 lightDir = Vec3(0.32f, 0.88f, 0.35f).normalized();
    Vec3 lCenter = {pl.pos.x, pl.pos.y, pl.pos.z};
    Mat4 lightView = Mat4::lookAt(lCenter + lightDir * 28.0f, lCenter, {0.0f, 1.0f, 0.0f});
    Mat4 lightProj = Mat4::ortho(-24.0f, 24.0f, -24.0f, 24.0f, 2.0f, 65.0f);
    Mat4 lightSpace = lightProj * lightView;

    // Collect dynamic point lights
    std::vector<PointLight> lights;
    game.collectDynamicLights(lights);
    int numLights = static_cast<int>(std::min<size_t>(lights.size(), 16));
    float lightPosRad[16 * 4] = {};
    float lightColInt[16 * 4] = {};
    for (int i = 0; i < numLights; ++i) {
        lightPosRad[i * 4 + 0] = lights[i].pos.x;
        lightPosRad[i * 4 + 1] = lights[i].pos.y;
        lightPosRad[i * 4 + 2] = lights[i].pos.z;
        lightPosRad[i * 4 + 3] = lights[i].radius;
        lightColInt[i * 4 + 0] = lights[i].color.x;
        lightColInt[i * 4 + 1] = lights[i].color.y;
        lightColInt[i * 4 + 2] = lights[i].color.z;
        lightColInt[i * 4 + 3] = lights[i].intensity;
    }

    // Clear per-frame buckets
    for (auto& b : buckets_) b.clear();
    decalBucket_.clear();
    spriteAlpha_.clear();
    spriteAdditive_.clear();
    float t = game.time();

    // Static dungeon props
    for (const auto& prop : dung.props()) {
        if (prop.kind == PropKind::IronGateBar && dung.isGateOpen()) continue;
        if (prop.kind == PropKind::SecretBlock && dung.isSecretOpen()) continue;

        if (prop.kind == PropKind::TorchFlame) {
            Vec3 pos(prop.transform.m[12], prop.transform.m[13], prop.transform.m[14]);
            float seed = prop.gridX * 3.1f + prop.gridZ * 1.7f;
            float fl = 0.92f + 0.16f * std::sin(t * 11.0f + seed);
            // Primary flickering flame tongue + glowing inner halo
            spriteAdditive_.push_back({
                {pos.x, pos.y + 0.04f, pos.z, 0.72f * fl},
                {prop.color.x, prop.color.y, prop.color.z, 0.95f},
                {2.0f, 0.0f, seed, 0.72f}
            });
            spriteAdditive_.push_back({
                {pos.x, pos.y - 0.05f, pos.z, 0.42f * fl},
                {1.0f, 0.88f, 0.55f, 0.55f},
                {0.0f, 0.0f, 0.0f, 1.0f}
            });
            continue;
        }

        InstanceData inst;
        inst.model = prop.transform;
        inst.color = {prop.color.x, prop.color.y, prop.color.z, prop.emissive};
        inst.flash = 0.0f;

        if (prop.kind == PropKind::Pillar) {
            inst.matId = static_cast<float>(MAT_INST_STONE);
            buckets_[static_cast<int>(PrimType::FlutedColumn)].push_back(inst);
        } else if (prop.kind == PropKind::PillarCap) {
            inst.matId = static_cast<float>(MAT_INST_STONE);
            buckets_[static_cast<int>(PrimType::BeveledBox)].push_back(inst);
        } else if (prop.kind == PropKind::Chain) {
            inst.matId = static_cast<float>(MAT_INST_METAL);
            buckets_[static_cast<int>(PrimType::Torus)].push_back(inst);
        } else if (prop.kind == PropKind::TorchMount) {
            inst.matId = static_cast<float>(MAT_INST_METAL);
            buckets_[static_cast<int>(PrimType::Capsule)].push_back(inst);
        } else if (prop.kind == PropKind::Brazier) {
            inst.matId = static_cast<float>(MAT_INST_METAL);
            buckets_[static_cast<int>(PrimType::Torus)].push_back(inst);
        } else if (prop.kind == PropKind::IronGateBar) {
            inst.matId = static_cast<float>(MAT_INST_METAL);
            buckets_[static_cast<int>(PrimType::Cylinder)].push_back(inst);
        } else if (prop.kind == PropKind::BonePile) {
            inst.matId = static_cast<float>(MAT_INST_BONE);
            buckets_[static_cast<int>(PrimType::Capsule)].push_back(inst);
        } else if (prop.kind == PropKind::BoneSkull) {
            inst.matId = static_cast<float>(MAT_INST_BONE);
            buckets_[static_cast<int>(PrimType::Skull)].push_back(inst);
        } else {
            inst.matId = static_cast<float>(MAT_INST_STONE);
            buckets_[static_cast<int>(PrimType::BeveledBox)].push_back(inst);
        }
    }

    // Articulated enemies
    for (int i = 0; i < MAX_ENEMIES; ++i) {
        const Enemy& e = game.enemies()[i];
        if (e.active) appendEnemyInstances(e, t);
    }

    // Sculpted Pickups
    for (int i = 0; i < MAX_PICKUPS; ++i) {
        const Pickup& pk = game.pickups()[i];
        if (!pk.active) continue;
        float bob = std::sin(t * 2.8f + pk.bobOffset) * 0.12f;
        Vec3 pPos = pk.pos + Vec3(0, bob, 0);
        Mat4 base = Mat4::translate(pPos) * Mat4::rotateY(t * 1.5f + pk.bobOffset);

        auto pushPk = [&](PrimType pt, const Mat4& m, const Vec3& col, float emis, InstMat mat) {
            buckets_[static_cast<int>(pt)].push_back({m, {col.x, col.y, col.z, emis}, 0.0f, static_cast<float>(mat)});
        };

        if (pk.kind == PickupKind::Health) {
            // Crimson alchemy vial with brass stopper & glowing core
            pushPk(PrimType::Icosphere, base * Mat4::scale({0.34f, 0.36f, 0.34f}), {0.92f, 0.14f, 0.16f}, 1.0f, MAT_INST_ENERGY);
            pushPk(PrimType::Cylinder, base * Mat4::translate({0, 0.22f, 0}) * Mat4::scale({0.12f, 0.16f, 0.12f}), {0.72f, 0.62f, 0.45f}, 0.0f, MAT_INST_METAL);
            pushPk(PrimType::Torus, base * Mat4::translate({0, 0.16f, 0}) * Mat4::scale({0.18f, 0.12f, 0.18f}), {0.58f, 0.48f, 0.28f}, 0.0f, MAT_INST_METAL);
            spriteAdditive_.push_back({{pPos.x, pPos.y, pPos.z, 0.52f}, {0.95f, 0.18f, 0.15f, 0.35f}, {0.0f, 0.0f, 0.0f, 1.0f}});
        } else if (pk.kind == PickupKind::Armor) {
            // Forged steel breastplate cuirass with arcane trim
            pushPk(PrimType::BeveledBox, base * Mat4::scale({0.46f, 0.48f, 0.22f}), {0.32f, 0.56f, 0.78f}, 0.25f, MAT_INST_METAL);
            pushPk(PrimType::Torus, base * Mat4::translate({0, 0.24f, 0}) * Mat4::scale({0.36f, 0.16f, 0.26f}), {0.52f, 0.76f, 0.96f}, 0.4f, MAT_INST_METAL);
        } else if (pk.kind == PickupKind::Shells) {
            // Cluster of 3 brass-capped crimson shotgun shells
            for (int s = -1; s <= 1; ++s) {
                Mat4 sm = base * Mat4::translate({s * 0.11f, 0.0f, (s == 0 ? 0.06f : -0.04f)});
                pushPk(PrimType::Cylinder, sm * Mat4::scale({0.09f, 0.30f, 0.09f}), {0.78f, 0.16f, 0.12f}, 0.15f, MAT_INST_WOOD);
                pushPk(PrimType::Cylinder, sm * Mat4::translate({0, -0.14f, 0}) * Mat4::scale({0.10f, 0.08f, 0.10f}), {0.86f, 0.68f, 0.26f}, 0.1f, MAT_INST_METAL);
            }
        } else if (pk.kind == PickupKind::Bolts) {
            // Bundle of 3 glowing hellfire bolts
            for (int s = -1; s <= 1; ++s) {
                Mat4 bm = base * Mat4::translate({0, s * 0.07f, 0}) * Mat4::rotateZ(PI * 0.5f);
                pushPk(PrimType::Capsule, bm * Mat4::scale({0.06f, 0.54f, 0.06f}), {0.32f, 0.24f, 0.20f}, 0.0f, MAT_INST_WOOD);
                pushPk(PrimType::Cone, bm * Mat4::translate({0, 0.28f, 0}) * Mat4::scale({0.10f, 0.16f, 0.10f}), {1.0f, 0.48f, 0.12f}, 1.4f, MAT_INST_ENERGY);
            }
        } else if (pk.kind == PickupKind::MortarOrbs) {
            // Levitating arcane orb caged in bronze torus rings
            pushPk(PrimType::Icosphere, base * Mat4::scale({0.34f, 0.34f, 0.34f}), {0.68f, 0.32f, 1.0f}, 1.5f, MAT_INST_ENERGY);
            pushPk(PrimType::Torus, base * Mat4::rotateX(t * 2.2f) * Mat4::scale({0.52f, 0.52f, 0.52f}), {0.58f, 0.45f, 0.26f}, 0.1f, MAT_INST_METAL);
            spriteAdditive_.push_back({{pPos.x, pPos.y, pPos.z, 0.65f}, {0.65f, 0.32f, 1.0f, 0.45f}, {0.0f, 0.0f, 0.0f, 1.0f}});
        } else if (pk.kind == PickupKind::IronKey) {
            // Ornate gilded iron key with torus bow & teeth
            pushPk(PrimType::Torus, base * Mat4::translate({0, 0.16f, 0}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.34f, 0.34f, 0.22f}), {1.0f, 0.82f, 0.28f}, 1.1f, MAT_INST_METAL);
            pushPk(PrimType::Capsule, base * Mat4::translate({0, -0.18f, 0}) * Mat4::scale({0.08f, 0.50f, 0.08f}), {1.0f, 0.82f, 0.28f}, 1.0f, MAT_INST_METAL);
            pushPk(PrimType::BeveledBox, base * Mat4::translate({0.11f, -0.34f, 0}) * Mat4::scale({0.18f, 0.10f, 0.06f}), {1.0f, 0.82f, 0.28f}, 1.0f, MAT_INST_METAL);
            spriteAdditive_.push_back({{pPos.x, pPos.y, pPos.z, 0.85f}, {1.0f, 0.82f, 0.30f, 0.45f}, {4.0f, 0.0f, t * 0.7f, 1.0f}});
        }
    }

    // Projectiles (tapered arrows/bolts + glowing plasma/fireball cores + sprite halo)
    for (int i = 0; i < MAX_PROJECTILES; ++i) {
        const Projectile& pr = game.projectiles()[i];
        if (!pr.active) continue;
        bool isBolt = (pr.kind == ProjKind::BoneArrow || pr.kind == ProjKind::CrossbowBolt);
        if (isBolt) {
            float yawP = std::atan2(pr.vel.x, pr.vel.z);
            float horiz = std::sqrt(pr.vel.x * pr.vel.x + pr.vel.z * pr.vel.z);
            float pitchP = -std::atan2(pr.vel.y, std::max(horiz, 0.001f));
            Mat4 m = Mat4::translate(pr.pos) * Mat4::rotateY(yawP) * Mat4::rotateX(pitchP + PI * 0.5f);
            InstMat shaftMat = (pr.kind == ProjKind::BoneArrow) ? MAT_INST_BONE : MAT_INST_METAL;
            buckets_[static_cast<int>(PrimType::Capsule)].push_back({
                m * Mat4::scale({0.06f, 0.52f, 0.06f}),
                {pr.color.x, pr.color.y, pr.color.z, 0.7f}, 0.0f, static_cast<float>(shaftMat)
            });
            buckets_[static_cast<int>(PrimType::Cone)].push_back({
                m * Mat4::translate({0, 0.28f, 0}) * Mat4::scale({0.11f, 0.18f, 0.11f}),
                {pr.color.x, pr.color.y, pr.color.z, 2.2f}, 0.0f, static_cast<float>(MAT_INST_ENERGY)
            });
            spriteAdditive_.push_back({{pr.pos.x, pr.pos.y, pr.pos.z, 0.32f}, {pr.color.x, pr.color.y, pr.color.z, 0.75f}, {0.0f, 0.0f, 0.0f, 1.0f}});
        } else {
            float s = pr.radius * 1.75f;
            Mat4 m = Mat4::translate(pr.pos) * Mat4::scale({s, s, s});
            buckets_[static_cast<int>(PrimType::Icosphere)].push_back({
                m, {pr.color.x, pr.color.y, pr.color.z, 2.3f}, 0.0f, static_cast<float>(MAT_INST_ENERGY)
            });
            spriteAdditive_.push_back({{pr.pos.x, pr.pos.y, pr.pos.z, s * 2.5f}, {pr.color.x, pr.color.y, pr.color.z, 0.9f}, {4.0f, 0.0f, t * 5.0f + i, 1.0f}});
        }
    }

    // Soft Procedural Billboard Particles (eliminating blocky cube particles)
    for (int i = 0; i < MAX_PARTICLES; ++i) {
        const Particle& pt = game.particles()[i];
        if (!pt.active) continue;
        float frac = clampf(pt.life / std::max(pt.maxLife, 0.01f), 0.0f, 1.0f);
        float age = 1.0f - frac;
        float rot = i * 1.73f + age * 2.4f;

        bool isBlood = (pt.color.x > 0.50f && pt.color.y < 0.26f && pt.color.z < 0.26f && pt.emissive < 0.95f);
        if (pt.emissive >= 0.95f) {
            float s = pt.size * (1.2f + 1.4f * frac);
            spriteAdditive_.push_back({
                {pt.pos.x, pt.pos.y, pt.pos.z, s},
                {pt.color.x, pt.color.y, pt.color.z, frac},
                {0.0f, age, rot, 1.0f}
            });
        } else if (isBlood) {
            float s = pt.size * (1.6f + 1.2f * age);
            spriteAlpha_.push_back({
                {pt.pos.x, pt.pos.y, pt.pos.z, s},
                {pt.color.x, pt.color.y, pt.color.z, frac},
                {3.0f, age, rot, 1.0f}
            });
        } else {
            // Smoke / stone dust puff that expands as it fades
            float s = pt.size * (1.8f + 2.8f * age);
            spriteAlpha_.push_back({
                {pt.pos.x, pt.pos.y, pt.pos.z, s},
                {pt.color.x, pt.color.y, pt.color.z, frac * 0.75f},
                {1.0f, age, rot, 1.0f}
            });
        }
    }

    // Physics Gibs (rounded bone/flesh chunks instead of raw cubes)
    for (int i = 0; i < MAX_GIBS; ++i) {
        const Gib& g = game.gibs()[i];
        if (!g.active) continue;
        Mat4 m = Mat4::translate(g.pos) * Mat4::rotateY(g.rot.y) * Mat4::rotateX(g.rot.x) * Mat4::scale(g.scale);
        bool isBone = (g.color.x > 0.65f && g.color.y > 0.60f);
        PrimType pt = g.isSphere ? (isBone ? PrimType::Skull : PrimType::Icosphere)
                                 : (isBone ? PrimType::Capsule : PrimType::BeveledBox);
        InstMat mat = isBone ? MAT_INST_BONE : MAT_INST_FLESH;
        buckets_[static_cast<int>(pt)].push_back({m, {g.color.x, g.color.y, g.color.z, 0.0f}, 0.0f, static_cast<float>(mat)});
    }

    // Organic Floor Blood Decals
    for (int i = 0; i < MAX_DECALS; ++i) {
        const BloodDecal& d = game.decals()[i];
        if (!d.active) continue;
        Mat4 m = Mat4::translate(d.pos) * Mat4::rotateY(d.yaw) * Mat4::scale({d.radius * 2.1f, 1.0f, d.radius * 2.1f});
        decalBucket_.push_back({m, {d.color.x, d.color.y, d.color.z, 0.0f}, d.yaw, 0.0f});
    }

    // -------------------------------------------------------------------------
    // 1. SHADOW MAP PASS
    // -------------------------------------------------------------------------
    if (enableShadows) {
        gl.BindFramebuffer(GL_FRAMEBUFFER, shadowFbo_);
        glViewport(0, 0, SHADOW_RES, SHADOW_RES);
        glClear(GL_DEPTH_BUFFER_BIT);
        glEnable(GL_DEPTH_TEST);
        glCullFace(GL_FRONT);

        gl.UseProgram(progShadowWorld_);
        gl.UniformMatrix4fv(gl.GetUniformLocation(progShadowWorld_, "uLightSpace"), 1, GL_FALSE, lightSpace.m);
        for (const auto& sm : sectorMeshes_) {
            if (sm.count == 0) continue;
            gl.BindVertexArray(sm.vao);
            glDrawArrays(GL_TRIANGLES, 0, sm.count);
        }

        gl.UseProgram(progShadowInst_);
        gl.UniformMatrix4fv(gl.GetUniformLocation(progShadowInst_, "uLightSpace"), 1, GL_FALSE, lightSpace.m);
        for (int i = 0; i < static_cast<int>(PrimType::Count); ++i) {
            drawInstanced(static_cast<PrimType>(i), buckets_[i], progShadowInst_, true);
        }
        glCullFace(GL_BACK);
    }

    // -------------------------------------------------------------------------
    // 2. MAIN HDR SCENE PASS
    // -------------------------------------------------------------------------
    gl.BindFramebuffer(GL_FRAMEBUFFER, sceneFbo_);
    glViewport(0, 0, width_, height_);
    glClearColor(0.035f, 0.030f, 0.045f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);

    gl.ActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, noiseTex_);
    gl.ActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, shadowDepthTex_);

    // Draw world sectors with frustum culling
    gl.UseProgram(progWorld_);
    gl.UniformMatrix4fv(gl.GetUniformLocation(progWorld_, "uViewProj"), 1, GL_FALSE, vp.m);
    gl.UniformMatrix4fv(gl.GetUniformLocation(progWorld_, "uLightSpace"), 1, GL_FALSE, lightSpace.m);
    gl.Uniform1i(gl.GetUniformLocation(progWorld_, "uNoiseTex"), 0);
    gl.Uniform1i(gl.GetUniformLocation(progWorld_, "uShadowMap"), 1);
    gl.Uniform3f(gl.GetUniformLocation(progWorld_, "uCamPos"), eye.x, eye.y, eye.z);
    gl.Uniform1f(gl.GetUniformLocation(progWorld_, "uTime"), t);
    gl.Uniform1i(gl.GetUniformLocation(progWorld_, "uNumLights"), numLights);
    gl.Uniform4fv(gl.GetUniformLocation(progWorld_, "uLightPosRad"), numLights, lightPosRad);
    gl.Uniform4fv(gl.GetUniformLocation(progWorld_, "uLightColInt"), numLights, lightColInt);
    gl.Uniform1i(gl.GetUniformLocation(progWorld_, "uEnableShadows"), enableShadows ? 1 : 0);

    for (const auto& sm : sectorMeshes_) {
        if (sm.count == 0) continue;
        if (!frustum.intersects(sm.bounds)) continue;
        gl.BindVertexArray(sm.vao);
        glDrawArrays(GL_TRIANGLES, 0, sm.count);
    }

    // Draw instanced props & sculpted entities
    gl.UseProgram(progInstanced_);
    gl.UniformMatrix4fv(gl.GetUniformLocation(progInstanced_, "uViewProj"), 1, GL_FALSE, vp.m);
    gl.UniformMatrix4fv(gl.GetUniformLocation(progInstanced_, "uLightSpace"), 1, GL_FALSE, lightSpace.m);
    gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uNoiseTex"), 0);
    gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uShadowMap"), 1);
    gl.Uniform3f(gl.GetUniformLocation(progInstanced_, "uCamPos"), eye.x, eye.y, eye.z);
    gl.Uniform1f(gl.GetUniformLocation(progInstanced_, "uTime"), t);
    gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uNumLights"), numLights);
    gl.Uniform4fv(gl.GetUniformLocation(progInstanced_, "uLightPosRad"), numLights, lightPosRad);
    gl.Uniform4fv(gl.GetUniformLocation(progInstanced_, "uLightColInt"), numLights, lightColInt);
    gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uIsViewmodel"), 0);
    gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uEnableShadows"), enableShadows ? 1 : 0);

    for (int i = 0; i < static_cast<int>(PrimType::Count); ++i) {
        drawInstanced(static_cast<PrimType>(i), buckets_[i], progInstanced_);
    }

    // -------------------------------------------------------------------------
    // 2A. ORGANIC BLOOD DECALS & TRANSLUCENT PROCEDURAL SPRITES
    // -------------------------------------------------------------------------
    if (!decalBucket_.empty()) {
        glEnable(GL_BLEND);
        glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        glDepthMask(GL_FALSE);
        glEnable(GL_POLYGON_OFFSET_FILL);
        glPolygonOffset(-1.0f, -1.0f);

        gl.UseProgram(progDecal_);
        gl.UniformMatrix4fv(gl.GetUniformLocation(progDecal_, "uViewProj"), 1, GL_FALSE, vp.m);
        gl.Uniform1i(gl.GetUniformLocation(progDecal_, "uNoiseTex"), 0);
        gl.Uniform3f(gl.GetUniformLocation(progDecal_, "uCamPos"), eye.x, eye.y, eye.z);
        gl.Uniform1i(gl.GetUniformLocation(progDecal_, "uNumLights"), numLights);
        gl.Uniform4fv(gl.GetUniformLocation(progDecal_, "uLightPosRad"), numLights, lightPosRad);
        gl.Uniform4fv(gl.GetUniformLocation(progDecal_, "uLightColInt"), numLights, lightColInt);
        drawInstanced(PrimType::Quad, decalBucket_, progDecal_);

        glDisable(GL_POLYGON_OFFSET_FILL);
        glDepthMask(GL_TRUE);
        glDisable(GL_BLEND);
    }

    if (!spriteAlpha_.empty() || !spriteAdditive_.empty()) {
        gl.UseProgram(progSprite_);
        gl.UniformMatrix4fv(gl.GetUniformLocation(progSprite_, "uViewProj"), 1, GL_FALSE, vp.m);
        gl.Uniform3f(gl.GetUniformLocation(progSprite_, "uCamRight"), camRight.x, camRight.y, camRight.z);
        gl.Uniform3f(gl.GetUniformLocation(progSprite_, "uCamUp"), camUp.x, camUp.y, camUp.z);
        gl.Uniform3f(gl.GetUniformLocation(progSprite_, "uCamPos"), eye.x, eye.y, eye.z);
        gl.Uniform1f(gl.GetUniformLocation(progSprite_, "uTime"), t);
        gl.Uniform1i(gl.GetUniformLocation(progSprite_, "uNoiseTex"), 0);
        gl.Uniform1i(gl.GetUniformLocation(progSprite_, "uIsViewmodel"), 0);

        drawSprites(spriteAlpha_, false);
        drawSprites(spriteAdditive_, true);
    }

    // -------------------------------------------------------------------------
    // 2B. 3D WEAPON VIEWMODEL PASS (depth-cleared in camera space + dynamic lights)
    // -------------------------------------------------------------------------
    if (game.mode() == GameMode::Playing) {
        for (auto& b : vmBuckets_) b.clear();
        vmSprites_.clear();
        appendViewmodelInstances(pl, t);

        // Transform world point lights into camera space so weapons catch flickering torchlight
        float vmLightPosRad[16 * 4] = {};
        for (int i = 0; i < numLights; ++i) {
            Vec4 lp = view * Vec4(lights[i].pos.x, lights[i].pos.y, lights[i].pos.z, 1.0f);
            vmLightPosRad[i * 4 + 0] = lp.x;
            vmLightPosRad[i * 4 + 1] = lp.y;
            vmLightPosRad[i * 4 + 2] = lp.z;
            vmLightPosRad[i * 4 + 3] = lights[i].radius;
        }

        glClear(GL_DEPTH_BUFFER_BIT);
        Mat4 vmProj = Mat4::perspective(62.0f * DEG2RAD, aspect, 0.03f, 8.0f);
        gl.UseProgram(progInstanced_);
        gl.UniformMatrix4fv(gl.GetUniformLocation(progInstanced_, "uViewProj"), 1, GL_FALSE, vmProj.m);
        gl.Uniform3f(gl.GetUniformLocation(progInstanced_, "uCamPos"), 0.0f, 0.0f, 0.0f);
        gl.Uniform1f(gl.GetUniformLocation(progInstanced_, "uTime"), t);
        gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uNumLights"), numLights);
        gl.Uniform4fv(gl.GetUniformLocation(progInstanced_, "uLightPosRad"), numLights, vmLightPosRad);
        gl.Uniform4fv(gl.GetUniformLocation(progInstanced_, "uLightColInt"), numLights, lightColInt);
        gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uIsViewmodel"), 1);
        gl.Uniform1i(gl.GetUniformLocation(progInstanced_, "uEnableShadows"), 0);
        for (int i = 0; i < static_cast<int>(PrimType::Count); ++i) {
            drawInstanced(static_cast<PrimType>(i), vmBuckets_[i], progInstanced_);
        }

        if (!vmSprites_.empty()) {
            gl.UseProgram(progSprite_);
            gl.UniformMatrix4fv(gl.GetUniformLocation(progSprite_, "uViewProj"), 1, GL_FALSE, vmProj.m);
            gl.Uniform3f(gl.GetUniformLocation(progSprite_, "uCamRight"), 1.0f, 0.0f, 0.0f);
            gl.Uniform3f(gl.GetUniformLocation(progSprite_, "uCamUp"), 0.0f, 1.0f, 0.0f);
            gl.Uniform3f(gl.GetUniformLocation(progSprite_, "uCamPos"), 0.0f, 0.0f, 0.0f);
            gl.Uniform1f(gl.GetUniformLocation(progSprite_, "uTime"), t);
            gl.Uniform1i(gl.GetUniformLocation(progSprite_, "uNoiseTex"), 0);
            gl.Uniform1i(gl.GetUniformLocation(progSprite_, "uIsViewmodel"), 1);
            drawSprites(vmSprites_, true);
        }
    }

    // -------------------------------------------------------------------------
    // 3. POST-PROCESSING PASS
    // -------------------------------------------------------------------------
    gl.BindFramebuffer(GL_FRAMEBUFFER, targetFbo);
    glViewport(0, 0, width_, height_);
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_CULL_FACE);

    gl.UseProgram(progPost_);
    gl.ActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, sceneColorTex_);
    gl.Uniform1i(gl.GetUniformLocation(progPost_, "uSceneTex"), 0);
    gl.Uniform2f(gl.GetUniformLocation(progPost_, "uTexelSize"), 1.0f / width_, 1.0f / height_);
    gl.Uniform1f(gl.GetUniformLocation(progPost_, "uDamageFlash"), pl.damageFlash);
    gl.Uniform1f(gl.GetUniformLocation(progPost_, "uPickupFlash"), pl.pickupFlash);
    gl.Uniform1f(gl.GetUniformLocation(progPost_, "uTime"), t);

    gl.BindVertexArray(postVao_);
    glDrawArrays(GL_TRIANGLES, 0, 3);

    // -------------------------------------------------------------------------
    // 4. 2D VECTOR HUD PASS
    // -------------------------------------------------------------------------
    hudClear();
    buildHud(game, width_, height_);
    hudFlush(width_, height_);

    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);
}

void Renderer::appendEnemyInstances(const Enemy& e, float time) {
    float breathe = std::sin(time * 2.8f + e.walkPhase * 0.3f) * 0.025f;
    Mat4 root = Mat4::translate(e.pos) * Mat4::rotateY(e.yaw);
    float fl = e.hitFlash;
    float tele = e.telegraphRatio;
    float swing = std::sin(e.walkPhase) * 0.45f;
    float kneeBend = std::max(0.0f, -std::cos(e.walkPhase)) * 0.35f;
    float armWindup = tele * 1.15f;

    auto push = [&](PrimType pt, const Mat4& local, const Vec3& col, float emis = 0.0f, InstMat mat = MAT_INST_BONE) {
        buckets_[static_cast<int>(pt)].push_back({root * local, {col.x, col.y, col.z, emis}, fl, static_cast<float>(mat)});
    };

    if (e.type == SpawnEnemyType::SkeletonWarrior || e.type == SpawnEnemyType::BoneArcher) {
        Vec3 bone(0.84f, 0.79f, 0.66f);
        Vec3 agedBone(0.68f, 0.62f, 0.50f);
        Vec3 darkIron(0.24f, 0.23f, 0.27f);
        Vec3 eyeCol = (e.type == SpawnEnemyType::BoneArcher) ? Vec3(0.35f, 0.98f, 0.45f) : Vec3(1.0f, 0.32f, 0.12f);

        // Pelvis & articulated two-segment legs (femurs + tibias + knee joints)
        push(PrimType::BeveledBox, Mat4::translate({0, 0.84f, 0}) * Mat4::scale({0.34f, 0.14f, 0.20f}), agedBone, 0.0f, MAT_INST_BONE);
        for (int side : {-1, 1}) {
            float ls = side * swing;
            float kb = (side < 0) ? kneeBend : std::max(0.0f, std::cos(e.walkPhase)) * 0.35f;
            Mat4 hip = Mat4::translate({side * 0.14f, 0.80f, 0}) * Mat4::rotateX(ls);
            push(PrimType::Capsule, hip * Mat4::translate({0, -0.20f, 0}) * Mat4::scale({0.10f, 0.44f, 0.10f}), bone, 0.0f, MAT_INST_BONE);
            Mat4 knee = hip * Mat4::translate({0, -0.40f, 0}) * Mat4::rotateX(kb);
            push(PrimType::Icosphere, knee * Mat4::scale({0.11f, 0.11f, 0.11f}), agedBone, 0.0f, MAT_INST_BONE);
            push(PrimType::Capsule, knee * Mat4::translate({0, -0.20f, 0}) * Mat4::scale({0.085f, 0.42f, 0.085f}), bone, 0.0f, MAT_INST_BONE);
        }

        // Spine & curved ribcage (torus ribs + iron cuirass straps)
        Mat4 torso = Mat4::translate({0, 1.12f + breathe, 0.03f}) * Mat4::rotateX(0.10f);
        push(PrimType::Capsule, torso * Mat4::scale({0.12f, 0.54f, 0.12f}), agedBone, 0.0f, MAT_INST_BONE);
        for (int r = 0; r < 3; ++r) {
            float ry = 0.14f - r * 0.12f;
            float rw = 0.42f - r * 0.04f;
            push(PrimType::Torus, torso * Mat4::translate({0, ry, 0.02f}) * Mat4::scale({rw, 0.18f, 0.28f}), bone, 0.0f, MAT_INST_BONE);
        }
        // Weathered pauldrons
        push(PrimType::BeveledBox, torso * Mat4::translate({-0.28f, 0.22f, 0}) * Mat4::rotateZ(0.25f) * Mat4::scale({0.20f, 0.14f, 0.22f}), darkIron, 0.0f, MAT_INST_METAL);
        push(PrimType::BeveledBox, torso * Mat4::translate({ 0.28f, 0.22f, 0}) * Mat4::rotateZ(-0.25f) * Mat4::scale({0.20f, 0.14f, 0.22f}), darkIron, 0.0f, MAT_INST_METAL);

        // Sculpted Skull + two distinct glowing eyes in sockets
        Mat4 head = torso * Mat4::translate({0, 0.44f, 0.04f}) * Mat4::rotateX(-0.08f);
        push(PrimType::Skull, head * Mat4::scale({0.36f, 0.40f, 0.38f}), bone, 0.0f, MAT_INST_BONE);
        push(PrimType::Icosphere, head * Mat4::translate({-0.062f, 0.01f, 0.145f}) * Mat4::scale({0.048f, 0.042f, 0.042f}), eyeCol, 2.4f + tele * 1.5f, MAT_INST_ENERGY);
        push(PrimType::Icosphere, head * Mat4::translate({ 0.062f, 0.01f, 0.145f}) * Mat4::scale({0.048f, 0.042f, 0.042f}), eyeCol, 2.4f + tele * 1.5f, MAT_INST_ENERGY);

        // Articulated arms
        Mat4 lArm = torso * Mat4::translate({-0.30f, 0.16f, 0.02f}) * Mat4::rotateX(-0.35f - armWindup * 0.4f);
        push(PrimType::Capsule, lArm * Mat4::translate({0, -0.15f, 0}) * Mat4::scale({0.09f, 0.34f, 0.09f}), bone, 0.0f, MAT_INST_BONE);
        push(PrimType::Capsule, lArm * Mat4::translate({0, -0.34f, 0.10f}) * Mat4::rotateX(-0.65f) * Mat4::scale({0.08f, 0.32f, 0.08f}), bone, 0.0f, MAT_INST_BONE);

        Mat4 rArm = torso * Mat4::translate({0.30f, 0.16f, 0.02f}) * Mat4::rotateX(-0.45f - armWindup);
        push(PrimType::Capsule, rArm * Mat4::translate({0, -0.15f, 0}) * Mat4::scale({0.09f, 0.34f, 0.09f}), bone, 0.0f, MAT_INST_BONE);
        push(PrimType::Capsule, rArm * Mat4::translate({0, -0.34f, 0.12f}) * Mat4::rotateX(-0.75f) * Mat4::scale({0.08f, 0.32f, 0.08f}), bone, 0.0f, MAT_INST_BONE);

        if (e.type == SpawnEnemyType::SkeletonWarrior) {
            // Iron-rimmed kite shield + forged tapered sword blade
            push(PrimType::BeveledBox, lArm * Mat4::translate({-0.10f, -0.30f, 0.24f}) * Mat4::scale({0.08f, 0.62f, 0.44f}), {0.28f, 0.22f, 0.18f}, 0.0f, MAT_INST_WOOD);
            push(PrimType::Icosphere, lArm * Mat4::translate({-0.14f, -0.30f, 0.24f}) * Mat4::scale({0.08f, 0.18f, 0.18f}), {0.48f, 0.48f, 0.54f}, 0.0f, MAT_INST_METAL);
            Mat4 sword = rArm * Mat4::translate({0.02f, -0.32f, 0.42f}) * Mat4::rotateX(-1.15f);
            push(PrimType::BeveledBox, sword * Mat4::translate({0, -0.36f, 0}) * Mat4::scale({0.22f, 0.05f, 0.06f}), darkIron, 0.0f, MAT_INST_METAL);
            push(PrimType::Blade, sword * Mat4::translate({0, 0.06f, 0}) * Mat4::scale({0.14f, 0.82f, 0.09f}), {0.68f, 0.70f, 0.76f}, tele * 1.1f, MAT_INST_METAL);
        } else {
            // Recurve bone bow + nocked glowing arrow
            Mat4 bow = rArm * Mat4::translate({0.0f, -0.26f, 0.34f});
            push(PrimType::CurvedHorn, bow * Mat4::translate({0, 0.22f, 0}) * Mat4::rotateY(PI * 0.5f) * Mat4::scale({0.26f, 0.48f, 0.20f}), agedBone, 0.0f, MAT_INST_BONE);
            push(PrimType::CurvedHorn, bow * Mat4::translate({0, -0.22f, 0}) * Mat4::rotateX(PI) * Mat4::rotateY(PI * 0.5f) * Mat4::scale({0.26f, 0.48f, 0.20f}), agedBone, 0.0f, MAT_INST_BONE);
            if (tele > 0.05f) {
                push(PrimType::Capsule, bow * Mat4::translate({0, 0, 0.16f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.04f, 0.58f, 0.04f}), {0.85f, 1.0f, 0.45f}, 2.2f, MAT_INST_ENERGY);
            }
        }
    } else if (e.type == SpawnEnemyType::StoneBrute) {
        Vec3 rock(0.35f, 0.33f, 0.36f);
        Vec3 flesh(0.46f, 0.20f, 0.18f);
        Vec3 spikeCol(0.55f, 0.52f, 0.48f);

        // Heavy pillar-like organic legs
        for (int side : {-1, 1}) {
            float ls = side * swing * 0.65f;
            Mat4 leg = Mat4::translate({side * 0.32f, 0.96f, 0}) * Mat4::rotateX(ls);
            push(PrimType::Capsule, leg * Mat4::translate({0, -0.26f, 0}) * Mat4::scale({0.36f, 0.60f, 0.38f}), flesh, 0.0f, MAT_INST_FLESH);
            push(PrimType::BeveledBox, leg * Mat4::translate({0, -0.68f, 0.03f}) * Mat4::scale({0.36f, 0.54f, 0.40f}), rock, 0.0f, MAT_INST_STONE);
        }

        // Massive hunched muscular torso + craggy stone shoulder armor & spikes
        Mat4 torso = Mat4::translate({0, 1.52f + breathe, 0.08f}) * Mat4::rotateX(0.18f);
        push(PrimType::Icosphere, torso * Mat4::scale({1.14f, 0.98f, 0.78f}), flesh, 0.0f, MAT_INST_FLESH);
        push(PrimType::BeveledBox, torso * Mat4::translate({0, 0.08f, 0.26f}) * Mat4::scale({0.82f, 0.62f, 0.28f}), rock, 0.0f, MAT_INST_STONE);
        for (int side : {-1, 1}) {
            push(PrimType::BeveledBox, torso * Mat4::translate({side * 0.60f, 0.34f, 0.02f}) * Mat4::rotateZ(-side * 0.25f) * Mat4::scale({0.46f, 0.44f, 0.52f}), rock, 0.0f, MAT_INST_STONE);
            push(PrimType::Cone, torso * Mat4::translate({side * 0.70f, 0.62f, 0.0f}) * Mat4::rotateZ(-side * 0.45f) * Mat4::scale({0.16f, 0.36f, 0.16f}), spikeCol, 0.0f, MAT_INST_BONE);
        }

        // Sunken horned cranium + two recessed glowing eyes
        Mat4 head = torso * Mat4::translate({0, 0.56f, 0.22f}) * Mat4::rotateX(-0.15f);
        push(PrimType::Skull, head * Mat4::scale({0.46f, 0.44f, 0.46f}), rock, 0.0f, MAT_INST_STONE);
        push(PrimType::Icosphere, head * Mat4::translate({-0.08f, 0.02f, 0.19f}) * Mat4::scale({0.06f, 0.05f, 0.05f}), {1.0f, 0.48f, 0.12f}, 2.4f + tele * 1.5f, MAT_INST_ENERGY);
        push(PrimType::Icosphere, head * Mat4::translate({ 0.08f, 0.02f, 0.19f}) * Mat4::scale({0.06f, 0.05f, 0.05f}), {1.0f, 0.48f, 0.12f}, 2.4f + tele * 1.5f, MAT_INST_ENERGY);

        // Huge muscular club arms raised on slam telegraph
        for (int side : {-1, 1}) {
            Mat4 arm = torso * Mat4::translate({side * 0.72f, 0.14f, 0.12f}) * Mat4::rotateX(-0.2f - armWindup * 1.45f);
            push(PrimType::Capsule, arm * Mat4::translate({0, -0.26f, 0}) * Mat4::scale({0.30f, 0.56f, 0.30f}), flesh, 0.0f, MAT_INST_FLESH);
            push(PrimType::BeveledBox, arm * Mat4::translate({0, -0.66f, 0.06f}) * Mat4::scale({0.38f, 0.52f, 0.38f}), rock, tele * 0.85f, MAT_INST_STONE);
        }
    } else if (e.type == SpawnEnemyType::CryptHound) {
        Vec3 hide(0.26f, 0.12f, 0.13f);
        Vec3 bone(0.76f, 0.70f, 0.58f);
        float gallop = std::sin(e.walkPhase * 1.45f) * 0.55f;
        float pitchBob = std::cos(e.walkPhase * 1.45f) * 0.08f;

        Mat4 body = Mat4::translate({0, 0.54f + breathe, 0}) * Mat4::rotateX(pitchBob);
        // Sculpted predatory ribcage + muscular haunches
        push(PrimType::Capsule, body * Mat4::translate({0, 0.02f, 0.14f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.44f, 0.68f, 0.38f}), hide, 0.0f, MAT_INST_FLESH);
        push(PrimType::Icosphere, body * Mat4::translate({0, -0.02f, -0.32f}) * Mat4::scale({0.38f, 0.34f, 0.46f}), hide, 0.0f, MAT_INST_FLESH);

        // Dorsal bone spine ridges
        for (int r = 0; r < 3; ++r) {
            push(PrimType::Cone, body * Mat4::translate({0, 0.24f - r * 0.02f, 0.16f - r * 0.24f}) * Mat4::rotateX(-0.35f) * Mat4::scale({0.10f, 0.22f, 0.14f}), bone, 0.0f, MAT_INST_BONE);
        }

        // Snarling sculpted head + hinged jaw + fangs + glowing eyes
        Mat4 head = body * Mat4::translate({0, 0.16f, 0.54f}) * Mat4::rotateX(-pitchBob * 0.5f);
        push(PrimType::Skull, head * Mat4::scale({0.32f, 0.28f, 0.44f}), hide, 0.0f, MAT_INST_FLESH);
        push(PrimType::Capsule, head * Mat4::translate({0, -0.02f, 0.18f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.20f, 0.30f, 0.16f}), hide, 0.0f, MAT_INST_FLESH);
        // Lower jaw opens during lunge telegraph
        Mat4 jaw = head * Mat4::translate({0, -0.09f, 0.10f}) * Mat4::rotateX(0.18f + tele * 0.45f);
        push(PrimType::Capsule, jaw * Mat4::translate({0, 0, 0.12f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.16f, 0.26f, 0.10f}), hide, 0.0f, MAT_INST_FLESH);
        push(PrimType::Cone, head * Mat4::translate({-0.06f, -0.08f, 0.28f}) * Mat4::rotateX(PI) * Mat4::scale({0.035f, 0.09f, 0.035f}), bone, 0.0f, MAT_INST_BONE);
        push(PrimType::Cone, head * Mat4::translate({ 0.06f, -0.08f, 0.28f}) * Mat4::rotateX(PI) * Mat4::scale({0.035f, 0.09f, 0.035f}), bone, 0.0f, MAT_INST_BONE);
        push(PrimType::Icosphere, head * Mat4::translate({-0.075f, 0.06f, 0.16f}) * Mat4::scale({0.048f, 0.042f, 0.042f}), {1.0f, 0.22f, 0.10f}, 2.4f + tele * 1.5f, MAT_INST_ENERGY);
        push(PrimType::Icosphere, head * Mat4::translate({ 0.075f, 0.06f, 0.16f}) * Mat4::scale({0.048f, 0.042f, 0.042f}), {1.0f, 0.22f, 0.10f}, 2.4f + tele * 1.5f, MAT_INST_ENERGY);

        // Lashing segmented tail
        float tailWag = std::sin(time * 8.0f + e.walkPhase) * 0.35f;
        push(PrimType::Capsule, body * Mat4::translate({0, 0.08f, -0.62f}) * Mat4::rotateY(tailWag) * Mat4::rotateX(-0.95f) * Mat4::scale({0.08f, 0.48f, 0.08f}), hide, 0.0f, MAT_INST_FLESH);

        // 4 articulated digitigrade legs
        for (int side : {-1, 1}) {
            float fls = (side < 0) ? gallop : -gallop;
            float rls = (side < 0) ? -gallop : gallop;
            Mat4 fLeg = body * Mat4::translate({side * 0.20f, -0.08f, 0.34f}) * Mat4::rotateX(fls);
            push(PrimType::Capsule, fLeg * Mat4::translate({0, -0.22f, 0}) * Mat4::scale({0.11f, 0.48f, 0.11f}), hide, 0.0f, MAT_INST_FLESH);
            Mat4 bLeg = body * Mat4::translate({side * 0.20f, -0.08f, -0.34f}) * Mat4::rotateX(rls);
            push(PrimType::Capsule, bLeg * Mat4::translate({0, -0.22f, 0}) * Mat4::scale({0.12f, 0.48f, 0.13f}), hide, 0.0f, MAT_INST_FLESH);
        }
    } else if (e.type == SpawnEnemyType::FloatingImp) {
        Vec3 robe(0.28f, 0.07f, 0.20f);
        Vec3 skin(0.68f, 0.18f, 0.14f);
        Vec3 wingCol(0.22f, 0.06f, 0.12f);
        Vec3 hornCol(0.16f, 0.12f, 0.14f);
        float hover = std::sin(time * 3.8f + e.walkPhase) * 0.08f;
        float flap = std::sin(time * 9.5f + e.walkPhase) * (0.42f + tele * 0.28f);

        Mat4 body = Mat4::translate({0, 0.85f + hover, 0});
        // Smooth tapered tattered robe + demon torso
        push(PrimType::Cone, body * Mat4::translate({0, -0.24f, 0}) * Mat4::rotateX(PI) * Mat4::scale({0.58f, 0.96f, 0.50f}), robe, 0.0f, MAT_INST_WOOD);
        push(PrimType::Capsule, body * Mat4::translate({0, 0.18f, 0}) * Mat4::scale({0.36f, 0.44f, 0.30f}), skin, 0.0f, MAT_INST_FLESH);

        // Sculpted demon head + curved horns + two glowing eyes
        Mat4 head = body * Mat4::translate({0, 0.48f, 0.05f});
        push(PrimType::Skull, head * Mat4::scale({0.38f, 0.40f, 0.38f}), skin, 0.0f, MAT_INST_FLESH);
        push(PrimType::CurvedHorn, head * Mat4::translate({-0.14f, 0.26f, -0.02f}) * Mat4::rotateY(PI) * Mat4::scale({0.22f, 0.44f, 0.22f}), hornCol, 0.0f, MAT_INST_BONE);
        push(PrimType::CurvedHorn, head * Mat4::translate({ 0.14f, 0.26f, -0.02f}) * Mat4::scale({0.22f, 0.44f, 0.22f}), hornCol, 0.0f, MAT_INST_BONE);
        push(PrimType::Icosphere, head * Mat4::translate({-0.065f, 0.02f, 0.155f}) * Mat4::scale({0.052f, 0.044f, 0.044f}), {1.0f, 0.78f, 0.18f}, 2.6f, MAT_INST_ENERGY);
        push(PrimType::Icosphere, head * Mat4::translate({ 0.065f, 0.02f, 0.155f}) * Mat4::scale({0.052f, 0.044f, 0.044f}), {1.0f, 0.78f, 0.18f}, 2.6f, MAT_INST_ENERGY);

        // Articulated flapping bat wings
        for (int side : {-1, 1}) {
            Mat4 wPivot = body * Mat4::translate({side * 0.18f, 0.24f, -0.14f}) * Mat4::rotateY(side * (-0.35f + flap));
            push(PrimType::Blade, wPivot * Mat4::translate({side * 0.34f, 0.10f, -0.06f}) * Mat4::rotateZ(-side * 1.15f) * Mat4::scale({0.28f, 0.78f, 0.06f}), wingCol, 0.0f, MAT_INST_FLESH);
            push(PrimType::Blade, wPivot * Mat4::translate({side * 0.26f, -0.12f, -0.06f}) * Mat4::rotateZ(-side * 1.65f) * Mat4::scale({0.22f, 0.56f, 0.05f}), wingCol, 0.0f, MAT_INST_FLESH);
        }

        // Clawed hands channeling a glowing fireball + halo sprite
        for (int side : {-1, 1}) {
            push(PrimType::Capsule, body * Mat4::translate({side * 0.24f, 0.06f, 0.24f}) * Mat4::rotateX(-0.95f) * Mat4::scale({0.09f, 0.38f, 0.09f}), skin, 0.0f, MAT_INST_FLESH);
        }
        float orbScale = 0.16f + tele * 0.26f + 0.03f * std::sin(time * 9.0f);
        push(PrimType::Icosphere, body * Mat4::translate({0, 0.08f, 0.46f}) * Mat4::scale({orbScale, orbScale, orbScale}), {1.0f, 0.44f, 0.10f}, 2.8f, MAT_INST_ENERGY);
    } else if (e.type == SpawnEnemyType::PitFiend) {
        Vec3 skin = e.enraged ? Vec3(0.64f, 0.13f, 0.10f) : Vec3(0.40f, 0.11f, 0.12f);
        Vec3 obsidian(0.15f, 0.14f, 0.18f);
        Vec3 runeGlow = e.enraged ? Vec3(1.0f, 0.65f, 0.14f) : Vec3(1.0f, 0.28f, 0.10f);
        float wingFlap = std::sin(time * 4.2f) * 0.22f + tele * 0.35f;

        // Powerful digitigrade legs + obsidian greaves
        for (int side : {-1, 1}) {
            float ls = side * swing * 0.55f;
            Mat4 leg = Mat4::translate({side * 0.42f, 1.38f, 0}) * Mat4::rotateX(ls);
            push(PrimType::Capsule, leg * Mat4::translate({0, -0.34f, 0.04f}) * Mat4::rotateX(-0.18f) * Mat4::scale({0.44f, 0.78f, 0.46f}), skin, 0.0f, MAT_INST_FLESH);
            push(PrimType::Capsule, leg * Mat4::translate({0, -0.96f, -0.04f}) * Mat4::rotateX(0.14f) * Mat4::scale({0.34f, 0.78f, 0.36f}), obsidian, 0.0f, MAT_INST_METAL);
        }

        // Massive sculpted torso + obsidian breastplate + molten rune core
        Mat4 torso = Mat4::translate({0, 2.08f + breathe * 1.8f, 0.05f}) * Mat4::rotateX(0.12f);
        push(PrimType::Icosphere, torso * Mat4::scale({1.44f, 1.28f, 0.94f}), skin, 0.0f, MAT_INST_FLESH);
        push(PrimType::BeveledBox, torso * Mat4::translate({0, 0.08f, 0.28f}) * Mat4::scale({1.06f, 0.88f, 0.44f}), obsidian, 0.0f, MAT_INST_METAL);
        push(PrimType::Icosphere, torso * Mat4::translate({0, 0.12f, 0.48f}) * Mat4::scale({0.46f, 0.52f, 0.22f}), runeGlow, 2.4f + tele * 1.6f, MAT_INST_ENERGY);

        // Obsidian pauldrons + shoulder spikes
        for (int side : {-1, 1}) {
            push(PrimType::BeveledBox, torso * Mat4::translate({side * 0.86f, 0.42f, 0}) * Mat4::rotateZ(-side * 0.28f) * Mat4::scale({0.58f, 0.52f, 0.64f}), obsidian, 0.0f, MAT_INST_METAL);
            push(PrimType::CurvedHorn, torso * Mat4::translate({side * 0.98f, 0.78f, 0}) * Mat4::rotateY(side < 0 ? PI : 0.0f) * Mat4::scale({0.26f, 0.52f, 0.26f}), obsidian, 0.0f, MAT_INST_METAL);
        }

        // Broad articulated demon wings
        for (int side : {-1, 1}) {
            Mat4 wPivot = torso * Mat4::translate({side * 0.42f, 0.36f, -0.38f}) * Mat4::rotateY(side * (-0.42f + wingFlap));
            push(PrimType::Blade, wPivot * Mat4::translate({side * 0.88f, 0.32f, -0.18f}) * Mat4::rotateZ(-side * 1.05f) * Mat4::scale({0.62f, 1.85f, 0.12f}), {0.22f, 0.05f, 0.08f}, 0.0f, MAT_INST_FLESH);
            push(PrimType::Blade, wPivot * Mat4::translate({side * 0.72f, -0.22f, -0.16f}) * Mat4::rotateZ(-side * 1.55f) * Mat4::scale({0.52f, 1.45f, 0.10f}), {0.18f, 0.04f, 0.07f}, 0.0f, MAT_INST_FLESH);
        }

        // Sculpted horned demon skull + twin massive curved horns + glowing eyes
        Mat4 head = torso * Mat4::translate({0, 0.82f, 0.14f}) * Mat4::rotateX(-0.10f);
        push(PrimType::Skull, head * Mat4::scale({0.62f, 0.66f, 0.64f}), skin, 0.0f, MAT_INST_FLESH);
        push(PrimType::CurvedHorn, head * Mat4::translate({-0.28f, 0.52f, -0.02f}) * Mat4::rotateY(PI) * Mat4::scale({0.46f, 1.02f, 0.46f}), obsidian, 0.0f, MAT_INST_BONE);
        push(PrimType::CurvedHorn, head * Mat4::translate({ 0.28f, 0.52f, -0.02f}) * Mat4::scale({0.46f, 1.02f, 0.46f}), obsidian, 0.0f, MAT_INST_BONE);
        push(PrimType::Icosphere, head * Mat4::translate({-0.11f, 0.04f, 0.26f}) * Mat4::scale({0.09f, 0.075f, 0.075f}), {1.0f, 0.88f, 0.25f}, 3.0f, MAT_INST_ENERGY);
        push(PrimType::Icosphere, head * Mat4::translate({ 0.11f, 0.04f, 0.26f}) * Mat4::scale({0.09f, 0.075f, 0.075f}), {1.0f, 0.88f, 0.25f}, 3.0f, MAT_INST_ENERGY);

        // Articulated arms & Spiked Hell-Mace
        Mat4 lArm = torso * Mat4::translate({-0.96f, 0.16f, 0.18f}) * Mat4::rotateX(-0.25f - armWindup);
        push(PrimType::Capsule, lArm * Mat4::translate({0, -0.34f, 0}) * Mat4::scale({0.34f, 0.72f, 0.34f}), skin, 0.0f, MAT_INST_FLESH);
        push(PrimType::Capsule, lArm * Mat4::translate({0, -0.82f, 0.14f}) * Mat4::rotateX(-0.45f) * Mat4::scale({0.30f, 0.68f, 0.30f}), obsidian, 0.0f, MAT_INST_METAL);

        Mat4 rArm = torso * Mat4::translate({0.96f, 0.16f, 0.18f}) * Mat4::rotateX(-0.45f - armWindup * 1.2f);
        push(PrimType::Capsule, rArm * Mat4::translate({0, -0.34f, 0}) * Mat4::scale({0.34f, 0.72f, 0.34f}), skin, 0.0f, MAT_INST_FLESH);
        push(PrimType::Capsule, rArm * Mat4::translate({0, -0.82f, 0.16f}) * Mat4::rotateX(-0.55f) * Mat4::scale({0.30f, 0.68f, 0.30f}), obsidian, 0.0f, MAT_INST_METAL);

        Mat4 mace = rArm * Mat4::translate({0.06f, -0.85f, 0.65f}) * Mat4::rotateX(0.95f);
        push(PrimType::Capsule, mace * Mat4::scale({0.14f, 2.35f, 0.14f}), obsidian, 0.0f, MAT_INST_METAL);
        push(PrimType::Icosphere, mace * Mat4::translate({0, 1.15f, 0}) * Mat4::scale({0.56f, 0.56f, 0.56f}), runeGlow, 2.0f + tele * 2.0f, MAT_INST_ENERGY);
        for (int f = 0; f < 4; ++f) {
            push(PrimType::Blade, mace * Mat4::translate({0, 1.15f, 0}) * Mat4::rotateY(f * PI * 0.5f) * Mat4::translate({0.28f, 0, 0}) * Mat4::rotateZ(-PI * 0.5f) * Mat4::scale({0.28f, 0.46f, 0.12f}), obsidian, 0.0f, MAT_INST_METAL);
        }
    }
}

void Renderer::appendViewmodelInstances(const PlayerState& pl, float time) {
    float bobX = std::cos(pl.bobPhase) * 0.022f * pl.bobAmount;
    float bobY = std::abs(std::sin(pl.bobPhase)) * -0.020f * pl.bobAmount;
    float idleBreath = std::sin(time * 2.2f) * 0.004f;
    float switchDrop = pl.weaponSwitchTimer * 1.6f;
    float recoilZ = pl.recoil * 0.11f;
    float recoilPitch = pl.recoil * 0.24f;

    Mat4 base = Mat4::translate({0.28f + bobX, -0.26f + bobY + idleBreath - switchDrop, -0.52f + recoilZ}) *
                Mat4::rotateX(recoilPitch);

    auto push = [&](PrimType pt, const Mat4& local, const Vec3& col, float emis = 0.0f, InstMat mat = MAT_INST_METAL) {
        vmBuckets_[static_cast<int>(pt)].push_back({base * local, {col.x, col.y, col.z, emis}, 0.0f, static_cast<float>(mat)});
    };

    if (pl.weapon == WeaponType::RunedMace) {
        float swingAng = 0.0f;
        float swingX = 0.0f;
        if (pl.swingTimer > 0.0f) {
            float s = std::sin((pl.swingTimer / 0.34f) * PI);
            swingAng = -s * 1.35f;
            swingX = -s * 0.32f;
        }
        base = base * Mat4::translate({swingX, 0.04f, 0.02f}) * Mat4::rotateZ(0.25f - swingAng * 0.6f) * Mat4::rotateX(swingAng);
        // Leather-wrapped haft, pommel, iron collar
        push(PrimType::Capsule, Mat4::translate({0, -0.08f, 0}) * Mat4::scale({0.044f, 0.56f, 0.044f}), {0.26f, 0.17f, 0.12f}, 0.0f, MAT_INST_WOOD);
        push(PrimType::Icosphere, Mat4::translate({0, -0.36f, 0}) * Mat4::scale({0.065f, 0.065f, 0.065f}), {0.42f, 0.42f, 0.48f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Torus, Mat4::translate({0, 0.12f, 0}) * Mat4::scale({0.085f, 0.06f, 0.085f}), {0.48f, 0.45f, 0.42f}, 0.0f, MAT_INST_METAL);
        // Glowing molten rune core + 6 forged iron flanges + crown spike
        push(PrimType::Icosphere, Mat4::translate({0, 0.25f, 0}) * Mat4::scale({0.115f, 0.165f, 0.115f}), {0.98f, 0.38f, 0.12f}, 1.9f + 0.3f * std::sin(time * 5.0f), MAT_INST_ENERGY);
        for (int f = 0; f < 6; ++f) {
            float ang = TWO_PI * f / 6.0f;
            push(PrimType::Blade, Mat4::translate({0, 0.25f, 0}) * Mat4::rotateY(ang) * Mat4::translate({0.068f, 0, 0}) * Mat4::rotateZ(-PI * 0.5f) * Mat4::scale({0.09f, 0.11f, 0.032f}), {0.42f, 0.44f, 0.50f}, 0.0f, MAT_INST_METAL);
        }
        push(PrimType::Cone, Mat4::translate({0, 0.39f, 0}) * Mat4::scale({0.07f, 0.14f, 0.07f}), {0.58f, 0.60f, 0.66f}, 0.0f, MAT_INST_METAL);
    } else if (pl.weapon == WeaponType::TwinShotgun) {
        float reloadTilt = (pl.reloadTimer > 0.0f) ? std::sin((pl.reloadTimer / 0.65f) * PI) * 0.68f : 0.0f;
        base = base * Mat4::rotateX(-reloadTilt);
        // Contoured walnut stock & grip
        push(PrimType::Capsule, Mat4::translate({0, -0.05f, 0.16f}) * Mat4::rotateX(PI * 0.46f) * Mat4::scale({0.085f, 0.34f, 0.105f}), {0.34f, 0.19f, 0.11f}, 0.0f, MAT_INST_WOOD);
        push(PrimType::Capsule, Mat4::translate({0, -0.02f, -0.18f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.082f, 0.22f, 0.065f}), {0.32f, 0.18f, 0.10f}, 0.0f, MAT_INST_WOOD);
        // Beveled blued-steel break-action receiver + twin hammers
        push(PrimType::BeveledBox, Mat4::translate({0, 0.01f, -0.03f}) * Mat4::scale({0.105f, 0.095f, 0.16f}), {0.26f, 0.27f, 0.32f}, 0.0f, MAT_INST_METAL);
        push(PrimType::CurvedHorn, Mat4::translate({-0.028f, 0.068f, 0.02f}) * Mat4::scale({0.022f, 0.048f, 0.026f}), {0.42f, 0.42f, 0.46f}, 0.0f, MAT_INST_METAL);
        push(PrimType::CurvedHorn, Mat4::translate({ 0.028f, 0.068f, 0.02f}) * Mat4::scale({0.022f, 0.048f, 0.026f}), {0.42f, 0.42f, 0.46f}, 0.0f, MAT_INST_METAL);
        // Twin blued-steel barrels + ventilated rib + brass bead sight
        push(PrimType::Cylinder, Mat4::translate({-0.028f, 0.032f, -0.29f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.046f, 0.48f, 0.046f}), {0.32f, 0.34f, 0.38f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Cylinder, Mat4::translate({ 0.028f, 0.032f, -0.29f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.046f, 0.48f, 0.046f}), {0.32f, 0.34f, 0.38f}, 0.0f, MAT_INST_METAL);
        push(PrimType::BeveledBox, Mat4::translate({0, 0.056f, -0.29f}) * Mat4::scale({0.018f, 0.012f, 0.46f}), {0.24f, 0.25f, 0.29f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Icosphere, Mat4::translate({0, 0.066f, -0.51f}) * Mat4::scale({0.012f, 0.012f, 0.012f}), {0.95f, 0.78f, 0.28f}, 0.4f, MAT_INST_METAL);

        if (pl.muzzleFlashTimer > 0.0f) {
            Vec4 mp = base * Vec4(0.0f, 0.035f, -0.56f, 1.0f);
            float fScale = 0.28f + 0.14f * (pl.muzzleFlashTimer / 0.09f);
            vmSprites_.push_back({{mp.x, mp.y, mp.z, fScale}, {1.0f, 0.76f, 0.28f, 1.0f}, {4.0f, 0.0f, time * 24.0f, 1.0f}});
        }
    } else if (pl.weapon == WeaponType::HellfireCrossbow) {
        // Sculpted wooden tiller & iron rail
        push(PrimType::BeveledBox, Mat4::translate({0, -0.01f, -0.08f}) * Mat4::scale({0.078f, 0.072f, 0.52f}), {0.28f, 0.18f, 0.14f}, 0.0f, MAT_INST_WOOD);
        push(PrimType::BeveledBox, Mat4::translate({0, 0.032f, -0.14f}) * Mat4::scale({0.044f, 0.018f, 0.42f}), {0.34f, 0.35f, 0.40f}, 0.0f, MAT_INST_METAL);
        // Curved forged recurve bow limbs
        push(PrimType::Blade, Mat4::translate({-0.16f, 0.015f, -0.30f}) * Mat4::rotateY(0.32f) * Mat4::rotateZ(PI * 0.5f) * Mat4::scale({0.055f, 0.30f, 0.04f}), {0.42f, 0.34f, 0.28f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Blade, Mat4::translate({ 0.16f, 0.015f, -0.30f}) * Mat4::rotateY(-0.32f) * Mat4::rotateZ(-PI * 0.5f) * Mat4::scale({0.055f, 0.30f, 0.04f}), {0.42f, 0.34f, 0.28f}, 0.0f, MAT_INST_METAL);
        // Loaded glowing hellfire bolt with tapered tip
        push(PrimType::Capsule, Mat4::translate({0, 0.052f, -0.18f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.018f, 0.34f, 0.018f}), {0.36f, 0.24f, 0.18f}, 0.0f, MAT_INST_WOOD);
        push(PrimType::Cone, Mat4::translate({0, 0.052f, -0.38f}) * Mat4::rotateX(-PI * 0.5f) * Mat4::scale({0.032f, 0.085f, 0.032f}), {1.0f, 0.48f, 0.12f}, 2.4f, MAT_INST_ENERGY);
        if (pl.muzzleFlashTimer > 0.0f) {
            Vec4 mp = base * Vec4(0.0f, 0.052f, -0.44f, 1.0f);
            vmSprites_.push_back({{mp.x, mp.y, mp.z, 0.22f}, {1.0f, 0.52f, 0.16f, 0.9f}, {4.0f, 0.0f, time * 19.0f, 1.0f}});
        }
    } else if (pl.weapon == WeaponType::ArcaneMortar) {
        // Ribbed bronze cannon barrel + iron reinforcement torus rings
        push(PrimType::Cylinder, Mat4::translate({0, 0.0f, -0.18f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.155f, 0.52f, 0.155f}), {0.42f, 0.32f, 0.22f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Torus, Mat4::translate({0, 0.0f, -0.04f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.19f, 0.19f, 0.16f}), {0.26f, 0.24f, 0.30f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Torus, Mat4::translate({0, 0.0f, -0.24f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.19f, 0.19f, 0.16f}), {0.26f, 0.24f, 0.30f}, 0.0f, MAT_INST_METAL);
        push(PrimType::Torus, Mat4::translate({0, 0.0f, -0.43f}) * Mat4::rotateX(PI * 0.5f) * Mat4::scale({0.21f, 0.21f, 0.18f}), {0.52f, 0.38f, 0.24f}, 0.0f, MAT_INST_METAL);
        // Levitating arcane core + counter-rotating gyro ring
        float pulse = 0.088f + 0.018f * std::sin(time * 7.0f);
        push(PrimType::Icosphere, Mat4::translate({0, 0.04f, -0.50f}) * Mat4::scale({pulse, pulse, pulse}), {0.72f, 0.35f, 1.0f}, 2.6f, MAT_INST_ENERGY);
        push(PrimType::Torus, Mat4::translate({0, 0.04f, -0.50f}) * Mat4::rotateY(time * 3.2f) * Mat4::rotateX(time * 2.1f) * Mat4::scale({0.16f, 0.16f, 0.16f}), {0.82f, 0.55f, 1.0f}, 1.2f, MAT_INST_ENERGY);
        if (pl.muzzleFlashTimer > 0.0f) {
            Vec4 mp = base * Vec4(0.0f, 0.04f, -0.54f, 1.0f);
            vmSprites_.push_back({{mp.x, mp.y, mp.z, 0.34f}, {0.72f, 0.35f, 1.0f, 1.0f}, {4.0f, 0.0f, time * 15.0f, 1.0f}});
        }
    }
}

// =============================================================================
// 2D VECTOR HUD & STROKE FONT
// =============================================================================

void Renderer::hudClear() {
    hudVerts_.clear();
}

void Renderer::hudQuad(float x, float y, float w, float h, const Vec4& col) {
    HudVertex a{x, y, col.x, col.y, col.z, col.w};
    HudVertex b{x + w, y, col.x, col.y, col.z, col.w};
    HudVertex c{x + w, y + h, col.x, col.y, col.z, col.w};
    HudVertex d{x, y + h, col.x, col.y, col.z, col.w};
    hudVerts_.push_back(a); hudVerts_.push_back(b); hudVerts_.push_back(c);
    hudVerts_.push_back(a); hudVerts_.push_back(c); hudVerts_.push_back(d);
}

void Renderer::hudLine(float x0, float y0, float x1, float y1, float thickness, const Vec4& col) {
    float dx = x1 - x0, dy = y1 - y0;
    float len = std::sqrt(dx * dx + dy * dy);
    if (len < 1e-4f) return;
    float nx = -dy / len * (thickness * 0.5f);
    float ny =  dx / len * (thickness * 0.5f);
    HudVertex a{x0 + nx, y0 + ny, col.x, col.y, col.z, col.w};
    HudVertex b{x1 + nx, y1 + ny, col.x, col.y, col.z, col.w};
    HudVertex c{x1 - nx, y1 - ny, col.x, col.y, col.z, col.w};
    HudVertex d{x0 - nx, y0 - ny, col.x, col.y, col.z, col.w};
    hudVerts_.push_back(a); hudVerts_.push_back(b); hudVerts_.push_back(c);
    hudVerts_.push_back(a); hudVerts_.push_back(c); hudVerts_.push_back(d);
}

static const char* glyphStrokes(char ch) {
    switch (std::toupper(static_cast<unsigned char>(ch))) {
        case 'A': return "06 20 20 46 14 34";
        case 'B': return "00 06 00 30 30 41 41 33 03 33 33 44 44 36 06 36";
        case 'C': return "41 30 30 10 10 01 01 05 05 16 16 36 36 45";
        case 'D': return "00 06 00 30 30 42 42 44 44 36 06 36";
        case 'E': return "40 00 00 06 06 46 03 33";
        case 'F': return "40 00 00 06 03 33";
        case 'G': return "41 30 30 10 10 01 01 05 05 16 16 36 36 45 45 43 23 43";
        case 'H': return "00 06 40 46 03 43";
        case 'I': return "10 30 20 26 16 36";
        case 'J': return "10 40 30 35 35 26 26 16 16 05";
        case 'K': return "00 06 40 03 03 46";
        case 'L': return "00 06 06 46";
        case 'M': return "06 00 00 23 23 40 40 46";
        case 'N': return "06 00 00 46 46 40";
        case 'O': return "10 30 30 41 41 45 45 36 36 16 16 05 05 01 01 10";
        case 'P': return "06 00 00 30 30 41 41 33 03 33";
        case 'Q': return "10 30 30 41 41 45 45 36 36 16 16 05 05 01 01 10 24 46";
        case 'R': return "06 00 00 30 30 41 41 33 03 33 23 46";
        case 'S': return "41 30 30 10 10 01 01 13 13 33 33 44 44 36 36 16 16 05";
        case 'T': return "00 40 20 26";
        case 'U': return "00 05 05 16 16 36 36 45 45 40";
        case 'V': return "00 26 26 40";
        case 'W': return "00 06 06 23 23 46 46 40";
        case 'X': return "00 46 40 06";
        case 'Y': return "00 23 40 23 23 26";
        case 'Z': return "00 40 40 06 06 46";
        case '0': return "10 30 30 41 41 45 45 36 36 16 16 05 05 01 01 10 15 31";
        case '1': return "11 20 20 26 16 36";
        case '2': return "01 10 10 30 30 41 41 42 42 06 06 46";
        case '3': return "01 10 10 30 30 41 41 33 23 33 33 44 44 36 36 16 16 05";
        case '4': return "00 03 03 43 30 36";
        case '5': return "40 00 00 03 03 33 33 44 44 36 36 16 16 05";
        case '6': return "30 10 10 01 01 05 05 16 16 36 36 45 45 33 03 33";
        case '7': return "00 40 40 16";
        case '8': return "10 30 30 41 41 33 33 13 13 01 01 10 13 04 04 16 16 36 36 44 44 33";
        case '9': return "43 13 13 02 02 10 10 30 30 41 41 45 45 36 36 16";
        case ':': return "21 22 24 25";
        case '/': return "40 06";
        case '-': return "03 43";
        case '!': return "20 24 25 26";
        case '&': return "46 02 02 10 10 20 20 31 31 04 04 16 16 36 36 44";
        default: return "";
    }
}

void Renderer::hudText(float x, float y, float scale, const std::string& text, const Vec4& col) {
    float cursorX = x;
    float thick = std::max(1.5f, scale * 0.65f);
    for (char ch : text) {
        if (ch == ' ') {
            cursorX += scale * 5.0f;
            continue;
        }
        const char* s = glyphStrokes(ch);
        while (*s) {
            while (*s == ' ') ++s;
            if (!s[0] || !s[1]) break;
            float x0 = cursorX + (s[0] - '0') * scale;
            float y0 = y + (s[1] - '0') * scale;
            s += 2;
            while (*s == ' ') ++s;
            if (!s[0] || !s[1]) break;
            float x1 = cursorX + (s[0] - '0') * scale;
            float y1 = y + (s[1] - '0') * scale;
            s += 2;
            hudLine(x0, y0, x1, y1, thick, col);
        }
        cursorX += scale * 5.5f;
    }
}

void Renderer::hudFlush(int width, int height) {
    if (hudVerts_.empty()) return;
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);

    Mat4 ortho = Mat4::ortho(0.0f, static_cast<float>(width), static_cast<float>(height), 0.0f, -1.0f, 1.0f);
    gl.UseProgram(progHud_);
    gl.UniformMatrix4fv(gl.GetUniformLocation(progHud_, "uOrtho"), 1, GL_FALSE, ortho.m);

    gl.BindVertexArray(hudVao_);
    gl.BindBuffer(GL_ARRAY_BUFFER, hudVbo_);
    gl.BufferData(GL_ARRAY_BUFFER, hudVerts_.size() * sizeof(HudVertex), hudVerts_.data(), GL_DYNAMIC_DRAW);
    glDrawArrays(GL_TRIANGLES, 0, static_cast<GLsizei>(hudVerts_.size()));

    glDisable(GL_BLEND);
}

void Renderer::buildHud(const Game& game, int w, int h) {
    const PlayerState& pl = game.player();
    const Dungeon& dung = game.dungeon();
    float cx = w * 0.5f;
    float cy = h * 0.5f;

    if (game.mode() == GameMode::Playing) {
        Vec4 chCol = (pl.hitMarkerTimer > 0.0f) ? Vec4(1.0f, 0.28f, 0.22f, 0.95f) : Vec4(0.95f, 0.90f, 0.78f, 0.85f);
        float gap = 5.0f + pl.recoil * 8.0f;
        hudLine(cx - gap - 7, cy, cx - gap, cy, 2.0f, chCol);
        hudLine(cx + gap, cy, cx + gap + 7, cy, 2.0f, chCol);
        hudLine(cx, cy - gap - 7, cx, cy - gap, 2.0f, chCol);
        hudLine(cx, cy + gap, cx, cy + gap + 7, 2.0f, chCol);
        if (pl.hitMarkerTimer > 0.0f) {
            float hm = 9.0f;
            hudLine(cx - hm, cy - hm, cx - 3, cy - 3, 2.2f, {1.0f, 0.3f, 0.2f, pl.hitMarkerTimer});
            hudLine(cx + hm, cy - hm, cx + 3, cy - 3, 2.2f, {1.0f, 0.3f, 0.2f, pl.hitMarkerTimer});
            hudLine(cx - hm, cy + hm, cx - 3, cy + 3, 2.2f, {1.0f, 0.3f, 0.2f, pl.hitMarkerTimer});
            hudLine(cx + hm, cy + hm, cx + 3, cy + 3, 2.2f, {1.0f, 0.3f, 0.2f, pl.hitMarkerTimer});
        }

        float bx = 22.0f, by = h - 102.0f;
        hudQuad(bx - 10, by - 10, 276, 94, {0.04f, 0.03f, 0.06f, 0.76f});
        hudText(bx, by, 2.1f, "HP", {0.95f, 0.35f, 0.30f, 1.0f});
        hudQuad(bx + 38, by + 1, 165, 14, {0.16f, 0.05f, 0.05f, 0.9f});
        hudQuad(bx + 38, by + 1, 165 * clampf(pl.hp / pl.maxHp, 0.0f, 1.0f), 14, {0.86f, 0.16f, 0.14f, 0.95f});
        hudText(bx + 210, by, 2.0f, std::to_string(static_cast<int>(std::ceil(pl.hp))), {0.96f, 0.88f, 0.84f, 1.0f});

        hudText(bx, by + 26, 2.1f, "AR", {0.35f, 0.72f, 0.95f, 1.0f});
        hudQuad(bx + 38, by + 27, 165, 14, {0.05f, 0.10f, 0.16f, 0.9f});
        hudQuad(bx + 38, by + 27, 165 * clampf(pl.armor / pl.maxArmor, 0.0f, 1.0f), 14, {0.22f, 0.64f, 0.92f, 0.95f});
        hudText(bx + 210, by + 26, 2.0f, std::to_string(static_cast<int>(std::ceil(pl.armor))), {0.80f, 0.92f, 0.98f, 1.0f});

        float dashReady = 1.0f - clampf(pl.dashCooldown / 1.15f, 0.0f, 1.0f);
        hudText(bx, by + 54, 1.7f, "DASH", {0.85f, 0.78f, 0.55f, 0.95f});
        hudQuad(bx + 54, by + 56, 110, 8, {0.12f, 0.10f, 0.14f, 0.9f});
        hudQuad(bx + 54, by + 56, 110 * dashReady, 8, dashReady >= 0.99f ? Vec4(0.95f, 0.78f, 0.25f, 0.95f) : Vec4(0.55f, 0.45f, 0.25f, 0.8f));

        if (pl.hasIronKey) {
            hudText(bx + 178, by + 54, 1.7f, "KEY", {1.0f, 0.86f, 0.26f, 1.0f});
        }

        const char* wepNames[4] = {"RUNED MACE", "TWIN SHOTGUN", "HELLFIRE XBOW", "ARCANE MORTAR"};
        int wIdx = static_cast<int>(pl.weapon);
        float rx = w - 280.0f, ry = h - 102.0f;
        hudQuad(rx - 10, ry - 10, 270, 94, {0.04f, 0.03f, 0.06f, 0.76f});
        hudText(rx, ry, 2.1f, wepNames[wIdx], {0.98f, 0.78f, 0.42f, 1.0f});

        std::string ammoStr = (pl.weapon == WeaponType::RunedMace)
                              ? "MELEE"
                              : ("AMMO " + std::to_string(pl.ammo[wIdx]));
        if (pl.weapon == WeaponType::TwinShotgun && pl.reloadTimer > 0.0f) ammoStr = "RELOADING";
        hudText(rx, ry + 28, 2.3f, ammoStr, {0.95f, 0.92f, 0.88f, 1.0f});

        for (int s = 0; s < 4; ++s) {
            float sx = rx + s * 62.0f;
            bool sel = (s == wIdx);
            hudQuad(sx, ry + 58, 52, 18, sel ? Vec4(0.85f, 0.42f, 0.14f, 0.85f) : Vec4(0.12f, 0.10f, 0.16f, 0.8f));
            hudText(sx + 18, ry + 61, 1.8f, std::to_string(s + 1), sel ? Vec4(1, 1, 1, 1) : Vec4(0.65f, 0.62f, 0.68f, 0.9f));
        }

        hudQuad(14, 14, 240, 48, {0.04f, 0.03f, 0.06f, 0.68f});
        hudText(24, 22, 1.8f, "KILLS " + std::to_string(game.totalKills()) +
                              "  FOES " + std::to_string(game.activeEnemyCount()), {0.92f, 0.86f, 0.76f, 0.95f});
        if (pl.currentSector >= 0 && pl.currentSector < static_cast<int>(dung.sectors().size())) {
            hudText(24, 42, 1.5f, dung.sectors()[pl.currentSector].name, {0.72f, 0.68f, 0.78f, 0.9f});
        }

        float mapSize = 144.0f;
        float mx = w - mapSize - 18.0f;
        float my = 18.0f;
        hudQuad(mx - 4, my - 4, mapSize + 8, mapSize + 8, {0.03f, 0.02f, 0.05f, 0.78f});
        float cellPx = mapSize / GRID_W;
        for (int gz = 0; gz < GRID_H; ++gz) {
            for (int gx = 0; gx < GRID_W; ++gx) {
                const Cell& c = dung.cell(gx, gz);
                if (c.type == CellType::Solid) continue;
                if (c.type == CellType::SecretWall && !dung.isSecretOpen()) continue;
                Vec4 col(0.26f, 0.25f, 0.32f, 0.85f);
                if (c.type == CellType::Lava) col = {0.88f, 0.28f, 0.08f, 0.9f};
                else if (c.type == CellType::LockedGate && !dung.isGateOpen()) col = {0.95f, 0.78f, 0.20f, 0.95f};
                else if (c.type == CellType::Pillar) col = {0.12f, 0.11f, 0.15f, 0.9f};
                hudQuad(mx + gx * cellPx, my + gz * cellPx, cellPx + 0.5f, cellPx + 0.5f, col);
            }
        }
        for (int i = 0; i < MAX_ENEMIES; ++i) {
            const Enemy& e = game.enemies()[i];
            if (!e.active) continue;
            float ex = mx + (e.pos.x / CELL_SIZE) * cellPx;
            float ez = my + (e.pos.z / CELL_SIZE) * cellPx;
            float sz = (e.type == SpawnEnemyType::PitFiend) ? 5.5f : 3.2f;
            hudQuad(ex - sz * 0.5f, ez - sz * 0.5f, sz, sz, {1.0f, 0.22f, 0.16f, 0.95f});
        }
        float px = mx + (pl.pos.x / CELL_SIZE) * cellPx;
        float pz = my + (pl.pos.z / CELL_SIZE) * cellPx;
        Vec3 pf = pl.forwardXZ();
        hudQuad(px - 2.5f, pz - 2.5f, 5.0f, 5.0f, {0.32f, 0.95f, 0.48f, 1.0f});
        hudLine(px, pz, px + pf.x * 8.0f, pz + pf.z * 8.0f, 1.8f, {0.32f, 0.95f, 0.48f, 1.0f});
        hudText(mx + mapSize * 0.5f - 4, my + 2, 1.4f, "N", {0.9f, 0.85f, 0.7f, 0.8f});

        const Enemy* boss = game.activeBoss();
        if (boss) {
            float bw = std::min(460.0f, w * 0.45f);
            float bbx = cx - bw * 0.5f;
            float bby = 74.0f;
            std::string bName = boss->enraged ? "HORNED PIT FIEND - ENRAGED" : "HORNED PIT FIEND";
            hudText(cx - bName.size() * 5.5f * 2.0f * 0.5f, bby - 20, 2.0f, bName, {1.0f, 0.42f, 0.18f, 1.0f});
            hudQuad(bbx - 3, bby - 3, bw + 6, 18, {0.06f, 0.02f, 0.03f, 0.85f});
            hudQuad(bbx, bby, bw * clampf(boss->hp / boss->maxHp, 0.0f, 1.0f), 12, {0.95f, 0.22f, 0.12f, 0.98f});
        }

        if (game.statusBannerTimer() > 0.0f && !game.statusBanner().empty()) {
            float alpha = clampf(game.statusBannerTimer(), 0.0f, 1.0f);
            float scale = 2.8f;
            float tw = game.statusBanner().size() * scale * 5.5f;
            hudText(cx - tw * 0.5f, 28.0f, scale, game.statusBanner(), {0.98f, 0.86f, 0.58f, alpha});
        }
    } else if (game.mode() == GameMode::Title) {
        hudQuad(0, 0, static_cast<float>(w), static_cast<float>(h), {0.03f, 0.02f, 0.05f, 0.74f});
        std::string title = "CRYPTS OF ASH & IRON";
        hudText(cx - title.size() * 5.5f * 4.8f * 0.5f, cy - 110, 4.8f, title, {0.96f, 0.48f, 0.16f, 1.0f});
        std::string sub = "PRESS ENTER OR CLICK TO DESCEND";
        hudText(cx - sub.size() * 5.5f * 2.4f * 0.5f, cy - 10, 2.4f, sub, {0.94f, 0.90f, 0.82f, 0.98f});
        std::string ctrl1 = "WASD MOVE  SPACE JUMP  SHIFT DASH  LMB FIRE";
        hudText(cx - ctrl1.size() * 5.5f * 1.7f * 0.5f, cy + 56, 1.7f, ctrl1, {0.72f, 0.68f, 0.76f, 0.9f});
        std::string ctrl2 = "1-4 WEAPONS  R RELOAD  E INTERACT  ESC PAUSE";
        hudText(cx - ctrl2.size() * 5.5f * 1.7f * 0.5f, cy + 84, 1.7f, ctrl2, {0.72f, 0.68f, 0.76f, 0.9f});
    } else if (game.mode() == GameMode::Paused) {
        hudQuad(0, 0, static_cast<float>(w), static_cast<float>(h), {0.02f, 0.02f, 0.04f, 0.68f});
        std::string txt = "PAUSED - ESC OR ENTER TO RESUME";
        hudText(cx - txt.size() * 5.5f * 2.6f * 0.5f, cy - 14, 2.6f, txt, {0.95f, 0.88f, 0.72f, 1.0f});
    } else if (game.mode() == GameMode::Dead) {
        hudQuad(0, 0, static_cast<float>(w), static_cast<float>(h), {0.16f, 0.02f, 0.02f, 0.78f});
        std::string txt = "YOU HAVE FALLEN";
        hudText(cx - txt.size() * 5.5f * 4.6f * 0.5f, cy - 60, 4.6f, txt, {0.96f, 0.22f, 0.16f, 1.0f});
        std::string sub = "PRESS ENTER OR R TO RISE AGAIN";
        hudText(cx - sub.size() * 5.5f * 2.3f * 0.5f, cy + 20, 2.3f, sub, {0.94f, 0.86f, 0.80f, 0.95f});
    } else if (game.mode() == GameMode::Victory) {
        hudQuad(0, 0, static_cast<float>(w), static_cast<float>(h), {0.04f, 0.06f, 0.04f, 0.78f});
        std::string txt = "PIT FIEND SLAIN - VICTORY!";
        hudText(cx - txt.size() * 5.5f * 4.0f * 0.5f, cy - 68, 4.0f, txt, {1.0f, 0.82f, 0.26f, 1.0f});
        std::string stats = "TOTAL KILLS: " + std::to_string(game.totalKills());
        hudText(cx - stats.size() * 5.5f * 2.4f * 0.5f, cy + 4, 2.4f, stats, {0.92f, 0.94f, 0.88f, 0.95f});
        std::string sub = "PRESS ENTER OR R TO PLAY AGAIN";
        hudText(cx - sub.size() * 5.5f * 2.1f * 0.5f, cy + 54, 2.1f, sub, {0.82f, 0.80f, 0.76f, 0.92f});
    }
}

} // namespace dfps
