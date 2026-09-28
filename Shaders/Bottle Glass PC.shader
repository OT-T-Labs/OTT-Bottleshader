// MIT License
//
// Copyright (c) 2026 Cyrie
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

Shader "OTT Labs/Bottle Glass PC"
{
    // Companion vessel shader for "OTT Labs/Bottle Liquid PC" (PC only).
    //
    //   * Queue Transparent+10 with ONE shared named GrabPass: every liquid
    //     (cutout 2490) is already in the grab, so refraction through the glass
    //     correctly distorts the liquid behind it, and the copy is paid once per
    //     frame no matter how many bottles use this shader.
    //   * In mirrors the grab path is bypassed (cubemap-only) - grab ordering in
    //     VRChat mirrors is community folklore, not verified; the [ToggleUI]
    //     also forces the cubemap path everywhere for A/B testing.
    //   * ZWrite Off: the liquid inside already wrote depth so the glass sorts
    //     against it via ZTest, and later transparents stay visible through it.
    //   * Labels, mould seams and grime are projected CYLINDRICALLY from object
    //     space (angle around the bottle axis by height), not through the mesh
    //     UVs. A bottle's labels wrap and its seams run vertical, so that is the
    //     natural frame, and a procedurally generated bottle has no unwrap worth
    //     trusting. Same reasoning as OTT Labs/Triplanar Rock. Textures come from
    //     Textures/BottleTextureGen.py, which authors in these proportions.
    //   * Coupled to the liquid: it solves the SAME surface, from the same state,
    //     out of BottleLiquidCommon.cginc. Light reaching the wall has come through
    //     the pour and arrives carrying its colour, so the glass glows with the
    //     liquid below the waterline and stays a neutral shell above it, and the
    //     label backlights where it covers that. Carbonation clings to the inside
    //     of the wall while there is fizz. A duplicated copy of the surface solve
    //     would drift by a millimetre and read as two objects, so both shaders use
    //     that one file and the driver keeps both materials fed.
    //   * The label is opaque paper over transparent glass in one pass: the map's
    //     alpha is coverage, and both colour and the output alpha lerp on it.
    //     Paper is lit diffusely off the cube, in keeping with the liquid's
    //     baked-cube lighting (this shader tracks no dynamic lights).

    Properties
    {
        _GlassTint       ("Glass Tint (a = base opacity)", Color) = (0.85, 0.92, 0.95, 0.08)
        _FresnelPower    ("Fresnel Power", Range(0.5, 8)) = 5
        _GlassIOR        ("Glass Refractive Index (glass 1.52, water 1.33)", Range(1, 2.2)) = 1.52
        _ReflectStrength ("Reflection Strength", Range(0, 2)) = 0.7
        _ReflectMip      ("Reflection Blur (cube mip)", Range(0, 7)) = 1
        [ToggleUI] _EnvProbe ("Environment from the Reflection Probe (off = the cube below)", Float) = 0
        [NoScaleOffset] _EnvCube ("Environment Cube", Cube) = "" {}
        [ToggleUI] _GrabRefraction ("Screen Refraction (off = cubemap only)", Float) = 1
        _RefractStrength ("Refraction (0 straight, 1 full lens)", Range(0, 1)) = 0.7
        _GlassThickness  ("Glass Wall Thickness (object units)", Range(0.0005, 0.02)) = 0.004

        [Header(Cylindrical Maps)]
        [NoScaleOffset] _LabelTex ("Label (rgb print, a = coverage)", 2D) = "black" {}
        [NoScaleOffset] _BumpMap  ("Glass Normal (seams, label step)", 2D) = "bump" {}
        [NoScaleOffset] _WearTex  ("Glass Wear (r = grime)", 2D) = "black" {}
        _ProjectY       ("Projection Y (object base, top)", Vector) = (0, 0.24, 0, 0)
        _NormalStrength ("Normal Strength", Range(0, 3)) = 1
        _LabelRotate    ("Label Facing (deg around the axis)", Range(-180, 180)) = 0

        [Header(Label)]
        _LabelLight ("Label Light Tint", Color) = (1, 1, 1, 1)
        _LabelGain  ("Label Brightness", Range(0, 4)) = 1.6
        _LabelLightInfluence ("Label Light Influence (0 = own colour)", Range(0, 1)) = 0.5
        _LabelGloss ("Label Sheen", Range(0, 1)) = 0.12

        [Header(Wear)]
        _WearStrength ("Wear Strength", Range(0, 1)) = 0.6
        _SmudgeStrength ("Smudge Strength (handling marks)", Range(0, 2)) = 0.9
        _SmudgeHaze     ("Smudge Haze (cube mip it scatters to)", Range(0, 7)) = 6
        _ScratchGlint   ("Scratch Glint", Range(0, 2)) = 0.7
        _ScratchFrost   ("Scratch Frosting", Range(0, 1)) = 0.35
        _WearRough      ("Wear Roughens Reflection (extra cube mips)", Range(0, 6)) = 2.5
        _WearRoughMix   ("Wear Roughness Weights (grime, smudge, scratch)", Vector) = (1, 0.7, 0.5, 0)
        _WearTint     ("Wear Tint", Color) = (0.62, 0.60, 0.52, 1)

        [Header(Foil Neck Wrap)]
        _CorkBand   ("Cork Band (v start, v end; 0,0 = no cork)", Vector) = (0, 0, 0, 0)
        _CorkColor  ("Cork", Color) = (0.72, 0.58, 0.38, 1)
        _CorkGrain  ("Cork Grain", Range(0, 2)) = 1
        _FoilBand   ("Foil Band (v start, v end)", Vector) = (0.80, 0.962, 0, 0)
        _FoilColor  ("Foil Metal", Color) = (0.74, 0.75, 0.77, 1)
        _FoilGloss  ("Foil Gloss", Range(0, 2)) = 1.1
        [NoScaleOffset] _FoilNormal ("Foil Wrinkle Normal", 2D) = "bump" {}
        _FoilCrinkle ("Foil Wrinkle Depth", Range(0, 2)) = 0.9
        _FoilF0      ("Foil Metal F0 (metal is 0.8 to 0.95)", Range(0.2, 1)) = 0.88
        _FoilBlur    ("Foil Reflection Blur (cube mip)", Range(0, 7)) = 1.2
        _FoilAmbient ("Foil Ambient Fill", Range(0, 0.5)) = 0.1

        [Header(Base and Mould)]
        _PuntRadius ("Punt Radius (fraction of the base)", Range(0.1, 1)) = 0.82
        _PuntDepth  ("Punt Depth (domed up into the bottle)", Range(-1, 1)) = 0.35
        _PuntRing   ("Bearing Ring Depth", Range(0, 1)) = 0.35
        _PuntRings  ("Base Mould Ring Count", Range(0, 60)) = 22
        _PuntRingDepth ("Base Mould Ring Depth", Range(0, 0.5)) = 0.06
        _HeelBand   ("Knurl Band (v start, v end)", Vector) = (0.006, 0.042, 0, 0)
        _HeelRibs   ("Knurl Rib Count", Range(8, 220)) = 108
        _HeelDepth  ("Knurl Depth", Range(0, 1)) = 0.45
        _SeamDepth  ("Parison Seam Depth (0: the normal map already has them)", Range(0, 1)) = 0
        _SeamWidth  ("Parison Seam Width", Range(0.001, 0.05)) = 0.006

        [Header(Crown Cap)]
        _CapOff   ("Cap Removed (script-driven)", Range(0, 1)) = 0
        [ToggleUI] _CapIsCork ("Stopper is Cork (the tagged geometry shades as cork)", Float) = 0
        _CapColor ("Cap Metal", Color) = (0.42, 0.46, 0.40, 1)
        _CapGloss ("Cap Gloss", Range(0, 2)) = 1.15
        _CapF0    ("Cap Metal F0 (metal is 0.8 to 0.95)", Range(0.2, 1)) = 0.92
        _CapBlur  ("Cap Reflection Blur (cube mip)", Range(0, 7)) = 0.7
        _CapAmbient ("Cap Ambient Fill", Range(0, 0.5)) = 0.09
        _CapRidge   ("Cap Ridge Depth", Range(0, 1)) = 0.35

        [Header(Liquid Coupling)]
        _LiquidGlowColor ("Transmitted Liquid Colour", Color) = (0.90, 0.62, 0.34, 1)
        _LiquidGlow      ("Liquid Glow", Range(0, 3)) = 0.9
        _LiquidGlowFalloff ("Glow Falloff (1/m below surface)", Range(0, 60)) = 9
        _LiquidGlowFade  ("Glow Ramp Depth (m)", Range(0.001, 0.08)) = 0.015
        _LabelBacklight  ("Label Backlight", Range(0, 2)) = 0.55
        [NoScaleOffset] _ClingTex ("Clinging Bubbles (r coverage, b dome)", 2D) = "black" {}
        _ClingScale      ("Cling Scale (turns around the bottle, rounded)", Range(0.5, 20)) = 2
        _ClingFresnel    ("Cling Rim Power", Range(0.5, 8)) = 3
        _ClingBrightness ("Cling Rim Brightness", Range(0, 4)) = 0.35
        _ClingCore       ("Cling Core (hollow = low)", Range(0, 1)) = 0.05
        _ClingShade      ("Cling Inner Shade (dark band inside the rim)", Range(0, 2)) = 0.7
        _ClingGlint      ("Cling Glint", Range(0, 6)) = 1.2
        _ClingGloss      ("Cling Glint Tightness", Range(1, 64)) = 22
        _ClingRound      ("Cling Roundness (1 = a true sphere cap)", Range(0, 3)) = 1
        _ClingGlintAA    ("Cling Glint Anti-alias (fade when unresolvable)", Range(0, 4)) = 1.5
        _ClingLens       ("Cling Lens Strength (gas pocket on the inner face)", Range(0, 3)) = 1.0
        _ClingWhite      ("Cling Whiteness (low takes the pour's colour)", Range(0, 1)) = 0.12
        _ClingSpin       ("Cling Turns With The Bottle (1 = stuck, 0 = gravity mapped)", Range(0, 1)) = 0.25
        _ClingLightDir   ("Cling Glint Direction (screen xy)", Vector) = (0.45, 0.62, 0, 0)

        [Header(Liquid State shared with the liquid material)]
        _BoundsY ("Cavity Bounds (y bottom, y top, radius, unused)", Vector) = (-0.08, 0.08, 0.035, 0)
        [NoScaleOffset] _ProfileTex ("Vessel Profile (r, top-for, exponent; from BottleShapeGen)", 2D) = "white" {}
        _ProfileOn ("Vessel Profile from the texture (0 = the analytic shoulder)", Float) = 0
        _NeckStartY ("Taper Start (object Y)", Float) = 0
        _NeckY      ("Taper End (object Y)", Float) = 0
        _NeckRadius ("Neck Radius (object units)", Float) = 0
        _Fill ("Fill Fraction (script-driven)", Range(0, 1)) = 0.7
        _SloshEpoch ("Slosh Epoch (script-driven)", Float) = -1
        _SloshState ("Slosh State (script-driven)", Vector) = (0, 0, 0, 0)
        _SloshOmega ("Slosh Frequency (rad/s)", Range(1, 40)) = 16
        _SloshDamp  ("Slosh Damping (1/s)", Range(0.05, 8)) = 1.1
        _MaxSlope   ("Max Surface Slope", Range(0.05, 1)) = 0.5
        _AgitationAmp   ("Agitation (script-driven)", Range(0, 1)) = 0
        _AgitationEpoch ("Agitation Epoch (script-driven)", Float) = -1
        _AgitationDecay ("Agitation Decay (1/s)", Range(0.05, 3)) = 0.4
        _Carbonation ("Carbonation", Range(0, 1)) = 0.5
        _FizzSettle  ("Settle Rate (1/s)", Range(0.01, 2)) = 0.12
        _OpenFizz    ("Open Bottle Fizz", Range(0, 1)) = 0.5
        _Opened      ("Bottle Opened (script-driven)", Range(0, 1)) = 0
        _FoamHeight     ("Head Height (m)", Range(0, 0.06)) = 0.006
        _FoamHeightAgit ("Head Height Agitation Bonus (m)", Range(0, 0.08)) = 0.02
        _FoamSettle     ("Foam Settling Rate (1/s, 0 never clears)", Range(0, 0.5)) = 0.035
        _FoamResidual   ("Foam Residual (skim that never clears)", Range(0, 0.5)) = 0.07
        _FoamMaxShare   ("Head max share of the contents", Range(0, 1)) = 0.3
        _FoamLiquidShare ("Head liquid fraction (how far the beer line drops per unit of head)", Range(0, 1)) = 0.12
        _FoamClingDrain ("Foam left on the glass after a move drains away over (s)", Range(0.2, 15)) = 2
        _FoamClingLag   ("The line the foam is left on trails the surface by (s)", Range(0.1, 10)) = 1.5
        _FoamDissolve   ("Foam a drained bottle keeps subsides over (s)", Range(0.5, 60)) = 5
        _FoamUpPrev     ("Foam rest line up, object space (script-driven)", Vector) = (0, 1, 0, 0)
        _FoamUpEpoch    ("Foam rest line epoch (script-driven, -1 = none)", Float) = -1

        [Header(Output)]
        [Toggle(_LIGHTVOLUMES_ON)] _LightVolumes ("VRC Light Volumes (only in worlds that have red.sim.lightvolumes)", Float) = 0
        [ToggleUI] _Bloom ("Bloom Glow (PC HDR; off = LDR)", Float) = 0
        _BloomIntensity  ("Bloom Intensity (PC only)", Range(1, 8)) = 1.5
    }

    SubShader
    {
        Tags
        {
            "Queue"           = "Transparent+10"
            "RenderType"      = "Transparent"
            "IgnoreProjector" = "True"
            "DisableBatching" = "True"   // object-space projection per object
            "VRCFallback"     = "Hidden"  // avatars: with the shader blocked by safety settings draw nothing, not a white blob
        }
        LOD 200

        // UNNAMED, like the liquid's. A named grab is copied once per FRAME by
        // whichever object draws first, so every other camera that frame samples a
        // copy taken for a different view and the glass blinks. Taken at 3010, so
        // unlike the liquid's it has the pour in it, which is what refraction
        // through the glass should be bending.

        Pass
        {
            Name "Crown"
            // BEFORE the GrabPass, not after the glass. After it, the crown
            // draws over everything, because the glass passes have ZWrite Off and
            // so nothing of theirs ever occludes it. Merely moving it first is not
            // enough either: the near wall composites the grab at alpha 1, and a
            // grab taken before the crown does not contain it, so the cap gets
            // erased again. Drawn before the grab, it is IN the grab, so the glass
            // shows it through the tint and even refracts it, while its depth
            // write keeps the far wall behind it correctly hidden.
            Cull Off
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment fragCap
            #pragma multi_compile_instancing
            #pragma multi_compile_fog
            #pragma target 4.0
            #pragma shader_feature_local _LIGHTVOLUMES_ON
            ENDCG
        }

        GrabPass { }

        CGINCLUDE
            #include "UnityCG.cginc"
            // the liquid's surface solve, so the waterline here is the same one the
            // liquid draws rather than a second guess at it
            #include "BottleLiquidCommon.cginc"
            #include "BottleLightVolumes.cginc"

            half4 _GlassTint, _LabelLight, _WearTint, _LiquidGlowColor;
            float _LiquidGlow, _LiquidGlowFalloff, _LiquidGlowFade, _LabelBacklight;
            float _ClingScale, _ClingFresnel, _ClingBrightness;
            float _ClingCore, _ClingShade, _ClingGlint, _ClingGloss;
            float _ClingRound, _ClingLens, _ClingWhite, _ClingSpin;
            float _ClingGlintAA;
            float4 _ClingLightDir;
            float _CapOff, _CapGloss, _CapF0, _CapBlur, _CapAmbient, _CapRidge, _CapIsCork;
            float4 _HeelBand;
            float _HeelRibs, _HeelDepth, _SeamDepth, _SeamWidth;
            float _PuntRadius, _PuntDepth, _PuntRing, _PuntRings, _PuntRingDepth;
            sampler2D _FoilNormal;
            half4 _CapColor;
            float4 _FoilBand;
            float4 _CorkBand;
            half4  _CorkColor;
            float  _CorkGrain;
            half4 _FoilColor;
            float _FoilGloss, _FoilCrinkle, _FoilF0, _FoilBlur, _FoilAmbient;
            sampler2D _ClingTex;
            float _FresnelPower, _ReflectStrength, _ReflectMip, _GlassIOR;
            float _SmudgeStrength, _SmudgeHaze, _ScratchGlint, _ScratchFrost;
            float _WearRough;
            float4 _WearRoughMix;
            float _GrabRefraction, _RefractStrength, _GlassThickness;
            float _Bloom, _BloomIntensity;
            float _NormalStrength, _LabelGain, _LabelGloss, _WearStrength;
            float _LabelLightInfluence, _LabelRotate;
            float4 _ProjectY;
            samplerCUBE _EnvCube;
        float _EnvProbe;
        // The environment cube, or the reflection probe the renderer is lit by when
        // _EnvProbe is on. A world's own probe is what its bottles should be seeing
        // anyway, and an avatar has no cubemap of the world to assign at all, so this
        // is what the avatar materials use: unity_SpecCube0 is the probe blend Unity
        // hands every renderer, decoded through that probe's HDR settings. A uniform
        // branch, so the cost is one sample either way.
        half3 EnvCube (float3 dir, float mip)
        {
            half3 env;
            UNITY_BRANCH
            if (_EnvProbe > 0.5)
            {
                half4 c = UNITY_SAMPLE_TEXCUBE_LOD(unity_SpecCube0, dir, mip);
                env = DecodeHDR(c, unity_SpecCube0_HDR);
            }
            else env = texCUBElod(_EnvCube, float4(dir, mip)).rgb;
            return env;
        }

            sampler2D _LabelTex, _BumpMap, _WearTex;
            UNITY_DECLARE_SCREENSPACE_TEXTURE(_GrabTexture);
            uniform float _VRChatMirrorMode;

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float2 uv2    : TEXCOORD1;   // x = 1 on the crown cap
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos     : SV_POSITION;
                float3 wp      : TEXCOORD0;
                float3 nrm     : TEXCOORD1;
                float4 grabPos : TEXCOORD2;
                float4 objPos  : TEXCOORD4;   // w = carbonation activity
                float4 plane   : TEXCOORD5;   // liquid surface, xyz normal + w offset
                float  cap     : TEXCOORD6;   // 1 on the crown cap
                UNITY_FOG_COORDS(3)
                UNITY_VERTEX_OUTPUT_STEREO
            };

            v2f vert (appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
                // The cap is a shape key evaluated HERE rather than a Unity blend
                // shape. Blend shapes need a SkinnedMeshRenderer, which transforms
                // through the bind pose and would take v.vertex and unity_ObjectToWorld
                // out of the object space that the cylindrical projection and the
                // liquid surface solve both stand on. Collapsing the tagged vertices
                // onto the origin makes every cap triangle degenerate, so it
                // rasterises nothing at all.
                o.cap = v.uv2.x;
                v.vertex.xyz *= 1.0 - _CapOff * v.uv2.x;

                o.pos = UnityObjectToClipPos(v.vertex);
                o.wp  = mul(unity_ObjectToWorld, v.vertex).xyz;
                BottleSurface surf = BottleSolveSurface();
                o.plane  = surf.plane;
                o.objPos = float4(v.vertex.xyz, surf.fizz);
                o.nrm = UnityObjectToWorldNormal(v.normal);
                o.grabPos = ComputeGrabScreenPos(o.pos);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            // one display step of interleaved gradient noise on the output, so the
            // smooth pour behind the wall and the wall's own gradients do not
            // land on an 8-bit target as contour lines (see the pour's Dither8)
            half3 Dither8 (half3 col, float2 px)
            {
                float n = frac(52.9829189 * frac(dot(px, float2(0.06711056, 0.00583715))));
                return col + (n - 0.5) * (2.0 / 255.0);
            }

            half4 frag (v2f i, fixed facing : VFACE) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                // With culling off the back faces arrive with their normal pointing
                // away, so every one of them reads as pure grazing angle and mirrors
                // the sky. VFACE flips them back toward the viewer.
                float3 N = normalize(i.nrm) * (facing >= 0 ? 1.0 : -1.0);
                // per-eye camera position: _WorldSpaceCameraPos is the centered
                // head under stereo, which flattens fresnel parallax
            #if defined(USING_STEREO_MATRICES)
                float3 camPos = unity_StereoWorldSpaceCameraPos[unity_StereoEyeIndex];
            #else
                float3 camPos = _WorldSpaceCameraPos.xyz;
            #endif
                float3 V = normalize(camPos - i.wp);

                // cylindrical projection: angle around the bottle axis by height
                float2 uv;
                uv.x = atan2(i.objPos.z, i.objPos.x) * 0.15915494 + 0.5
                     + _LabelRotate * (1.0 / 360.0);   // aim the print without turning the mesh
                uv.y = (i.objPos.y - _ProjectY.x) / max(_ProjectY.y - _ProjectY.x, 1e-4);

                // atan2 wraps at the back, and across that wrap ddx/ddy read a full
                // turn instead of a pixel, which picks the smallest mip and smears
                // the seam. Take the gradients from a half-turn-rotated copy of the
                // coordinate wherever that one is the continuous one.
                float2 uvW = float2(frac(uv.x + 0.5), uv.y);
                float2 dx = ddx(uv), dy = ddy(uv);
                float2 dxW = ddx(uvW), dyW = ddy(uvW);
                if (dot(dx, dx) + dot(dy, dy) > dot(dxW, dxW) + dot(dyW, dyW))
                {
                    dx = dxW;
                    dy = dyW;
                }

                // tangent frame from the bottle axis, so the mesh needs no tangents
                float3 axisW = normalize(mul((float3x3)unity_ObjectToWorld, float3(0, 1, 0)));

                // The cylindrical projection DEGENERATES on the base. u is atan2
                // about the bottle axis, so across a flat base it sweeps a whole turn
                // around the centre, and v is height, which does not change across
                // that base at all: every map read with it is dragged into a radial
                // starburst out of a single texel row. The tangent frame goes the
                // same way, because cross(axis, N) collapses exactly as N turns to
                // face along the axis. That is the smear, and the reason the bottom
                // of the bottle read as rays rather than as moulded glass.
                //
                // So the base gets a planar disc projection in object XZ and a frame
                // off the object own axes. abs() of the axial alignment rather than
                // the signed value, because the INSIDE of the base is a back face and
                // VFACE has already flipped its normal back toward the viewer.
                // Gradients are taken HERE, out of the branch below: ddx/ddy inside
                // non-uniform flow is undefined, and a base sampled on a neighbouring
                // wall derivative picks a nonsense mip.
                half   axial = abs(dot(normalize(i.nrm), axisW));
                half   onBase = smoothstep(0.55, 0.88, axial)
                              * (1.0 - smoothstep(0.06, 0.14, uv.y));
                // divided by the HEIGHT, so the base carries the same texel density
                // the wall has in v and the grain does not change size at the heel
                float2 buv = i.objPos.xz / max(_ProjectY.y - _ProjectY.x, 1e-4) + 0.5;
                float2 bdx = ddx(buv), bdy = ddy(buv);
                float  rOut = max(_BoundsY.z + _GlassThickness, 1e-4);
                float  rN   = length(i.objPos.xz) / rOut;
                float  rNpx = max(abs(ddx(rN)), abs(ddy(rN)));

                half4 label = tex2Dgrad(_LabelTex, uv, dx, dy);
                // one fetch, two masks: r is grime, g is handling smudges
                half4 wearS  = tex2Dgrad(_WearTex, uv, dx, dy);
                half  wear   = wearS.r * _WearStrength;
                half  smudge = saturate(wearS.g * _SmudgeStrength);
                half  scratch = wearS.b;
                half3 nTex  = UnpackNormal(tex2Dgrad(_BumpMap, uv, dx, dy));
                nTex.xy *= _NormalStrength;

                float3 T = cross(axisW, N);
                T = (dot(T, T) > 1e-6) ? normalize(T) : float3(1, 0, 0);
                float3 B = cross(N, T);
                float3 Np = normalize(T * nTex.x + B * nTex.y + N * nTex.z);

                if (onBase > 0.001)
                {
                    float3 bT = normalize(mul((float3x3)unity_ObjectToWorld, float3(1, 0, 0)));
                    float3 bB = normalize(mul((float3x3)unity_ObjectToWorld, float3(0, 0, 1)));
                    half3  nB = UnpackNormal(tex2Dgrad(_BumpMap, buv, bdx, bdy));
                    nB.xy *= _NormalStrength;
                    Np = normalize(lerp(Np, normalize(bT * nB.x + bB * nB.y + N * nB.z),
                                        onBase));

                    // the grime and the scuffs are on the base too, and reading them
                    // off the wall coordinate strings them out along the same rays
                    half4 wB = tex2Dgrad(_WearTex, buv, bdx, bdy);
                    wear    = lerp(wear,    wB.r * _WearStrength,             onBase);
                    smudge  = lerp(smudge,  saturate(wB.g * _SmudgeStrength), onBase);
                    scratch = lerp(scratch, wB.b,                             onBase);

                    // A moulded base is CONCENTRIC: a bearing ring just inside the
                    // heel that the bottle actually stands on, a punt domed up from
                    // it to the centre, and the faint rings the mould leaves. The
                    // punt is a paraboloid, so its slope grows linearly out of the
                    // centre and goes flat in the middle. The rings take the same
                    // per-pixel fade the heel knurl does, or they alias into crawling
                    // moire the moment you step back from the bottle.
                    float3 rad = i.objPos.x * bT + i.objPos.z * bB;
                    rad = (dot(rad, rad) > 1e-12) ? normalize(rad) : bT;
                    half t     = saturate(rN / max(_PuntRadius, 1e-3));
                    half slope = -t * _PuntDepth;
                    half bd    = (rN - _PuntRadius) * 14.0;
                    half bear  = exp(-bd * bd) * _PuntRing;
                    half ringFade = saturate(1.0 - rNpx * _PuntRings * 2.5);
                    half rings = sin(rN * 6.2831853 * _PuntRings) * ringFade
                               * _PuntRingDepth
                               * (1.0 - smoothstep(_PuntRadius - 0.06, _PuntRadius, rN));
                    Np = normalize(Np + rad * ((slope + bear + rings) * onBase));
                }

                // Moulded-in relief, analytic rather than baked: a knurled ring
                // round the heel and the two parison seams the mould halves leave
                // up the body. Both are pure circumferential features, so they
                // perturb along T and need no extra texture.
                //
                // A hundred ribs round a bottle go sub-pixel the moment you step
                // back, and a sine sampled below Nyquist does not fade out, it
                // aliases into crawling moire. So the amplitude is killed by how
                // many ribs fall in a pixel, taken from the uv gradients that are
                // already computed here for the mip selection.
                half heel = smoothstep(_HeelBand.x, _HeelBand.x + 0.004, uv.y)
                          * (1.0 - smoothstep(_HeelBand.y - 0.006, _HeelBand.y, uv.y));
                half ribsPerPx = max(abs(dx.x), abs(dy.x)) * _HeelRibs;
                half ribFade = saturate(1.0 - ribsPerPx * 2.5);
                half ribs = sin(uv.x * 6.2831853 * _HeelRibs) * ribFade * heel;

                // The seams sit half a turn apart and run the whole height; a
                // triangular ridge rather than a sine, because a mould join is a
                // crease with a defined edge. OFF by default: the glass normal map
                // already bakes two seams at u 0.25 and 0.75, so enabling this puts
                // four on a bottle that should have two. It is kept for a mesh or a
                // normal map that does not carry them.
                half su = abs(frac(uv.x * 2.0) - 0.5) * 2.0;
                half seam = (1.0 - smoothstep(0.0, _SeamWidth * 2.0, su * 0.5))
                          * (1.0 - smoothstep(0.86, 0.98, uv.y));
                Np = normalize(Np + T * (ribs * _HeelDepth + seam * _SeamDepth));

                // Schlick, with F0 DERIVED from the refractive index rather than
                // dialled separately: F0 = ((n-1)/(n+1))^2, which is 0.043 for glass
                // at 1.52 against air. One physical number then drives both how much
                // the surface mirrors and how hard it bends what is behind it, so
                // they can never be set to disagree. Glass reflects about 4% face-on
                // and only approaches a mirror near grazing; a bare pow with a low
                // exponent and no F0 spreads that mirror over the whole surface,
                // which reads as a milky film rather than as glass.
                half f0r = (_GlassIOR - 1.0) / (_GlassIOR + 1.0);
                half glassF0 = f0r * f0r;
                half ndv = saturate(dot(Np, V));
                half fres = glassF0 + (1 - glassF0) * pow(1 - ndv, _FresnelPower);
                // Dirt and damage change how SMOOTH the glass is, not just how
                // bright it is. Grime is a film of scattering particles, a smudge is
                // a smeared layer of grease with its own microrelief, and a scratch
                // is a trench: all three destroy the correlation between incoming and
                // outgoing directions, which is exactly what roughness IS. Dimming
                // the mirror and leaving it mirror-SHARP, which is all this used to
                // do, gives clean glass at lower contrast - the reflection still
                // resolves the horizon and the sun through a thumbprint.
                //
                // A blurrier probe fetch is the cheap and correct answer here: the
                // cube's mip chain is a roughness prefilter already, so worn glass
                // just reads further up it. Weighted per channel because they do not
                // scatter equally - grime is the worst, a scratch is a narrow groove
                // that still mirrors along its length.
                half rough = saturate(wear     * _WearRoughMix.x
                                    + smudge   * _WearRoughMix.y
                                    + scratch  * _WearRoughMix.z);
                half reflMip = min(_ReflectMip + rough * _WearRough, 7.0);
                half3 refl = EnvCube(reflect(-V, Np), reflMip);
                refl *= lerp(1.0, 0.25, wear);   // grime kills the mirror too
                if (_Bloom > 0.5) refl *= _BloomIntensity;

                half3 tint = _GlassTint.rgb * lerp(half3(1, 1, 1), _WearTint.rgb, wear);

                // Carbonation collects on the inside of the wall and sits there
                // until it is knocked loose. It has to be solved BEFORE the backdrop
                // is sampled: a bubble is a pocket of gas against the inner face and
                // what it does to the view is BEND what is behind it, so a field read
                // after the grab can only ever be printed on top of the image it was
                // supposed to displace. That is what made these read as rings drawn
                // on the glass rather than as anything sitting in the pour.
                //
                // Coverage (r) is flat-topped so the rim lands where a shell really
                // turns edge-on; the normal comes off the DOME (b) instead, because
                // a flat top has no gradient through its interior and a normal built
                // from coverage only ever tilts at the outline - which collapses the
                // glint onto the rim and leaves the middle dead flat.
                float h = dot(i.plane.xyz, i.wp) - i.plane.w;
                half below = smoothstep(0.0, _LiquidGlowFade, -h);
                // Round pockets, not streaks. The cylindrical projection is not
                // area preserving - u is one whole turn whatever the radius is
                // while v is the whole height - so a square tile lands on the glass
                // as a tall narrow one, and bubbles sampled through it come out as
                // vertical smears rather than as anything spherical. Square the tile
                // up against the BODY radius, which is where the pour is actually
                // seen through the wall. The turn count has to stay an INTEGER or
                // the field does not meet itself at the back seam.
                float  clTU = max(round(_ClingScale), 1.0);
                float  clTV = clTU * (_ProjectY.y - _ProjectY.x)
                            / max(6.2831853 * _BoundsY.z, 1e-4);
                float2 clT  = float2(clTU, clTV);

                // The pockets turned rigidly with the glass, 1:1 - the last detail
                // field in the system still locked to the object, when the pour's own
                // bubbles have been gravity mapped from the start. Some of that lock
                // is right, because a bubble really is stuck to the wall, but a FULL
                // one reads as a pattern painted on the outside and carried round with
                // it, which is distracting exactly in the moment you turn the bottle
                // to look at it.
                //
                // Measuring u from a fixed WORLD direction instead of the object's own
                // X lets the glass slide past the pockets as it spins. The difference
                // between the two is the bottle's heading about gravity and nothing
                // else - atan2 of a rotated vector is the angle plus the rotation - so
                // it is a constant offset per object: no second projection, no
                // smearing when it is blended, and the existing uv gradients still
                // describe it exactly, because a constant has no derivative.
                //
                // Only the CLING moves. The label, the wear and the normal map are
                // printed on the glass and stay with it.
                float3 xW  = mul((float3x3)unity_ObjectToWorld, float3(1, 0, 0));
                float  yaw = atan2(xW.z, xW.x) * 0.15915494;
                float2 clUV = float2(uv.x + yaw * (1.0 - _ClingSpin), uv.y);
                float2 clSUV = clUV * clT;
                float2 clDX = dx * clT, clDY = dy * clT;
                half4 cl = tex2Dgrad(_ClingTex, clSUV, clDX, clDY);
                // Pockets cling to the WALL. The base is a thick moulded punt seen
                // through the length of the bottle, and carpeting it with the wall
                // field is what put a starburst of half-bubbles across the bottom.
                half   clAmt = i.objPos.w * below * (1.0 - onBase);
                half   clCov = cl.r * clAmt;
                // The pocket's normal is the shell's own, stored in the map (B, A as
                // x and y of the unit sphere cap), which bilinear filtering hands
                // back exactly at any magnification. It used to be differenced from
                // a height channel, per texel step, and that was piecewise constant
                // under bilinear (facets, rings) and rippled once per texel under a
                // Hermite blend (nested lines).
                float2 clG   = (cl.ba * 2.0 - 1.0) * _ClingRound;
                float3 clN   = normalize(float3(clG, sqrt(saturate(1.0 - dot(clG, clG)))));

                half3 glass;
                half  glassA;
                if (_GrabRefraction > 0.5 && _VRChatMirrorMode == 0)
                {
                    // Bend the view ray by the glass's own index and sample where
                    // it LEAVES the vessel, projected back to the screen: the same
                    // treatment the pour gets, and the reason the two indices read
                    // differently rather than just at different strengths. Nudging
                    // along the normal in screen space cannot lens at all, and doing
                    // it before the perspective divide scales the offset by 1/w and
                    // wraps the grab once the bottle is close.
                    // From the CENTRE eye under stereo: two eyes bending two rays
                    // displace the head behind the wall by two different offsets,
                    // and a difference in offset is a difference in disparity, so
                    // the foam sat at a depth of its own. One offset, seen by both
                    // eyes, keeps the image at the depth of what it shows.
                #if defined(USING_STEREO_MATRICES)
                    float3 rdG = normalize(i.wp - (unity_StereoWorldSpaceCameraPos[0]
                                                 + unity_StereoWorldSpaceCameraPos[1]) * 0.5);
                #else
                    float3 rdG = normalize(i.wp - camPos);
                #endif
                    // The pockets sit on the INNER face, so they bend what comes
                    // through the wall and leave the outer surface alone. Perturbing
                    // the shared normal instead would put their relief into the
                    // fresnel and the reflection too, which is a bottle with bumps
                    // on the OUTSIDE - and the ring would still not lens, because a
                    // reflection moving is not the backdrop moving.
                    // Bent by the PROFILE's normal, not the mesh's and not the map's.
                    // The normal map is scuffs, seams and the label step, and it
                    // belongs to the reflection; fed into the slab offset it rippled
                    // the image of the head along both sides of the neck, a wobble
                    // of a few pixels per scratch that grew with the incidence angle
                    // until the band's outline waved. The mesh normal has a hard
                    // crease where the shoulder cone meets the neck, and the offset
                    // jumped with it: a notch in the band's outline at every crease.
                    // The vessel profile is the same cone and cylinders, so its
                    // normal is taken with the slope averaged over a centimetre,
                    // which is a rounded shoulder, which is what a bottle has. The
                    // base and the lip are not part of the profile and keep the mesh.
                    float3 pO    = i.objPos.xyz;
                    float  rXZ   = max(length(pO.xz), 1e-5);
                    float  dyP   = 0.006;
                    float  slope = (VesselRadius(pO.y + dyP) - VesselRadius(pO.y - dyP))
                                 / (2.0 * dyP);
                    float3 nProfO = normalize(float3(pO.x / rXZ, -slope, pO.z / rXZ));
                    float3 Nr    = UnityObjectToWorldNormal(nProfO);
                    half   capW  = smoothstep(0.25, 0.6, axial - abs(nProfO.y));
                    // a square or a flat section has faces the round profile knows
                    // nothing about: there the mesh normal is the right one
                    float3 prG = VesselProfile(pO.y);
                    capW = max(capW, max(smoothstep(2.0, 3.0, prG.y),
                                         1.0 - smoothstep(0.9, 0.98, prG.z)));
                    Nr = normalize(lerp(Nr, N, capW));
                    Nr *= (dot(Nr, N) < 0.0) ? -1.0 : 1.0;
                    float3 NpIn = normalize(Nr + (T * clN.x + B * clN.y)
                                                 * (clCov * _ClingLens));
                    float3 rdRef = refract(rdG, NpIn, 1.0 / _GlassIOR);
                    rdRef = (dot(rdRef, rdRef) > 1e-6) ? normalize(rdRef) : rdG;
                    // Across the WALL, not across the bore. This used to run the
                    // refracted ray to the far side of the cylinder, which models a
                    // solid glass rod: a lens whose displacement scales with the
                    // bottle's diameter and peaks at grazing incidence, which is most
                    // of what you see looking down at one. A bottle is a thin shell.
                    // The ray crosses the wall, refracts back at the inner face and
                    // resumes its original heading, displaced sideways by the slab
                    // offset alone, which goes with the 4 mm wall rather than the
                    // 60 mm bore.
                    //
                    // And it FADES toward the silhouette. A grazing ray really is
                    // displaced by the whole wall, inward, which on the screen is
                    // sideways: the glass at the outline showed the head from four
                    // millimetres inside, so the band read wider than the neck it
                    // sat in and its sides bowed out where the wall turned edge-on,
                    // and from below the crown's rim was dragged off the band it
                    // belongs to. What a real bottle does there is a second
                    // refraction at the curved inner face that a screen-space grab
                    // cannot follow anyway. So the slab offset is taken in full where
                    // the wall faces the eye and let go by the time it is edge-on,
                    // where the wall shows what is straight behind it.
                    float  objScale = length(unity_ObjectToWorld._m00_m10_m20);
                    float  graze = saturate(dot(-rdG, Nr));
                    float  tWall = (_GlassThickness * objScale)
                                 / max(dot(rdRef, -Nr), 0.2)
                                 * smoothstep(0.0, 0.7, graze);
                    float3 exitW = i.wp + rdRef * tWall;
                    float4 esp = ComputeScreenPos(UnityWorldToClipPos(exitW));
                    float2 straightUV = i.grabPos.xy / max(i.grabPos.w, 1e-4);
                    float2 bentUV     = esp.xy / max(esp.w, 1e-4);
                    // No guard at the WATERLINE any more, and the history is worth
                    // keeping. A white ale lying down once wore a band of foam under
                    // its surface: at grazing angles the floored 1/cos let the slab
                    // offset reach centimetres and vary fast, and it copied the
                    // crown's raft onto the wall below the level. Every guard that
                    // followed was a cure worse than that: a switch to the straight
                    // sample where the offset would cross drew a dark strip along
                    // every head (the straight sample sits millimetres off the bent
                    // one on the inner wall); a taper to zero at the line, on the
                    // outer wall's crossing or on the drawn line or on the content's
                    // height, ramped the offset's sideways part over a few
                    // millimetres and SHEARED the foam just above the line into a
                    // chevron strip, plainly visible at full resolution. The cause
                    // was the size and the swing of the offset, never the crossing.
                    // With the offset faded toward the silhouette and bent by the
                    // profile's normal it is a few millimetres at most and smooth,
                    // and a smooth offset shifts the line, the head and the pour
                    // together, which is what glass does.
                    float2 guv = saturate(lerp(straightUV, bentUV, _RefractStrength));
                    half3 seen = UNITY_SAMPLE_SCREENSPACE_TEXTURE(_GrabTexture, guv).rgb;
                    // Tint accumulates with PATH LENGTH through the wall, not at a
                    // flat rate. The shell has no modelled thickness, but the ray
                    // still crosses more of it the further from head-on you are, and
                    // that goes as 1/cos. Without it the grab path loses the deep
                    // edges the blended path had and the bottle reads as clear.
                    // A smudge is grease, and grease SCATTERS. It does not darken the
                    // glass so much as stop it carrying a sharp image, so it is applied
                    // to the TRANSMITTED image rather than to the tint: what is behind
                    // the bottle goes vague while the glass itself stays as bright as
                    // the clean glass beside it. Do it the other way, as a grey overlay
                    // on the surface, and a thumbprint reads as a decal stuck on the
                    // outside. Scattering toward the ambient the surface already sees
                    // stands in for a blurred grab; a real blur would want mips the
                    // GrabPass does not have.
                    half3 haze = EnvCube(Np, _SmudgeHaze);
                    if (_Bloom > 0.5) haze *= _BloomIntensity;
                    // a scuff frosts the glass along its groove as well as catching
                    // light, so it costs transmission the same way a smudge does
                    seen = lerp(seen, haze, saturate(smudge + scratch * _ScratchFrost));

                    half thick = saturate(_GlassTint.a / max(ndv, 0.14));
                    glass = lerp(seen, tint, thick) + refl * fres * _ReflectStrength;
                    // The groove itself is already in the normal map, so the shape of
                    // the scuff lights correctly on its own. What a mask adds is the
                    // BRIGHTNESS: a fresh scratch is a mirror at the bottom of a
                    // trench and flares far past the surrounding glass, which no
                    // normal perturbation on a 4 percent fresnel will ever do.
                    glass += scratch * _ScratchGlint
                           * EnvCube(reflect(-V, Np), 1.0);
                    // Composited, not blended. Blending leaves the refracted image
                    // at whatever alpha the glass happens to have, about a quarter,
                    // and a quarter-strength refraction is no refraction at all. The
                    // cap's interior used to be the reason to blend; it has its own
                    // opaque pass now, so this can go back to replacing.
                    glassA = 1;
                }
                else
                {
                    glass = tint + refl * fres * _ReflectStrength;
                    // grime frosts the glass a little, but it must not opaque it:
                    // the pour behind is the point of a see-through bottle
                    glassA = saturate(_GlassTint.a + fres * _ReflectStrength
                                    + wear * 0.12 + smudge * 0.35 + scratch * 0.3);
                }

                // A cork is an opaque diffuse cylinder plugging the bore, so where it
                // is, the glass stops transmitting and backs onto it instead. That
                // makes it a band in v exactly like the foil is, and it costs one
                // fetch: no geometry, because there is nothing to see round the back
                // of a plug that fills the neck.
                //
                // Default band is (0, 0), which masks to nothing, so every bottle that
                // does not ask for a cork is untouched.
                half corkMask = smoothstep(_CorkBand.x, _CorkBand.x + 0.004, uv.y)
                              * (1.0 - smoothstep(_CorkBand.y - 0.004, _CorkBand.y, uv.y));
                if (corkMask > 0.001)
                {
                    // Cork is granulated bark, so the grain runs finer ACROSS the plug
                    // than along it - the wear map's grime channel at an anisotropic
                    // scale is close enough and is a tap this shader already owns.
                    half ck = tex2Dgrad(_WearTex, uv * float2(9.0, 26.0),
                                        dx * float2(9.0, 26.0),
                                        dy * float2(9.0, 26.0)).r;
                    half3 ckAmb = EnvCube(Np, 4);
                    // diffuse and matt: it takes the probe along its own normal and
                    // turns away at the silhouette like any cylinder, and it gets none
                    // of the glass's mirror - that is added back over the top
                    half3 cork = _CorkColor.rgb * ckAmb
                               * (0.55 + 0.45 * saturate(ndv))
                               * lerp(1.0, 0.45 + 1.1 * ck, saturate(_CorkGrain));
                    glass  = lerp(glass, cork + refl * fres * _ReflectStrength, corkMask);
                    glassA = lerp(glassA, 1.0, corkMask);
                }

                // paper is diffuse, lit off the cube along its own normal, with a
                // weak sheen so it is not dead flat against the glass beside it
                // printed paper is its own colour first and lit second: taking a
                // strongly coloured probe straight makes a cream label read as
                // whatever the sky happens to be doing
#if defined(_LIGHTVOLUMES_ON)
                half3 amb = BottleProbeLight(i.wp, Np);   // the world's light volumes at the bottle
#else
                half3 amb = EnvCube(Np, 5);
#endif
                half3 lightIn = lerp(half3(1, 1, 1), amb, _LabelLightInfluence)
                              * _LabelLight.rgb * _LabelGain;
                half3 paper = label.rgb * lightIn + refl * fres * _LabelGloss;

                // Light reaching this wall has crossed the pour and arrives already
                // carrying its colour, so the glass glows with the liquid below the
                // waterline and stays a neutral shell above it. Brightest just under
                // the surface, where the path from it is shortest, and at grazing
                // angles, where you are looking along the most glass.
                // Ramped in over the first centimetre BELOW the surface, not
                // switched on at it. A hard edge here draws a second waterline a few
                // pixels off the liquid's own: same world plane, but this wall sits
                // nearer the eye than the pour does, so the two project to different
                // screen lines and the glass reads as having its own thin liquid on
                // the outside. Ramping also keeps the glow off the empty neck, which
                // a symmetric fade would have crept onto.
                half3 lit = _LiquidGlowColor.rgb * _LiquidGlow * below
                          * exp(-max(-h, 0) * _LiquidGlowFalloff) * (0.3 + 0.7 * fres);

                // the glow is light coming THROUGH the pour, so it backlights the
                // paper too; the bubbles are stuck behind that paper and must not
                // speckle through it
                // Light, not opacity. Transmitted light adds brightness to the wall;
                // it does not make glass more opaque, and folding it into alpha is
                // what turns the glow into a second translucent liquid sitting on
                // the outside of the bottle with its own fill line.
                glass += lit;

                // A gas shell is not a white wire. It is bright because it
                // REFLECTS, and what it reflects is mostly the pour immediately
                // around it, so the ring carries the BACKDROP's own colour and only
                // _ClingWhite of the foam's. Tinting it with a fixed pale colour,
                // which is all this used to do, is what made a bubble on amber glass
                // read as a bright ring stuck to the surface: nothing in the image
                // it sits on is that colour.
                //
                // The ring also goes TIGHT, because a shell only turns edge-on at
                // the very rim, and a broad one lights the whole disc evenly - which
                // is a painted dot however it is tinted. Just inside it goes dark,
                // which is what total internal reflection does to a bubble wall and
                // what gives the thing an inside. And a small off-centre glint off
                // the dome normal is the cue that actually says sphere; its
                // direction is a fixed SCREEN direction on purpose, because a
                // bubble's highlight only has to be consistent, and chasing a world
                // light through a field with no real geometry buys nothing.
                half clBand = saturate(4 * cl.r * (1 - cl.r));
                half clRim  = pow(clBand, _ClingFresnel);
                half clDark = saturate(pow(clBand, _ClingFresnel * 0.4) - clRim);
                // A highlight this tight on a bubble only a few pixels across cannot
                // be resolved. It lands on one or two pixels at full brightness and
                // reads as a hard DOT rather than as a glint - which is what the
                // square specks were, and why they got worse with fizz: more
                // pockets, every one of them carrying an unresolvable spike.
                //
                // Widening the lobe does not fix it. That was the obvious move and
                // it is the wrong one: a broader lobe over a coarse normal just
                // makes the hard patch BIGGER, which is what a gloss sweep shows -
                // by 2.5 the bubbles are blown out white and still hard edged.
                //
                // The honest fix is the standard one for sub-pixel speculars: fade
                // the glint out as the feature stops being resolvable. Texels per
                // pixel comes free from the gradients already computed for the mip.
                // Near 1:1 the glint is kept in full; once a bubble is down to a
                // couple of pixels it goes, and the rim and the shade carry the
                // read on their own, which they do perfectly well.
                float clTexPerPx = max(length(clDX), length(clDY)) * 1024.0;
                half  clRes = 1.0 / (1.0 + clTexPerPx * _ClingGlintAA);
                half clSpec = pow(saturate(dot(clN,
                                    normalize(float3(_ClingLightDir.xy, 0.55)))),
                                  _ClingGloss) * cl.r * clRes;
                // taken before the shade, so the ring reflects the pour as it was
                // rather than the darkened band it is about to sit next to
                half3 clTint = lerp(glass, _LiquidGlowColor.rgb, _ClingWhite);
                // the shaded side is a LOSS of light, so it multiplies what is
                // behind rather than laying a grey wash over it
                glass *= 1.0 - saturate(clDark * _ClingShade * clAmt);
                glass += (clRim * _ClingBrightness + cl.r * _ClingCore) * clAmt * clTint;
                // the glint stays white: it is a specular, and speculars do not take
                // the colour of the thing they sit on
                glass += clSpec * _ClingGlint * clAmt;
                // Filtered by the paper it is coming through, not added on top of
                // it: light crossing the label is blocked by the ink, so an
                // unfiltered add washes the print out and buries the logo under a
                // white band wherever there is pour behind it.
                paper += lit * _LabelBacklight * label.rgb;

                // the cap is drawn by its own pass, after these, so that a near
                // wall compositing the grab cannot erase its far side
                clip(0.5 - i.cap);

                half3 col = lerp(glass, paper, label.a);
                half  alpha = lerp(glassA, 1.0, label.a);

                // Foil neck wrap, between the paper and the crown. Metal, so it is
                // shaded like the cap rather than like the label: opaque, taking the
                // reflection instead of transmitting. Rolled foil is never flat, and
                // the crinkle is what stops it reading as a painted grey stripe.
                half foilMask = smoothstep(_FoilBand.x, _FoilBand.x + 0.005, uv.y)
                              * (1.0 - smoothstep(_FoilBand.y - 0.005, _FoilBand.y, uv.y));
                if (foilMask > 0.001)
                {
                    // A real wrinkle NORMAL, not a scalar tilt. Tilting along one
                    // axis by a grayscale can only rake the reflection sideways; a
                    // two-axis normal makes it catch and break the way creased foil
                    // does. Tiling stays INTEGER (23 around): u runs 0..1 round the
                    // bottle, so a fractional one would not meet itself at the back.
                    half3 fn = UnpackNormal(tex2Dgrad(_FoilNormal, uv * float2(23.0, 6.0),
                                                      dx * 23.0, dy * 6.0));
                    fn.xy *= _FoilCrinkle;
                    // foil keeps most of its own colour: it is a mirror, so it takes
                    // the environment through the REFLECTION term, not by being
                    // tinted by the ambient the way diffuse paper is
                    // Metal, properly. Three things separate it from a grey label:
                    // it has NO diffuse term (its colour IS its tinted reflection),
                    // its F0 is high so it mirrors at every angle rather than only
                    // at grazing the way a dielectric does, and its reflection is
                    // sharp. The crinkle tilts the NORMAL along the circumference
                    // rather than just dimming the surface, which is what breaks the
                    // mirror into vertical streaks; brightness modulation alone
                    // leaves foil looking like printed grey.
                    float3 foilN = normalize(T * fn.x + B * fn.y + Np * fn.z);
                    half fndv = saturate(dot(foilN, V));
                    half fF = _FoilF0 + (1 - _FoilF0) * pow(1 - fndv, 5);
                    half3 mRefl = EnvCube(reflect(-V, foilN), _FoilBlur);
                    if (_Bloom > 0.5) mRefl *= _BloomIntensity;
                    half3 foil = _FoilColor.rgb * (mRefl * fF * _FoilGloss + amb * _FoilAmbient);
                    col = lerp(col, foil, foilMask);
                    alpha = lerp(alpha, 1.0, foilMask);
                }

                if (_Bloom < 0.5) col = saturate(col);
                half4 c = half4(Dither8(col, i.pos.xy), alpha);
                UNITY_APPLY_FOG(i.fogCoord, c);
                return c;
            }
            // The crown, drawn opaque in its own pass so neither glass pass can
            // overwrite it. Cull Off with ZWrite On, so the near face of the cap beats
            // its own far face on depth rather than on draw order, and you can look
            // into the crown from underneath through the glass.
            half4 fragCap (v2f i, fixed facing : VFACE) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                clip(i.cap - 0.5);
                float3 N = normalize(i.nrm) * (facing >= 0 ? 1.0 : -1.0);
            #if defined(USING_STEREO_MATRICES)
                float3 camPos = unity_StereoWorldSpaceCameraPos[unity_StereoEyeIndex];
            #else
                float3 camPos = _WorldSpaceCameraPos.xyz;
            #endif
                float3 V = normalize(camPos - i.wp);
                if (_CapIsCork > 0.5)
                {
                    // A cork stopper: matt granulated bark, the recipe the neck's cork
                    // band uses, on the stopper's own geometry. Cylindrical grain on
                    // the side, planar on the top disc where the angle degenerates.
                    float3 pC  = i.objPos.xyz;
                    float3 nO  = normalize(mul((float3x3)unity_WorldToObject, N));
                    float  hC  = max(_ProjectY.y - _ProjectY.x, 1e-4);
                    float2 cuvS = float2(atan2(pC.z, pC.x) * 0.15915494 + 0.5, pC.y / hC) * float2(9.0, 26.0);
                    float2 cuvT = (pC.xz / hC + 0.5) * 26.0;
                    half   ckS = tex2Dlod(_WearTex, float4(cuvS, 0, 1.5)).r;
                    half   ckT = tex2Dlod(_WearTex, float4(cuvT, 0, 1.5)).r;
                    half   ck  = lerp(ckS, ckT, smoothstep(0.6, 0.9, abs(nO.y)));
                    half   ndvC = saturate(dot(N, V));
                    half3  ambC = EnvCube(N, 4);
                    half3  cork = _CorkColor.rgb * ambC * (0.55 + 0.45 * ndvC)
                                * lerp(1.0, 0.45 + 1.1 * ck, saturate(_CorkGrain));
                    // a whisper of the probe at grazing, the sheen of a waxed cork
                    cork += EnvCube(reflect(-V, N), 6) * pow(1.0 - ndvC, 5) * 0.08;
                    if (_Bloom < 0.5) cork = saturate(cork);
                    half4 cc = half4(cork, 1);
                    UNITY_APPLY_FOG(i.fogCoord, cc);
                    return cc;
                }
                // Pressed steel, shaded the way the foil is rather than as a grey
                // surface with a highlight added: no diffuse term, because a metal's
                // colour IS its tinted reflection; a high F0 so it mirrors at every
                // angle instead of only at grazing; and a SHARP reflection, sharper
                // than the foil's since a crown is rolled smooth where foil is
                // crinkled. The flutes already break it up through their geometry.
                // Crimp ridges down the skirt and the concentric press rings on the
                // crown, both ANALYTIC: the flute count and the rings are known
                // exactly from the geometry that made them, so they need no texture,
                // cannot mis-tile, and cost nothing at the pole where a uv map of a
                // disc would degenerate. Azimuthal on the skirt, radial on the top,
                // blended by how far up the normal is pointing.
                float3 pO  = i.objPos.xyz;
                float  ang = atan2(pO.z, pO.x);
                float  rad = length(pO.xz);
                float3 TcW = normalize(mul((float3x3)unity_ObjectToWorld,
                                           float3(-pO.z, 0, pO.x) + 1e-5));
                float3 RcW = normalize(mul((float3x3)unity_ObjectToWorld,
                                           float3(pO.x, 0, pO.z) + 1e-5));
                half up = saturate(abs(N.y));
                float3 Nc = normalize(N
                    + TcW * (sin(ang * 21.0) * _CapRidge * (1.0 - up))
                    + RcW * (sin(rad * 760.0) * _CapRidge * 0.45 * up));

                half ndv = saturate(dot(Nc, V));
                half capF = _CapF0 + (1 - _CapF0) * pow(1 - ndv, 5);
                half3 refl = EnvCube(reflect(-V, Nc), _CapBlur);
#if defined(_LIGHTVOLUMES_ON)
                half3 amb = BottleProbeLight(i.wp, Nc);   // the world's light volumes at the bottle
#else
                half3 amb = EnvCube(Nc, 5);
#endif
                if (_Bloom > 0.5) refl *= _BloomIntensity;
                half3 metal = _CapColor.rgb * (refl * capF * _CapGloss + amb * _CapAmbient);
                if (_Bloom < 0.5) metal = saturate(metal);
                half4 c = half4(metal, 1);
                UNITY_APPLY_FOG(i.fogCoord, c);
                return c;
            }
        ENDCG

        // Two passes, far wall then near, instead of one Cull Off pass. Culling off
        // draws both walls but ZWrite is off, so nothing sorts them and the back
        // label lands over the front one in whatever order the triangles happen to
        // come in. Drawing Cull Front first and Cull Back over it puts them in
        // back-to-front order, which is what an alpha-blended two-sided vessel needs.
        Pass
        {
            Name "GlassFar"
            Cull Front
            ZWrite Off
            ZTest LEqual
            Blend SrcAlpha OneMinusSrcAlpha

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            #pragma multi_compile_fog
            #pragma target 4.0
            #pragma shader_feature_local _LIGHTVOLUMES_ON
            ENDCG
        }

        Pass
        {
            Name "GlassNear"
            Cull Back
            ZWrite Off
            ZTest LEqual
            Blend SrcAlpha OneMinusSrcAlpha

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            #pragma multi_compile_fog
            #pragma target 4.0
            #pragma shader_feature_local _LIGHTVOLUMES_ON
            ENDCG
        }


    }
    FallBack Off
}
