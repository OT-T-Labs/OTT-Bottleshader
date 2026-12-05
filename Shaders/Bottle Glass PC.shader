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
    //   * Queue Transparent+10 with its own UNNAMED GrabPass (like the liquid's, see
    //     the SubShader): every liquid (2501) is already in the grab, so refraction
    //     through the glass correctly distorts the liquid behind it. The copy is
    //     paid per bottle and per camera; "OTT Labs/Bottle Glass PC Shelf" is the
    //     same shader without the grab for bottles that only stand in the background.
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
        _FoilBand   ("Foil Band (v start, v end; 0,0 = no foil)", Vector) = (0, 0, 0, 0)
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
        _HeelBand   ("Knurl Band (v start, v end; 0,0 = no knurl)", Vector) = (0, 0, 0, 0)
        _HeelRibs   ("Knurl Rib Count", Range(8, 220)) = 108
        _HeelDepth  ("Knurl Depth", Range(0, 1)) = 0.45
        _SeamDepth  ("Parison Seam Depth (0: the normal map already has them)", Range(0, 1)) = 0
        _SeamWidth  ("Parison Seam Width", Range(0.001, 0.05)) = 0.006

        [Header(Crown Cap)]
        [ToggleUI] _HasCap ("Stopper in the Mesh (crown or cork tagged uv2.x = 1; off for any other mesh)", Float) = 1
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
        #define BOTTLE_GRAB 1
        // the whole vessel lives in the include; "Bottle Glass PC Shelf" includes it with BOTTLE_GRAB 0
        #include "BottleGlassPC.cginc"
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
