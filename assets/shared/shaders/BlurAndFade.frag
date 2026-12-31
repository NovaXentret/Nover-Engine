// Made by NovaXentret, use it if you want, I don't need credit

#pragma header

uniform float blurAmount;
uniform float edgeFade;
uniform vec2 framePos;
uniform vec2 frameSize;

void main() {
    vec2 pixelSize = vec2(1.0) / openfl_TextureSize;
    vec2 localUV = clamp((openfl_TextureCoordv - framePos) / frameSize, 0.0, 1.0);

    vec4 color = vec4(0.0);
    for (int x = -1; x <= 1; x++) {
        for (int y = -1; y <= 1; y++) {
            vec2 sampleUV = openfl_TextureCoordv + vec2(float(x), float(y)) * pixelSize * blurAmount;
            // Other frames of the image shouldn't show up
            color += flixel_texture2D(bitmap, clamp(sampleUV, framePos + pixelSize * 0.5, framePos + frameSize - pixelSize * 0.5));
        }
    }

    vec2 fade = smoothstep(0.0, edgeFade, localUV) * smoothstep(0.0, edgeFade, 1.0 - localUV);
    gl_FragColor = color / 9.0 * fade.x * fade.y;
}
