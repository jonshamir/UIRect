Shader "UI/UIRect"
{
    Properties
    {
        // Default UI shader properties
        [PerRendererData] _MainTex ("Sprite Texture", 2D) = "white" {}
        _Color ("Tint", Color) = (1,1,1,1)
        
        // Mask support
        _StencilComp ("Stencil Comparison", Float) = 8
        _Stencil ("Stencil ID", Float) = 0
        _StencilOp ("Stencil Operation", Float) = 0
        _StencilWriteMask ("Stencil Write Mask", Float) = 255
        _StencilReadMask ("Stencil Read Mask", Float) = 255
 
        _ColorMask ("Color Mask", Float) = 15
 
        [Toggle(UNITY_UI_ALPHACLIP)] _UseUIAlphaClip ("Use Alpha Clip", Float) = 0
    }
 
    SubShader
    {
        Tags
        {
            "Queue"="Transparent"
            "IgnoreProjector"="True"
            "RenderType"="Transparent"
            "PreviewType"="Plane"
            "CanUseSpriteAtlas"="True"
        }
 
        Stencil
        {
            Ref [_Stencil]
            Comp [_StencilComp]
            Pass [_StencilOp]
            ReadMask [_StencilReadMask]
            WriteMask [_StencilWriteMask]
        }
 
        Cull Off
        Lighting Off
        ZWrite Off
        ZTest [unity_GUIZTestMode]
        Blend SrcAlpha OneMinusSrcAlpha, One OneMinusSrcAlpha
        ColorMask [_ColorMask]
         
        Pass
        {
            Name "Default"
        CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
 
            #include "UnityCG.cginc"
            #include "UnityUI.cginc"
            #include "Utils.cginc"
            #include "BlurredRect.cginc"
            
            #pragma multi_compile __ UNITY_UI_CLIP_RECT
            #pragma multi_compile __ UNITY_UI_ALPHACLIP
            #pragma multi_compile_local __ _USE_BEVELS
            // shader_feature so the UIRectMask variant is stripped from builds that never use masking.
            #pragma shader_feature_local __ _ROUNDED_CLIP

            // Precomputed constants
            #define LIGHT_DIR float3(0, 0.70710678, 0.70710678)  // normalize(0,1,1)

            struct appdata_t
            {
                float4 vertex : POSITION;
                float4 tangent : TANGENT;
                float3 normal : NORMAL;
                half4 color : COLOR;
                float4 uv0 : TEXCOORD0;
                float4 uv1 : TEXCOORD1;
                float4 uv2 : TEXCOORD2;
                float4 uv3 : TEXCOORD3;

                UNITY_VERTEX_INPUT_INSTANCE_ID
            };
 
            struct v2f
            {
                float4 vertex : SV_POSITION;
                half4 color : COLOR0;
                half4 fillColor : COLOR1;
                half4 borderColor : COLOR2;
                float2 uv : TEXCOORD0;
                float2 size : TEXCOORD1;
                float4 radii : TEXCOORD2;
                float4 uv2 : TEXCOORD3;
                float4 uv3 : TEXCOORD5;
                float3 objViewDir : TEXCOORD4;  // Object-space vertex→camera (unnormalized), for parallax/bevel
                float4 clipPosition : TEXCOORD6;  // For RectMask2d clipping (root-canvas space)

                UNITY_VERTEX_OUTPUT_STEREO
            };
 
            sampler2D _MainTex;
            half4 _Color;
            half4 _TextureSampleAdd;
            float4 _ClipRect;
            float4 _MainTex_ST;
            // Set by the engine (2022.2+): 1 when Canvas.vertexColorAlwaysGammaSpace keeps vertex colors in gamma
            float _UIVertexColorAlwaysGammaSpace;

            #include "Masking/RoundedClip.cginc"  // roundedClipCoverage() + its uniforms

            #define BOX_RENDER_MODE_FILL 0
            #define BOX_RENDER_MODE_SHADOW 1
            #define BOX_RENDER_MODE_INNER_SHADOW 2

            v2f vert(appdata_t v)
            {
                v2f OUT;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(OUT);
                // Object-space vertex→camera direction for the parallax/bevel paths. Under an orthographic
                // projection (incl. Overlay canvases) every view ray is parallel, so use the camera's backward
                // axis (view-space +z in world coords) instead of the direction to the camera's position,
                // which would parallax rects differently by their distance from the camera's axis.
                float3 worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                bool isOrtho = UNITY_MATRIX_P[3][3] == 1.0;
                float3 toCameraWorld = isOrtho ? UNITY_MATRIX_V[2].xyz : _WorldSpaceCameraPos - worldPos;
                OUT.objViewDir = mul((float3x3)unity_WorldToObject, toCameraWorld);
                OUT.clipPosition = v.vertex;  // For RectMask2d clipping (root-canvas space)
                OUT.vertex = UnityObjectToClipPos(v.vertex);
                
                OUT.uv = TRANSFORM_TEX(v.uv0, _MainTex);
                OUT.size = v.uv1.xy;

                // Unpack data here to prevent per-fragment calculations
                float2 top = unpack2floats(v.uv1.z) * v.uv1.x; // Unpack radii and un-normalize (multiply by width)
				float2 bottom = unpack2floats(v.uv1.w) * v.uv1.x;
                OUT.radii = float4(top, bottom) * 2;  // Pre-doubled to pos-space (pos spans 2× local units)
                // The shader composites in gamma (sRGB-encoded) space and converts once on output. In linear
                // projects UGUI hands vertex colors over already linearized, unless the canvas keeps them in
                // gamma (vertexColorAlwaysGammaSpace, 2022.2+), so re-encode the tint to match fill/border.
                #if !defined(UNITY_COLORSPACE_GAMMA)
                #if UNITY_VERSION >= 202220
                if (_UIVertexColorAlwaysGammaSpace == 0)
                #endif
                    v.color.rgb = linearToSrgb(v.color.rgb);
                #endif
                OUT.color = v.color * _Color;
                OUT.uv2 = v.uv2;
                OUT.uv3 = v.uv3;
                OUT.fillColor = unpackColor(v.uv2.x);
                OUT.borderColor = unpackColor(v.uv2.y);

                return OUT;
            }
 
            // Clip coverage and the sRGB→linear output conversion, shared by every render mode so none of
            // them can skip it (coloured shadows once returned gamma values into a linear target).
            half4 finalColor(half4 color, float clipCoverage)
            {
                color.a *= clipCoverage;
                #if !defined(UNITY_COLORSPACE_GAMMA)
                color.rgb = srgbToLinear(color.rgb);
                #endif
                return color;
            }

            half4 frag(v2f IN) : SV_Target
            {
                int boxRenderMode = IN.uv3.x;

                // Everything that takes screen-space derivatives runs first, before any branch or clip():
                // derivatives in divergent flow or after a discard are undefined.
                float2 uvDdx = ddx(IN.uv);
                float2 uvDdy = ddy(IN.uv);

                float2 pos = (IN.uv * 2 - 1) * IN.size; // Map position to size of box
                float3 sdg = sdgRoundedBox(pos, IN.size, IN.radii);
                float dist = sdg.x;
                // Floored so reversed ramps (e, e - pixelWidth) never collapse and blur never reaches 0
                float pixelWidth = max(sdfPixelWidth(pos, sdg.yz), 1e-5);

                // Clip coverage (rect + optional rounded). Applied to the FINAL composited alpha at each
                // return below, so borders/shadows/bevels are clipped too — not just the fill.
                float clipCoverage = 1.0;
                // The rounded clip replaces the rect clip, whose _ClipRect degenerates when the mask is rotated.
                #if defined(UNITY_UI_CLIP_RECT) && !defined(_ROUNDED_CLIP)
                clipCoverage *= UnityGet2DClipping(IN.clipPosition.xy, _ClipRect);
                #endif
                #ifdef _ROUNDED_CLIP
                clipCoverage *= roundedClipCoverage(IN.clipPosition.xy);
                #endif

                // Only the fill path samples the texture (shadows are pure shadow-color × tint).
                half4 color = IN.color * IN.fillColor;
                [branch]
                if (boxRenderMode == BOX_RENDER_MODE_FILL)
                {
                    half4 tex = tex2Dgrad(_MainTex, IN.uv, uvDdx, uvDdy) + _TextureSampleAdd;
                    // Composite in gamma space like the packed colors: in linear projects the sample is
                    // linear, so re-encode its RGB. Alpha is never gamma-encoded, so it stays as is.
                    #if !defined(UNITY_COLORSPACE_GAMMA)
                    tex.rgb = linearToSrgb(tex.rgb);
                    #endif
                    color *= tex;
                }

                #ifdef UNITY_UI_ALPHACLIP
                clip (color.a * clipCoverage - 0.001);
                #endif

                float effectWidth = IN.uv2.z;

                float outerDist = 0;

                // Inner (inset) shadow: painted on top of the fill, clipped to the shape, dark near
                // the inner edge and fading toward the center. Uses the same blurred-box coverage as
                // the drop shadow, inverted. Returns early so the border/bevel paths never run for it.
                if (boxRenderMode == BOX_RENDER_MODE_INNER_SHADOW)
                {
                    float spread = IN.uv3.z; // pos-space (packed ×2); negative grows the hole

                    // Offset packed in local (rect) units: xy = (uv2.w, uv3.w), z (depth) = uv2.y.
                    float2 offsetXY = float2(IN.uv2.w, IN.uv3.w);
                    float offsetZ = IN.uv2.y;

                    // View dir so a depth (Z) offset parallaxes at an angle; normalized for the zSafe epsilon
                    float3 viewDir = normalize(IN.objViewDir);
                    // Object-space viewDir.z is usually negative (local +Z faces into the screen).
                    // Push it off zero on its own side; a plain max() would flip the sign and blow up.
                    float zSafe = viewDir.z >= 0.0 ? max(viewDir.z, 1e-4) : min(viewDir.z, -1e-4);
                    float2 parallax = -viewDir.xy / zSafe * offsetZ;

                    // Local units → pos-space: pos = (uv*2-1)*size spans twice the local extent.
                    float2 offset = (offsetXY + parallax) * 2.0;

                    float blur = max(effectWidth, pixelWidth / 3);
                    // The hole shrinks by the spread (CSS inset semantics). Clamp the half size at 0 and
                    // the radii to it so an over-large spread or radius can't corrupt the slice geometry.
                    float2 innerHalfSize = max(IN.size - spread, 0.0);
                    float4 innerRadius = clamp(spreadRadius(IN.radii, -spread), 0.0, min(innerHalfSize.x, innerHalfSize.y));
                    float coverage = blurredRoundedBoxCoverage(pos - offset, innerHalfSize, blur, innerRadius);
                    float insideMask = smoothRamp(0, -pixelWidth, dist); // inside the shape only

                    color.a *= (1 - coverage) * insideMask;
                    return finalColor(color, clipCoverage);
                }

                // Add border
                if (effectWidth > 0 && boxRenderMode == BOX_RENDER_MODE_FILL)
                {
                    float borderOffset = IN.uv2.w;

                    // Use at least pixelWidth to prevent aliasing
                    float width = max(effectWidth, pixelWidth);
                    float thinBorderRatio = effectWidth / width;
                    
                    // Calc distances
                    outerDist = lerp(0, width * borderOffset, thinBorderRatio);
                    float borderInnerDist = lerp(-width, -width * (1 - borderOffset), thinBorderRatio);

                    // If the border is thinner than a pixel, fade border color according to pixel coverage
                    half borderAlpha =  IN.color.a * IN.borderColor.a * thinBorderRatio * (1 - smoothRamp(borderInnerDist, borderInnerDist - pixelWidth, dist));
                    half4 borderColor =  float4(IN.borderColor.xyz, borderAlpha);
                    
                    color = overlayColors(color, borderColor);
                }

                #ifdef _USE_BEVELS
                float bevelWidth = IN.uv3.y * 2;
                if (bevelWidth > 0 && boxRenderMode != BOX_RENDER_MODE_SHADOW)
                {
                    float3 neutralNormal = float3(0, 0, 1); // The base surface normal of the quad
                    float3 viewDir = normalize(IN.objViewDir);
                    float bevelStrength = IN.uv3.z;

                    // Parallax the band as if 0.2 × bevelWidth deep. Done on the position (not the UV, whose
                    // unit is the rect's full width in x and height in y) so the depth is the same on every
                    // rect size and in both axes. Same sign-preserving z guard as the inset shadow.
                    float zSafe = viewDir.z >= 0.0 ? max(viewDir.z, 1e-4) : min(viewDir.z, -1e-4);
                    float2 newPos = pos - viewDir.xy / zSafe * (0.2 * bevelWidth);
                    sdg = sdgRoundedBox(newPos, IN.size, IN.radii);
                    float bevelDist = smoothstep(outerDist - bevelWidth, outerDist, sdg.x);
                    
                    float2 g = sdg.yz * bevelStrength * bevelDist;  // Fade bevel further from edge
                    float3 normal = normalize(float3(g.xy, 1)); // n = (1, 0, ∂x) ⨯ (0, 1, ∂y) = (-∂x, -∂y, 1)

                    // Calculate Blinn reflectance
                    float3 lightDir = LIGHT_DIR; // Directional light (precomputed)
                    half3 reflection = reflect(lightDir, normal);
                
                    float shininess = 10;
                    float specular = pow(max(dot(viewDir, reflection), 0), shininess);

                    float neutralShading = dot(neutralNormal, lightDir);
                    float shading = dot(normal, lightDir);
                    shading = shading - neutralShading;
                    shading = shading < 0 ? shading * 0.6 : shading;
                    // abs() on purpose: every edge of the bevel brightens (a rim light), the unlit one
                    // slightly more. The light-from-above read comes from the specular term and the drop
                    // shadows, not from darkening the unlit side.
                    shading = abs(shading)*0.1 + 0.5;

                    shading += specular * 0.2 * bevelDist;
                    color.rgb = saturate((shading * 2 - 1) * bevelStrength + color.rgb);
                }
                #endif
                

                if (boxRenderMode == BOX_RENDER_MODE_SHADOW)
                {
                    float shadowSpread = IN.uv3.z; // pos-space (packed ×2), may be negative

                    // Use at least pixelWidth blur to prevent aliasing
                    float blur = max(effectWidth, pixelWidth / 3);
                    // Shrink by half a pixel so the shadow's 50 % line meets the fill's antialiased edge
                    // (whose ramp spans [-pixelWidth, 0]), as CSS draws a zero-blur spread ring.
                    float aaInset = pixelWidth * 0.5;
                    float2 size = max(IN.size + shadowSpread - aaInset, 0.0);
                    // CSS spread radius rule (square corners stay square), then clamp so radii can't go
                    // negative or past the half-size, either of which corrupts the slice geometry.
                    float4 radius = clamp(spreadRadius(IN.radii, shadowSpread) - aaInset, 0.0, min(size.x, size.y));

                    float mask = blurredRoundedBoxCoverage(pos, size, blur, radius);

                    color.a *= mask;
                    return finalColor(color, clipCoverage);
                }

                // Remove pixels outside the outer border
                color.a *= smoothRamp(outerDist, outerDist - pixelWidth, dist);
                return finalColor(color, clipCoverage);
            }
        ENDCG
        }
    }
}