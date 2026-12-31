#pragma header

uniform float iTime;
uniform float glitchSeed;
uniform float uAmount;

uniform bool enableChromatic;
uniform bool enableJitter;
uniform bool enableWave;
uniform bool enableScanlines;
uniform bool enableChunkShift;
uniform bool enableInvert;

uniform float chunkScale;
uniform float chunkShiftScale;
uniform float chunkInvertScale;

float random(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

void main() {
    vec2 originalUV = openfl_TextureCoordv;
    vec2 uv = originalUV;

    // The ones that move the image go first, so everything else follows them
    if (enableChunkShift) {
        vec2 chunk = floor(originalUV * vec2(chunkShiftScale * 0.5, chunkShiftScale * 1.5));
        float hash = random(chunk + floor(glitchSeed * 7.0));
        if (hash > 0.8)
            uv += vec2(hash * 10.0 - 9.0, (hash - 0.9) * 2.0) * 0.05 * uAmount * (0.6 + 0.4 * sin(iTime * 9.0 + hash * 40.0));
    }

    if (enableWave)
        uv.x += sin((uv.y + glitchSeed) * 5.0 + iTime * 6.0) * 0.006 * uAmount;

    if (enableJitter) {
        // Thin rows that get torn to a side
        float row = random(vec2(floor(originalUV.y * 120.0), floor(iTime * 20.0) + floor(glitchSeed)));
        if (row > 0.82) uv.x += (row - 0.91) * 0.25 * uAmount;
    }

    vec4 col = flixel_texture2D(bitmap, uv);

    if (enableChromatic) {
        float hash = random(floor(originalUV * chunkScale) + floor(glitchSeed * 3.0));
        if (hash > 0.4) {
            vec2 dir = vec2(cos(hash), sin(hash) * 0.4) * (0.007 + 0.004 * sin(iTime * 2.0 + glitchSeed)) * uAmount;
            col.r = flixel_texture2D(bitmap, uv + dir).r;
            col.b = flixel_texture2D(bitmap, uv - dir).b;
        }
    }

    if (enableInvert) {
        if (random(floor(originalUV * chunkInvertScale) + floor(glitchSeed * 5.0)) > 0.85)
            col.rgb = mix(col.rgb, vec3(col.a) - col.rgb, min(uAmount, 1.0));
    }

    if (enableScanlines) // Multiplied by the alpha so it doesn't show on the empty parts
        col.rgb = max(col.rgb + (sin(originalUV.y * 754.0) * 0.05 + sin(iTime * 25.0 + glitchSeed) * 0.02) * uAmount * col.a, 0.0);

    gl_FragColor = col;
}
