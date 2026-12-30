#pragma once

inline constexpr const char* VERTEX_SHADER = R"glsl(#version 300 es
precision highp float;

uniform mat3  proj;
uniform vec2  screen;
uniform vec4  box;
uniform ivec2 grid;
uniform float scale;
uniform float seed;
uniform float t;

out vec2 uv;
out vec3 bary;
flat out float life;
flat out float glint;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031 + seed * 0.0137);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

vec2 jitteredCorner(ivec2 c) {
    vec2 awayFromEdge = vec2(notEqual(c, ivec2(0))) * vec2(notEqual(c, grid));
    vec2 move = vec2(hash(vec2(c)), hash(vec2(c) + 71.7)) - 0.5;
    return (vec2(c) + move * 0.8 * awayFromEdge) / vec2(grid);
}

vec2 tumble(vec2 v, vec3 rnd, out float flip) {
    float turn  = (rnd.y - 0.5) * 5.0 * life;
    float axis  = rnd.x * 6.2832;
    vec2  along = vec2(cos(axis), sin(axis));
    flip = cos((2.0 + 7.0 * rnd.z) * life);
    v += along * dot(v, along) * (flip - 1.0);
    return mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * v;
}

vec2 burstThenFloatUp(vec2 centre, vec3 rnd) {
    float burst = 1.0 - pow(1.0 - life, 3.0);
    vec2  away  = (centre - 0.5) * 2.0 + (rnd.yz - 0.5) * 1.6;
    vec2  move  = away * mix(50.0, 150.0, rnd.z) * burst;
    move.y -= mix(120.0, 420.0, rnd.y) * life * life;
    return move * scale;
}

void main() {
    int   triangle = gl_VertexID / 3;
    int   index    = gl_VertexID % 3;
    int   cell     = triangle / 2;
    ivec2 c        = ivec2(cell % grid.x, cell / grid.x);
    vec2  id       = vec2(c) + 0.37 * float(triangle % 2);

    vec2 tl = jitteredCorner(c);
    vec2 tr = jitteredCorner(c + ivec2(1, 0));
    vec2 bl = jitteredCorner(c + ivec2(0, 1));
    vec2 br = jitteredCorner(c + ivec2(1, 1));
    vec2 p[3];
    if (hash(vec2(c) + 13.1) < 0.5)
        p = triangle % 2 == 0 ? vec2[3](tl, tr, bl) : vec2[3](tr, br, bl);
    else
        p = triangle % 2 == 0 ? vec2[3](tl, tr, br) : vec2[3](tl, br, bl);

    vec2 centre = (p[0] + p[1] + p[2]) / 3.0;
    vec3 rnd    = vec3(hash(id + 5.3), hash(id + 17.9), hash(id + 41.1));

    float start = 0.14 + 0.24 * rnd.x;
    life        = clamp((t - start) / (1.0 - start), 0.0, 1.0);

    float shrink = 1.0 - 0.75 * smoothstep(0.3, 1.0, life);
    float flip;
    vec2  shard = tumble((p[index] - centre) * box.zw * shrink, rnd, flip);
    vec2  px    = box.xy + centre * box.zw + shard + burstThenFloatUp(centre, rnd);
    gl_Position = vec4(proj * vec3(px / screen, 1.0), 1.0);

    uv    = (box.xy + p[index] * box.zw) / screen;
    bary  = vec3(index == 0, index == 1, index == 2);
    glint = pow(abs(flip), 6.0) * step(0.001, life);
}
)glsl";

inline constexpr const char* FRAGMENT_SHADER = R"glsl(#version 300 es
precision highp float;

uniform sampler2D tex;
uniform vec3  tint;
uniform float scale;
uniform float t;

in vec2 uv;
in vec3 bary;
flat in float life;
flat in float glint;

layout(location = 0) out vec4 fragColor;

void main() {
    vec4  last = texture(tex, uv); // premultiplied
    vec3  dist = bary / max(fwidth(bary), vec3(1e-5));
    float rim  = min(dist.x, min(dist.y, dist.z)) / scale;

    float glass  = smoothstep(0.0, 0.16, t) * 0.55 + 0.3 * smoothstep(0.0, 0.5, life);
    float bright = dot(last.rgb, vec3(0.299, 0.587, 0.114));
    vec3  colour = mix(last.rgb, tint * (0.25 + 0.75 * bright) * last.a, glass);
    float bodyAlpha   = mix(1.0, 0.45, smoothstep(0.0, 0.35, life));

    float line  = (1.0 - smoothstep(0.6, 2.2, rim)) * smoothstep(0.02, 0.14, t);
    float glow  = exp(-rim / 9.0) * 0.5 * smoothstep(0.05, 0.2, t);
    float flash = 0.35 * smoothstep(0.06, 0.15, t) * (1.0 - smoothstep(0.0, 0.18, life));
    vec3  light = mix(tint, vec3(1.0), 0.65) * line + tint * (glow + flash + 0.3 * glint * (1.0 - life));

    float fade = 1.0 - smoothstep(0.45, 1.0, life);
    // Light has less alpha than colour, so it adds to what is behind.
    float alpha = bodyAlpha + (1.0 - bodyAlpha) * line;
    fragColor   = vec4(colour * bodyAlpha + light * last.a, last.a * alpha) * fade;
}
)glsl";
