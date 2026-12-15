#pragma once

namespace dfps {

constexpr const char* WORLD_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in float aMatId;
layout(location = 3) in float aAO;

uniform mat4 uViewProj;
uniform mat4 uLightSpace;

out vec3 vWorldPos;
out vec3 vNormal;
out float vMatId;
out float vAO;
out vec4 vLightSpacePos;

void main() {
    vWorldPos = aPos;
    vNormal = normalize(aNormal);
    vMatId = aMatId;
    vAO = aAO;
    vLightSpacePos = uLightSpace * vec4(aPos, 1.0);
    gl_Position = uViewProj * vec4(aPos, 1.0);
}
)GLSL";

constexpr const char* WORLD_FRAG_SRC = R"GLSL(
#version 330 core
in vec3 vWorldPos;
in vec3 vNormal;
in float vMatId;
in float vAO;
in vec4 vLightSpacePos;

out vec4 FragColor;

uniform sampler2D uNoiseTex;
uniform sampler2D uShadowMap;
uniform vec3 uCamPos;
uniform float uTime;
uniform int uNumLights;
uniform vec4 uLightPosRad[16]; // xyz = pos, w = radius
uniform vec4 uLightColInt[16]; // rgb = color, w = intensity
uniform int uEnableShadows;

vec4 sampleTriplanar(vec3 p, vec3 n, float scale) {
    vec3 w = pow(abs(n), vec3(4.0));
    w /= max(w.x + w.y + w.z, 0.0001);
    vec4 cx = texture(uNoiseTex, p.zy * scale);
    vec4 cy = texture(uNoiseTex, p.xz * scale);
    vec4 cz = texture(uNoiseTex, p.xy * scale);
    return cx * w.x + cy * w.y + cz * w.z;
}

float calcShadow(vec4 lsPos, vec3 n, vec3 lightDir) {
    if (uEnableShadows == 0) return 1.0;
    vec3 proj = lsPos.xyz / lsPos.w;
    proj = proj * 0.5 + 0.5;
    if (proj.z > 1.0 || proj.x < 0.0 || proj.x > 1.0 || proj.y < 0.0 || proj.y > 1.0)
        return 1.0;
    float bias = max(0.0025 * (1.0 - dot(n, lightDir)), 0.0008);
    float shadow = 0.0;
    vec2 texelSize = 1.0 / vec2(textureSize(uShadowMap, 0));
    for (int x = -1; x <= 1; ++x) {
        for (int y = -1; y <= 1; ++y) {
            float pcfDepth = texture(uShadowMap, proj.xy + vec2(x, y) * texelSize).r;
            shadow += (proj.z - bias > pcfDepth) ? 0.38 : 1.0;
        }
    }
    return shadow / 9.0;
}

void main() {
    vec3 N = normalize(vNormal);
    vec4 nLow  = sampleTriplanar(vWorldPos, N, 0.14);
    vec4 nMid  = sampleTriplanar(vWorldPos, N, 0.42);
    vec4 nHigh = sampleTriplanar(vWorldPos, N, 1.35);

    int mat = int(vMatId + 0.5);
    vec3 albedo = vec3(0.28, 0.27, 0.29);
    vec3 emissive = vec3(0.0);
    float specStrength = 0.14;

    // Subtle procedural bump perturbation for stonework depth
    vec3 bumpGrad = vec3(
        sampleTriplanar(vWorldPos + vec3(0.05, 0.0, 0.0), N, 0.55).g - nMid.g,
        sampleTriplanar(vWorldPos + vec3(0.0, 0.05, 0.0), N, 0.55).g - nMid.g,
        sampleTriplanar(vWorldPos + vec3(0.0, 0.0, 0.05), N, 0.55).g - nMid.g
    );
    vec3 bN = normalize(N - bumpGrad * 0.28);

    if (mat == 0) {
        // Weathered Stone Brick
        vec2 uv = (abs(N.y) > 0.5) ? vWorldPos.xz : ((abs(N.x) > 0.5) ? vWorldPos.zy : vWorldPos.xy);
        float row = floor(uv.y * 2.1);
        float bx = fract(uv.x * 1.15 + mod(row, 2.0) * 0.5);
        float by = fract(uv.y * 2.1);
        float mortar = smoothstep(0.04, 0.08, bx) * smoothstep(0.04, 0.08, 1.0 - bx)
                     * smoothstep(0.06, 0.12, by) * smoothstep(0.06, 0.12, 1.0 - by);
        vec3 stone = mix(vec3(0.22, 0.21, 0.23), vec3(0.38, 0.35, 0.33), nMid.r * 0.7 + nHigh.g * 0.3);
        float grime = smoothstep(0.0, 1.4, vWorldPos.y);
        stone *= mix(0.62, 1.0, grime);
        albedo = mix(vec3(0.09, 0.08, 0.09), stone, mortar);
    } else if (mat == 1) {
        // Cracked Flagstones
        vec2 uv = vWorldPos.xz * 0.85;
        vec2 cell = fract(uv);
        float edge = smoothstep(0.03, 0.07, cell.x) * smoothstep(0.03, 0.07, 1.0 - cell.x)
                   * smoothstep(0.03, 0.07, cell.y) * smoothstep(0.03, 0.07, 1.0 - cell.y);
        float crack = smoothstep(0.16, 0.22, nMid.b);
        vec3 flag = mix(vec3(0.18, 0.18, 0.20), vec3(0.32, 0.30, 0.29), nLow.r * 0.6 + nHigh.r * 0.4);
        albedo = flag * mix(0.45, 1.0, edge * crack);
        specStrength = 0.25 * nLow.g;
    } else if (mat == 2) {
        // Damp Moss Stone
        vec3 baseStone = mix(vec3(0.17, 0.19, 0.17), vec3(0.30, 0.29, 0.27), nMid.r);
        float mossMask = smoothstep(0.42, 0.72, nLow.g * 0.75 + nMid.r * 0.35) * smoothstep(2.8, 0.2, vWorldPos.y);
        vec3 mossCol = mix(vec3(0.09, 0.22, 0.08), vec3(0.19, 0.36, 0.12), nHigh.r);
        albedo = mix(baseStone, mossCol, clamp(mossMask, 0.0, 0.88));
        specStrength = mix(0.30, 0.08, mossMask);
    } else if (mat == 3) {
        // Iron Grate
        albedo = mix(vec3(0.12, 0.12, 0.14), vec3(0.24, 0.22, 0.26), nHigh.r);
        specStrength = 0.48;
    } else if (mat == 4) {
        // Glowing Flowing Lava
        vec2 flowUV1 = vWorldPos.xz * 0.16 + vec2(uTime * 0.04, -uTime * 0.03);
        vec2 flowUV2 = vWorldPos.xz * 0.32 + vec2(-uTime * 0.05, uTime * 0.06);
        float l1 = texture(uNoiseTex, flowUV1).r;
        float l2 = texture(uNoiseTex, flowUV2).g;
        float heat = clamp(l1 * 0.6 + l2 * 0.65, 0.0, 1.0);
        albedo = vec3(0.10, 0.04, 0.02);
        vec3 magma = mix(vec3(0.65, 0.10, 0.02), vec3(1.0, 0.62, 0.12), smoothstep(0.35, 0.85, heat));
        magma = mix(magma, vec3(1.0, 0.95, 0.55), smoothstep(0.82, 0.98, heat));
        emissive = magma * (1.35 + 0.25 * sin(uTime * 2.5 + l1 * 6.0));
        bN = N;
    } else if (mat == 5) {
        // Dark Vaulted Slate
        albedo = mix(vec3(0.11, 0.11, 0.14), vec3(0.20, 0.19, 0.23), nMid.r * 0.6 + nHigh.g * 0.4);
    } else if (mat == 6) {
        // Runed Obsidian / Arena Stone
        vec3 obs = mix(vec3(0.12, 0.11, 0.15), vec3(0.22, 0.19, 0.26), nMid.r);
        float runeBand = smoothstep(0.08, 0.0, abs(fract(vWorldPos.y * 0.45) - 0.5));
        float runeGly = smoothstep(0.62, 0.72, nHigh.b);
        float pulse = 0.65 + 0.35 * sin(uTime * 2.2 + vWorldPos.x * 0.5 + vWorldPos.z * 0.5);
        albedo = obs;
        emissive = vec3(0.95, 0.28, 0.12) * runeBand * runeGly * pulse * 1.4;
        specStrength = 0.32;
    } else {
        // Secret Cracked Wall (subtle arcane glint)
        albedo = mix(vec3(0.20, 0.19, 0.24), vec3(0.34, 0.30, 0.38), nMid.r);
        float crackGlow = smoothstep(0.75, 0.90, nMid.b);
        emissive = vec3(0.45, 0.22, 0.85) * crackGlow * (0.5 + 0.3 * sin(uTime * 3.0));
    }

    vec3 V = normalize(uCamPos - vWorldPos);
    vec3 dirLight = normalize(vec3(0.32, 0.88, 0.35));
    float shadow = calcShadow(vLightSpacePos, N, dirLight);

    // Subtle cold cavern ambient + directional shadow fill
    vec3 lighting = vec3(0.11, 0.10, 0.14) * vAO;
    float ndl = max(dot(bN, dirLight), 0.0);
    lighting += vec3(0.16, 0.14, 0.18) * ndl * shadow * vAO;

    // Dynamic flickering point lights
    for (int i = 0; i < uNumLights; ++i) {
        vec3 Lvec = uLightPosRad[i].xyz - vWorldPos;
        float dist = length(Lvec);
        float rad = uLightPosRad[i].w;
        if (dist < rad) {
            vec3 L = Lvec / max(dist, 0.001);
            float att = clamp(1.0 - dist / rad, 0.0, 1.0);
            att = att * att * uLightColInt[i].w;
            float diff = max(dot(bN, L), 0.0);
            vec3 H = normalize(L + V);
            float spec = pow(max(dot(bN, H), 0.0), 28.0) * specStrength;
            lighting += uLightColInt[i].rgb * (diff + spec) * att;
        }
    }

    vec3 color = albedo * lighting + emissive;

    // Atmospheric cavern distance fog
    float camDist = length(uCamPos - vWorldPos);
    float fogFactor = 1.0 - exp(-pow(camDist * 0.032, 1.55));
    vec3 fogColor = vec3(0.035, 0.030, 0.045);
    color = mix(color, fogColor, clamp(fogFactor, 0.0, 0.94));

    FragColor = vec4(color, 1.0);
}
)GLSL";

constexpr const char* INSTANCED_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in mat4 aModel;      // locations 2, 3, 4, 5
layout(location = 6) in vec4 aColor;      // rgb = color, a = emissive
layout(location = 7) in vec2 aExtra;      // x = hit flash 0..1, y = material id 0..5

uniform mat4 uViewProj;
uniform mat4 uLightSpace;

out vec3 vWorldPos;
out vec3 vLocalPos;
out vec3 vNormal;
out vec4 vColor;
out float vFlash;
out float vMatId;
out vec4 vLightSpacePos;

void main() {
    vec4 wp = aModel * vec4(aPos, 1.0);
    vWorldPos = wp.xyz;
    vLocalPos = aPos;
    mat3 normMat = transpose(inverse(mat3(aModel)));
    vNormal = normalize(normMat * aNormal);
    vColor = aColor;
    vFlash = aExtra.x;
    vMatId = aExtra.y;
    vLightSpacePos = uLightSpace * wp;
    gl_Position = uViewProj * wp;
}
)GLSL";

constexpr const char* INSTANCED_FRAG_SRC = R"GLSL(
#version 330 core
in vec3 vWorldPos;
in vec3 vLocalPos;
in vec3 vNormal;
in vec4 vColor;
in float vFlash;
in float vMatId;
in vec4 vLightSpacePos;

out vec4 FragColor;

uniform sampler2D uNoiseTex;
uniform sampler2D uShadowMap;
uniform vec3 uCamPos;
uniform float uTime;
uniform int uNumLights;
uniform vec4 uLightPosRad[16];
uniform vec4 uLightColInt[16];
uniform int uIsViewmodel;
uniform int uEnableShadows;

vec4 sampleTriplanar(vec3 p, vec3 n, float scale) {
    vec3 w = pow(abs(n), vec3(4.0));
    w /= max(w.x + w.y + w.z, 0.0001);
    vec4 cx = texture(uNoiseTex, p.zy * scale);
    vec4 cy = texture(uNoiseTex, p.xz * scale);
    vec4 cz = texture(uNoiseTex, p.xy * scale);
    return cx * w.x + cy * w.y + cz * w.z;
}

float calcShadow(vec4 lsPos, vec3 n, vec3 lightDir) {
    if (uEnableShadows == 0 || uIsViewmodel == 1) return 1.0;
    vec3 proj = lsPos.xyz / lsPos.w;
    proj = proj * 0.5 + 0.5;
    if (proj.z > 1.0 || proj.x < 0.0 || proj.x > 1.0 || proj.y < 0.0 || proj.y > 1.0)
        return 1.0;
    float bias = max(0.003 * (1.0 - dot(n, lightDir)), 0.001);
    float shadow = 0.0;
    vec2 texelSize = 1.0 / vec2(textureSize(uShadowMap, 0));
    for (int x = -1; x <= 1; ++x) {
        for (int y = -1; y <= 1; ++y) {
            float pcfDepth = texture(uShadowMap, proj.xy + vec2(x, y) * texelSize).r;
            shadow += (proj.z - bias > pcfDepth) ? 0.45 : 1.0;
        }
    }
    return shadow / 9.0;
}

void main() {
    vec3 N = normalize(vNormal);
    vec3 V = normalize(uCamPos - vWorldPos);
    int mat = int(vMatId + 0.5);

    // Use object-space coords for viewmodels and enemies so textures stay anchored to moving parts
    vec3 samplePos = (uIsViewmodel == 1) ? (vLocalPos * 2.2) : (vWorldPos * 0.55 + vLocalPos * 1.15);
    vec4 nLo = sampleTriplanar(samplePos, N, 0.45);
    vec4 nHi = sampleTriplanar(samplePos, N, 1.85);

    // Finite-difference procedural bump normal
    vec3 grad = vec3(
        sampleTriplanar(samplePos + vec3(0.04, 0.0, 0.0), N, 1.35).g - nHi.g,
        sampleTriplanar(samplePos + vec3(0.0, 0.04, 0.0), N, 1.35).g - nHi.g,
        sampleTriplanar(samplePos + vec3(0.0, 0.0, 0.04), N, 1.35).g - nHi.g
    );

    vec3 albedo = vColor.rgb;
    vec3 emissive = vColor.rgb * vColor.a;
    float specPow = 28.0;
    float specStr = 0.22;
    float metallic = 0.0;
    float wrapDiff = 0.0;
    float bumpAmt = 0.22;
    vec3 rimTint = vec3(0.24, 0.26, 0.36);

    if (mat == 0) {
        // Weathered Stone / Masonry
        float cracks = smoothstep(0.18, 0.32, nLo.b);
        albedo *= mix(0.68, 1.16, nLo.r * 0.55 + nHi.g * 0.45) * mix(0.58, 1.0, cracks);
        specPow = 20.0;
        specStr = 0.14;
        bumpAmt = 0.34;
    } else if (mat == 1) {
        // Organic Bone / Ivory / Chitin
        float pores = mix(0.82, 1.12, nHi.g);
        float age = mix(0.86, 1.06, nLo.r);
        albedo *= pores * age;
        albedo = mix(albedo * vec3(0.86, 0.80, 0.70), albedo, smoothstep(-0.5, 0.5, vLocalPos.y));
        specPow = 32.0;
        specStr = 0.24;
        wrapDiff = 0.22;
        bumpAmt = 0.20;
        rimTint = vec3(0.36, 0.32, 0.28);
    } else if (mat == 2) {
        // Flesh / Hide / Demon Skin (subsurface wrap + damp specular + veins)
        float veins = smoothstep(0.55, 0.85, nHi.b);
        albedo *= mix(0.76, 1.18, nLo.g * 0.65 + nHi.r * 0.35);
        albedo = mix(albedo, albedo * vec3(1.18, 0.72, 0.68), veins * 0.35);
        specPow = 38.0;
        specStr = 0.32;
        wrapDiff = 0.32;
        bumpAmt = 0.28;
        rimTint = vec3(0.42, 0.20, 0.18);
    } else if (mat == 3) {
        // Forged Iron / Steel / Bronze (high specular, metallic Fresnel, brushed grain)
        float hammer = mix(0.78, 1.22, nHi.r * 0.6 + nLo.g * 0.4);
        albedo *= hammer;
        specPow = 72.0;
        specStr = 0.72;
        metallic = 0.75;
        bumpAmt = 0.16;
        rimTint = mix(vec3(0.45, 0.48, 0.56), albedo * 1.4, 0.5);
    } else if (mat == 4) {
        // Dark Wood / Leather
        float grain = texture(uNoiseTex, vec2(vLocalPos.x * 3.5 + nLo.r * 0.4, vLocalPos.y * 0.6 + vLocalPos.z * 0.6)).g;
        albedo *= mix(0.72, 1.16, grain);
        specPow = 24.0;
        specStr = 0.18;
        bumpAmt = 0.24;
        rimTint = vec3(0.28, 0.22, 0.18);
    } else {
        // Emissive Energy / Magma / Arcane Core
        float turb = texture(uNoiseTex, samplePos.xy * 0.75 + vec2(uTime * 0.35, -uTime * 0.28)).g;
        float core = 0.75 + 0.55 * turb;
        emissive = vColor.rgb * max(vColor.a, 0.8) * core;
        albedo *= 0.4;
        bumpAmt = 0.0;
    }

    vec3 bN = normalize(N - grad * bumpAmt);
    float fresnel = pow(1.0 - max(dot(bN, V), 0.0), 3.0);

    vec3 dirLight = normalize(vec3(0.32, 0.88, 0.35));
    float shadow = calcShadow(vLightSpacePos, N, dirLight);
    float ndl = max((dot(bN, dirLight) + wrapDiff) / (1.0 + wrapDiff), 0.0);

    // Hemisphere cavern ambient (warm floor bounce + cool ceiling)
    vec3 hemiAmb = mix(vec3(0.14, 0.10, 0.10), vec3(0.18, 0.19, 0.26), bN.y * 0.5 + 0.5);
    vec3 diffuseAccum = hemiAmb + vec3(0.28, 0.25, 0.24) * ndl * shadow;
    vec3 specAccum = vec3(0.0);

    if (uIsViewmodel == 1) {
        vec3 vmFillDir = normalize(vec3(-0.35, 0.55, 0.75));
        float vmNdl = max(dot(bN, vmFillDir), 0.0);
        diffuseAccum += vec3(0.22, 0.20, 0.20) * vmNdl;
        vec3 vmH = normalize(vmFillDir + V);
        specAccum += vec3(0.24, 0.22, 0.22) * pow(max(dot(bN, vmH), 0.0), specPow) * specStr;
    }

    for (int i = 0; i < uNumLights; ++i) {
        vec3 Lvec = uLightPosRad[i].xyz - vWorldPos;
        float dist = length(Lvec);
        float rad = uLightPosRad[i].w;
        if (dist < rad) {
            vec3 L = Lvec / max(dist, 0.001);
            float att = clamp(1.0 - dist / rad, 0.0, 1.0);
            att = att * att * uLightColInt[i].w;
            float diff = max((dot(bN, L) + wrapDiff) / (1.0 + wrapDiff), 0.0);
            vec3 H = normalize(L + V);
            float spec = pow(max(dot(bN, H), 0.0), specPow) * specStr;
            diffuseAccum += uLightColInt[i].rgb * diff * att;
            specAccum += uLightColInt[i].rgb * spec * att;
        }
    }

    vec3 specColor = mix(vec3(1.0), albedo * 1.4 + vec3(0.15), metallic);
    vec3 color = albedo * diffuseAccum * (1.0 - metallic * 0.35)
               + specAccum * specColor
               + rimTint * fresnel * (0.28 + 0.45 * metallic)
               + emissive;

    // Hit flash
    color = mix(color, vec3(1.0, 0.90, 0.80) * 1.65, clamp(vFlash, 0.0, 1.0));

    if (uIsViewmodel == 0) {
        float camDist = length(uCamPos - vWorldPos);
        float fogFactor = 1.0 - exp(-pow(camDist * 0.032, 1.55));
        vec3 fogColor = vec3(0.035, 0.030, 0.045);
        color = mix(color, fogColor, clamp(fogFactor, 0.0, 0.94));
    }

    FragColor = vec4(color, 1.0);
}
)GLSL";

constexpr const char* SPRITE_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec2 aQuadPos;      // -0.5..0.5
layout(location = 1) in vec2 aUV;           // 0..1
layout(location = 2) in vec4 aWorldPosSize; // xyz = center, w = size
layout(location = 3) in vec4 aColorAlpha;   // rgb = color, a = intensity/alpha
layout(location = 4) in vec4 aParams;       // x = type, y = ageFrac, z = rot, w = aspect

uniform mat4 uViewProj;
uniform vec3 uCamRight;
uniform vec3 uCamUp;

out vec2 vUV;
out vec3 vWorldPos;
out vec4 vColorAlpha;
out vec4 vParams;

void main() {
    float c = cos(aParams.z);
    float s = sin(aParams.z);
    vec2 rp = vec2(aQuadPos.x * c - aQuadPos.y * s,
                   aQuadPos.x * s + aQuadPos.y * c);
    vec2 scaled = vec2(rp.x * aWorldPosSize.w * aParams.w, rp.y * aWorldPosSize.w);
    vec3 wp = aWorldPosSize.xyz + uCamRight * scaled.x + uCamUp * scaled.y;

    vUV = aUV;
    vWorldPos = wp;
    vColorAlpha = aColorAlpha;
    vParams = aParams;
    gl_Position = uViewProj * vec4(wp, 1.0);
}
)GLSL";

constexpr const char* SPRITE_FRAG_SRC = R"GLSL(
#version 330 core
in vec2 vUV;
in vec3 vWorldPos;
in vec4 vColorAlpha;
in vec4 vParams;

out vec4 FragColor;

uniform sampler2D uNoiseTex;
uniform vec3 uCamPos;
uniform float uTime;
uniform int uIsViewmodel;

void main() {
    vec2 p = vUV * 2.0 - 1.0;
    float r = length(p);
    int stype = int(vParams.x + 0.5);
    float age = vParams.y; // 0 = freshly spawned, 1 = dying

    vec3 col = vColorAlpha.rgb;
    float alpha = 0.0;

    if (stype == 0) {
        // Soft glowing ember / spark
        if (r > 1.0) discard;
        float core = exp(-r * r * 14.0);
        float halo = exp(-r * r * 3.8);
        col = mix(vColorAlpha.rgb, vec3(1.0, 0.96, 0.85), core * 0.85) * (1.2 + vColorAlpha.a * 1.4);
        alpha = halo * clamp(vColorAlpha.a, 0.0, 1.0);
    } else if (stype == 1) {
        // Wispy billowing smoke / dust
        if (r > 1.0) discard;
        vec2 nuv = vUV * 0.9 + vec2(vParams.z * 0.3, -age * 0.35);
        float n1 = texture(uNoiseTex, nuv).g;
        float n2 = texture(uNoiseTex, nuv * 2.1 + vec2(0.37, -age * 0.5)).r;
        float wisp = smoothstep(0.22, 0.82, n1 * 0.65 + n2 * 0.35);
        float radial = smoothstep(1.0, 0.15, r);
        alpha = radial * wisp * vColorAlpha.a * 0.65;
        col = vColorAlpha.rgb * (0.65 + 0.35 * n1);
    } else if (stype == 2) {
        // Animated rising torch flame tongue
        float y = vUV.y; // 0 = base, 1 = tip
        float wobble = sin(uTime * 11.0 + y * 5.5 + vParams.z * 6.0) * 0.14 * y;
        float x = (vUV.x - 0.5) * 2.0 + wobble;
        float n = texture(uNoiseTex, vec2(vUV.x * 1.1 + vParams.z, vUV.y * 0.85 - uTime * 1.85)).g;
        float width = mix(0.68, 0.06, pow(y, 0.85)) + (n - 0.5) * 0.38;
        float shape = smoothstep(width, width * 0.18, abs(x)) * smoothstep(0.0, 0.14, y) * smoothstep(1.0, 0.25, y);
        float core = smoothstep(width * 0.55, 0.0, abs(x)) * smoothstep(0.75, 0.12, y);
        vec3 outerCol = vColorAlpha.rgb;
        vec3 innerCol = mix(outerCol * 1.5, vec3(1.0, 0.95, 0.72), 0.78);
        col = mix(outerCol, innerCol, core) * (1.8 + 0.5 * n);
        alpha = shape * clamp(vColorAlpha.a, 0.0, 1.0);
    } else if (stype == 3) {
        // Organic blood mist / droplet splash
        if (r > 1.0) discard;
        float n = texture(uNoiseTex, vUV * 1.6 + vec2(vParams.z)).b;
        float mask = smoothstep(0.95, 0.22, r + (n - 0.5) * 0.45);
        col = vColorAlpha.rgb * (0.75 + 0.35 * n);
        alpha = mask * vColorAlpha.a * 0.85;
    } else {
        // Muzzle flash / Arcane starburst flare
        if (r > 1.0) discard;
        float ang = atan(p.y, p.x);
        float rays = 0.55 + 0.45 * pow(abs(cos(ang * 3.0 + vParams.z)), 2.5);
        float core = exp(-r * r * 10.0);
        float flare = smoothstep(1.0, 0.0, r / max(rays, 0.25));
        col = mix(vColorAlpha.rgb, vec3(1.0, 0.97, 0.86), core * 0.9) * (2.2 + vColorAlpha.a);
        alpha = max(core, flare * 0.75) * clamp(vColorAlpha.a, 0.0, 1.0);
    }

    if (alpha < 0.015) discard;

    if (uIsViewmodel == 0) {
        float camDist = length(uCamPos - vWorldPos);
        float fogFactor = 1.0 - exp(-pow(camDist * 0.032, 1.55));
        alpha *= (1.0 - clamp(fogFactor, 0.0, 0.92));
    }

    FragColor = vec4(col, alpha);
}
)GLSL";

constexpr const char* DECAL_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in mat4 aModel;
layout(location = 6) in vec4 aColor;
layout(location = 7) in vec2 aExtra; // x = seed, y = unused

uniform mat4 uViewProj;

out vec3 vWorldPos;
out vec2 vLocalXZ;
out vec4 vColor;
out float vSeed;

void main() {
    vec4 wp = aModel * vec4(aPos, 1.0);
    vWorldPos = wp.xyz;
    vLocalXZ = aPos.xz; // -0.5..0.5
    vColor = aColor;
    vSeed = aExtra.x;
    gl_Position = uViewProj * wp;
}
)GLSL";

constexpr const char* DECAL_FRAG_SRC = R"GLSL(
#version 330 core
in vec3 vWorldPos;
in vec2 vLocalXZ;
in vec4 vColor;
in float vSeed;

out vec4 FragColor;

uniform sampler2D uNoiseTex;
uniform vec3 uCamPos;
uniform int uNumLights;
uniform vec4 uLightPosRad[16];
uniform vec4 uLightColInt[16];

void main() {
    vec2 p = vLocalXZ * 2.0; // -1..1
    float r = length(p);
    if (r > 1.0) discard;

    float ang = atan(p.y, p.x);
    vec2 seedOff = vec2(vSeed * 0.37, vSeed * 0.71);
    float n1 = texture(uNoiseTex, vLocalXZ * 1.4 + seedOff).g;
    float n2 = texture(uNoiseTex, vec2(ang * 0.32 + vSeed, r * 0.65)).r;
    float lobes = 0.58 + 0.24 * sin(ang * 3.0 + vSeed * 5.0) * sin(ang * 2.0 - vSeed * 3.0)
                + (n1 - 0.5) * 0.42 + (n2 - 0.5) * 0.22;

    float mainPool = smoothstep(lobes, lobes - 0.14, r);
    // Scattered satellite blood droplets outside main pool
    float drops = smoothstep(0.76, 0.86, texture(uNoiseTex, vLocalXZ * 4.5 + seedOff).b)
                * smoothstep(1.0, 0.55, r);
    float alpha = clamp(max(mainPool, drops * 0.85), 0.0, 1.0) * 0.90;
    if (alpha < 0.04) discard;

    // Glossy wet-blood lighting
    vec3 N = vec3(0.0, 1.0, 0.0);
    vec3 V = normalize(uCamPos - vWorldPos);
    vec3 diffAccum = vec3(0.18, 0.14, 0.16);
    vec3 specAccum = vec3(0.0);
    for (int i = 0; i < uNumLights; ++i) {
        vec3 Lvec = uLightPosRad[i].xyz - vWorldPos;
        float dist = length(Lvec);
        float rad = uLightPosRad[i].w;
        if (dist < rad) {
            vec3 L = Lvec / max(dist, 0.001);
            float att = clamp(1.0 - dist / rad, 0.0, 1.0);
            att = att * att * uLightColInt[i].w;
            diffAccum += uLightColInt[i].rgb * max(L.y, 0.0) * att;
            vec3 H = normalize(L + V);
            specAccum += uLightColInt[i].rgb * pow(max(dot(N, H), 0.0), 48.0) * 0.55 * att;
        }
    }

    vec3 baseCol = vColor.rgb * mix(0.65, 1.15, mainPool * (0.7 + 0.3 * n1));
    vec3 color = baseCol * diffAccum + specAccum * vec3(0.85, 0.45, 0.45);

    float camDist = length(uCamPos - vWorldPos);
    float fogFactor = 1.0 - exp(-pow(camDist * 0.032, 1.55));
    color = mix(color, vec3(0.035, 0.030, 0.045), clamp(fogFactor, 0.0, 0.94));

    FragColor = vec4(color, alpha);
}
)GLSL";

constexpr const char* SHADOW_WORLD_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec3 aPos;
uniform mat4 uLightSpace;
void main() {
    gl_Position = uLightSpace * vec4(aPos, 1.0);
}
)GLSL";

constexpr const char* SHADOW_INSTANCED_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec3 aPos;
layout(location = 2) in mat4 aModel;
uniform mat4 uLightSpace;
void main() {
    gl_Position = uLightSpace * aModel * vec4(aPos, 1.0);
}
)GLSL";

constexpr const char* SHADOW_FRAG_SRC = R"GLSL(
#version 330 core
void main() {}
)GLSL";

constexpr const char* POST_VERT_SRC = R"GLSL(
#version 330 core
out vec2 vUV;
void main() {
    vec2 pos[3] = vec2[](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
    vUV = pos[gl_VertexID] * 0.5 + 0.5;
    gl_Position = vec4(pos[gl_VertexID], 0.0, 1.0);
}
)GLSL";

constexpr const char* POST_FRAG_SRC = R"GLSL(
#version 330 core
in vec2 vUV;
out vec4 FragColor;

uniform sampler2D uSceneTex;
uniform vec2 uTexelSize;
uniform float uDamageFlash;
uniform float uPickupFlash;
uniform float uTime;

vec3 acesToneMap(vec3 x) {
    const float a = 2.51;
    const float b = 0.03;
    const float c = 2.43;
    const float d = 0.59;
    const float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

void main() {
    vec3 col = texture(uSceneTex, vUV).rgb;

    // Lightweight 5-tap emissive bloom approximation
    vec3 glow = vec3(0.0);
    vec2 offs[4] = vec2[](
        vec2( 2.0,  2.0), vec2(-2.0,  2.0),
        vec2( 2.0, -2.0), vec2(-2.0, -2.0)
    );
    for (int i = 0; i < 4; ++i) {
        vec3 s = texture(uSceneTex, vUV + offs[i] * uTexelSize * 2.2).rgb;
        glow += max(s - vec3(0.85), vec3(0.0));
    }
    col += glow * 0.14;

    // ACES Filmic Tonemapping + gamma
    col = acesToneMap(col * 1.15);
    col = pow(col, vec3(1.0 / 2.2));

    // Subtle dark-fantasy vignette
    vec2 p = vUV * 2.0 - 1.0;
    float vig = 1.0 - dot(p, p) * 0.24;
    col *= clamp(vig, 0.45, 1.0);

    // Damage red pulse & pickup gold pulse
    float edge = smoothstep(0.25, 1.15, length(p));
    col = mix(col, vec3(0.85, 0.06, 0.04), clamp(uDamageFlash * (0.35 + 0.55 * edge), 0.0, 0.72));
    col = mix(col, vec3(0.95, 0.80, 0.25), clamp(uPickupFlash * 0.25, 0.0, 0.35));

    FragColor = vec4(col, 1.0);
}
)GLSL";

constexpr const char* HUD_VERT_SRC = R"GLSL(
#version 330 core
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec4 aColor;

uniform mat4 uOrtho;
out vec4 vColor;

void main() {
    vColor = aColor;
    gl_Position = uOrtho * vec4(aPos, 0.0, 1.0);
}
)GLSL";

constexpr const char* HUD_FRAG_SRC = R"GLSL(
#version 330 core
in vec4 vColor;
out vec4 FragColor;

void main() {
    FragColor = vColor;
}
)GLSL";

} // namespace dfps
