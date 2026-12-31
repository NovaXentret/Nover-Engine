#pragma header

uniform float uTime;
uniform float uCurve;
uniform float uIsCreepy;
uniform float uScanlines;
uniform float uAberration;
uniform float uVignette;
uniform float uFlicker;

#define BLUR 0.012

void main()
{
    // Curving
    vec2 uv = openfl_TextureCoordv * 2.0 - 1.0;
    vec2 offset = uv.yx / 4.2;
    uv += uv * offset * offset * uCurve;
    float fromCenter = dot(uv, uv);
    uv = uv * 0.5 + 0.5;

    vec2 edge = smoothstep(0.0, BLUR, uv) * (1.0 - smoothstep(1.0 - BLUR, 1.0, uv));
    float mask = edge.x * edge.y;
    if (mask <= 0.0) {
        gl_FragColor = vec4(0.0);
        return;
    }

    // The colors separate more when they're further from the center
    vec2 split = vec2(uAberration * (0.4 + fromCenter), 0.0);
    vec4 left = flixel_texture2D(bitmap, uv + split);
    vec4 col = flixel_texture2D(bitmap, uv);
    vec4 right = flixel_texture2D(bitmap, uv - split);
    col = vec4(left.r, col.g, right.b, max(col.a, max(left.a, right.a)));

    if (uIsCreepy > 0.0) {
        // Another image that breathes behind this one, everything is darker where it is dark
        vec2 ghostUV = 0.5 + (uv - 0.5) * (0.95 + 0.012 * sin(uTime * 0.8));
        vec3 ghost = flixel_texture2D(bitmap, ghostUV).rgb;
        float bright = max(ghost.b, dot(ghost, vec3(0.3, 0.59, 0.11)));
        col.rgb *= mix(1.0, 0.65 + 0.7 * bright, uIsCreepy);
    }

    // Lines, and a brighter band that goes down slowly
    float line = 0.5 + 0.5 * cos(uv.y * 240.0 * 6.2831853);
    col.rgb *= 1.0 + uScanlines * (0.5 - line);
    float band = abs(fract(uv.y - uTime * 0.12) - 0.5);
    col.rgb *= 1.0 + 0.06 * uFlicker * smoothstep(0.38, 0.5, band);
    col.rgb *= 1.0 - 0.012 * uFlicker * sin(110.0 * uTime);

    col.rgb *= 1.0 - uVignette * smoothstep(0.35, 2.0, fromCenter);
    gl_FragColor = col * mask;
}
