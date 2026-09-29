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

Shader "OTT Labs/Bottle Liquid PC Shelf"
{
    // "OTT Labs/Bottle Liquid PC" WITHOUT its GrabPass: the shelf variant for bottles that stand in the background.
    //   A GrabPass copies the whole frame once per object and per camera (the original keeps it unnamed on purpose,
    //   see its SubShader), so a bar with thirty bottles paid thirty frame copies per pass. This variant has no
    //   screen read at all: what is behind the pour is the cubemap refraction ray, exactly what the original shows
    //   in mirrors. Same properties (minus See Through), same driver, same meshes; swap the material shader.
    //   Everything else below is the design note of the original.
    // Half-Life:Alyx style sloshing liquid for a container prop (PC only).
    //
    //   * Mesh contract: assign to a WATERTIGHT copy of the container's interior
    //     cavity, inset 1-2% from the glass wall, pivot ON the cavity axis,
    //     local +Y = container up, uniform scale. _BoundsY describes the cavity's
    //     object-space bounding cylinder (y bottom, y top, radius).
    //   * The liquid surface is the world-space plane whose XZ slope is a two-axis
    //     underdamped harmonic oscillator evaluated in CLOSED FORM from
    //     epoch-stamped state (BottleLiquidDriver stamps position + velocity at
    //     ~12 Hz only while the bottle moves; the shader animates continuously
    //     from _Time.y). Epoch contract: stamps are Time.timeSinceLevelLoad,
    //     matching _Time.y on every client (house _TriggerTime pattern).
    //   * Fill level is evaluated PER FRAME in the vertex shader from
    //     unity_ObjectToWorld: support-extent of the bounding cylinder along
    //     world up, so the level is volume-conserving to first order and correct
    //     through full inversion with no script involvement. With all epochs at
    //     their -1 idle sentinel this is a zero-Udon shelf bottle: level,
    //     gravity-correct liquid with idle shimmer.
    //   * Two passes, both cutout-style (ZWrite On, Blend Off, queue 2490):
    //     "Body" (Cull Back) = liquid seen through the side wall, clipped at the
    //     plane; "Surface" (Cull Front) = analytic ray-plane flat disc where the
    //     eye ray crosses the surface inside the vessel, true depth via SV_Depth.
    //     Depth-sorts like opaque geometry: no GrabPass, no depth texture, no
    //     screen-space reads, so glass, particles, avatars and mirrors all sort
    //     correctly by construction. The body is opaque; what is behind the
    //     pour comes from a cubemap refraction ray (house Crystal Sea precedent:
    //     explicit baked cube, does not track dynamic lights).
    //   * Shading is single-scattering transport, not a depth ramp. Light enters
    //     through the surface plane, travels down to the scattering point and
    //     back out along the view ray; both legs are Beer-Lambert over the real
    //     path length, which closes analytically (see LiquidRadiance). Per-channel
    //     coefficients (coloured absorption, near-grey scattering) are what shift
    //     the hue from amber at a thin edge to deep red-brown through a full pour,
    //     and the chord to the vessel wall is solved analytically from _BoundsY,
    //     so there is still no depth texture and no screen-space read.
    //   * Companion: "OTT Labs/Bottle Glass PC" draws the vessel around this at
    //     Queue Transparent+10.

    Properties
    {
        [Header(Liquid Body)]
        _TransmitColor    ("Absorption (colour left at Transmit Distance)", Color) = (0.77, 0.47, 0.18, 1)
        _TransmitDistance ("Transmit Distance (m)", Range(0.002, 0.3)) = 0.02
        _ScatterColor     ("Scattering Tint", Color) = (0.90, 0.62, 0.34, 1)
        _ScatterDensity   ("Scattering Density (1/m)", Range(0, 200)) = 20
        _ScatterStrength  ("Scattering Gain", Range(0, 4)) = 1
        _ScatterAniso     ("Scattering Anisotropy (forward)", Range(-0.6, 0.9)) = 0.25
        _SurfaceLight     ("Incoming Light Tint (x cube above)", Color) = (1, 1, 1, 1)
        _SideLight        ("Side Light (in through the vessel wall)", Range(0, 3)) = 0.6
        _ColorDeep    ("Submerged Color", Color) = (0.30, 0.10, 0.02, 1)
        [Header(Glow)]
        [HDR] _GlowColor  ("Glow Colour (the pour emits this)", Color) = (0, 0, 0, 1)
        _Glow             ("Glow Strength (0 = an ordinary drink)", Range(0, 8)) = 0
        _RefractEta   ("Refraction Eta (1/IOR)", Range(0.5, 1)) = 0.75
        _RefractMip   ("Refraction Blur (cube mip)", Range(0, 7)) = 3
        _FresnelPower ("Fresnel Power", Range(0.5, 8)) = 4
        _ReflectStrength ("Reflection Strength", Range(0, 1)) = 0.3
        [ToggleUI] _EnvProbe ("Environment from the Reflection Probe (off = the cube below)", Float) = 0
        [NoScaleOffset] _EnvCube ("Environment Cube", Cube) = "" {}

        [Header(Triplanar)]
        _BlendSharp ("Triplanar Blend Sharpness", Range(1, 16)) = 4

        [Header(Turbidity)]
        _Sediment        ("Sediment Density (bottom)", Range(0, 4)) = 0.4
        _SedimentFalloff ("Sediment Falloff", Range(1, 20)) = 5
        _Turbidity       ("Turbidity (uneven murk)", Range(0, 1)) = 0.25
        _TurbidityScale  ("Turbidity Scale (1/m)", Range(1, 120)) = 22
        _MeniscusWidth   ("Meniscus Width (m)", Range(0, 0.01)) = 0.0015
        _MeniscusGain    ("Meniscus Brightness", Range(0, 3)) = 0.9

        [Header(Surface)]
        _SurfaceF0    ("Surface Fresnel F0", Range(0, 0.2)) = 0.02
        _SurfaceGloss ("Surface Gloss", Range(0, 1)) = 1
        [NoScaleOffset] _RippleTex ("Ripple Normal (world XZ)", 2D) = "bump" {}
        _RippleScale    ("Ripple Scale (1/m)", Range(0.5, 60)) = 40
        _RippleSpeed    ("Ripple Scroll (m/s)", Range(0, 2)) = 0.15
        _RippleStrength ("Ripple Strength", Range(0, 1)) = 0.35
        _RippleFizz     ("Ripple from Carbonation (share of the agitated amount)", Range(0, 1)) = 0.3

        [Header(Foam)]
        _FoamColor      ("Foam Color", Color) = (1, 0.95, 0.85, 1)
        _FoamTexScale   ("Foam Texture Scale (1/m)", Range(1, 400)) = 90
        _FoamMaxShare   ("Head max share of the contents", Range(0, 1)) = 0.3
        _FoamLiquidShare ("Head liquid fraction (how far the beer line drops per unit of head)", Range(0, 1)) = 0.12
        _FoamClingDrain ("Foam left on the glass after a move drains away over (s)", Range(0.2, 15)) = 2
        _FoamClingLag   ("The line the foam is left on trails the surface by (s)", Range(0.1, 10)) = 1.5
        _FoamDissolve   ("Foam a drained bottle keeps subsides over (s)", Range(0.5, 60)) = 5
        _FoamResidueThick ("Residue film thickness when fresh (fraction of a head)", Range(0.05, 1)) = 0.5
        _FoamResidueLace ("Residue openness when fresh (0 = closed sheet)", Range(0, 1)) = 0.35
        _FoamUpPrev     ("Foam rest line up, object space (script-driven)", Vector) = (0, 1, 0, 0)
        _FoamUpEpoch    ("Foam rest line epoch (script-driven, -1 = none)", Float) = -1
        _FoamGain       ("Foam Brightness", Range(0, 4)) = 1.6
        _FoamWhiten     ("Foam Whitening with Density", Range(0, 4)) = 1.6
        _FoamDepth      ("Foam Depth (object units)", Range(0, 0.04)) = 0.018
        _FoamMarchAcross ("Foam march travel ACROSS the surface, at most (cells)", Range(0.05, 2)) = 0.3
        _FoamDensity    ("Foam Density (optical depth over that)", Range(0.5, 24)) = 16
        _FoamWet        ("Foam Wetness at the waterline", Range(0, 1)) = 0.8
        _FoamWetClear   ("Wet Foam Clarity (how much the pour shows through)", Range(0, 1)) = 0.72
        _FoamWetTint    ("Wet Foam Staining (takes the pour's colour)", Range(0, 1)) = 0.8
        _FoamDepthDark  ("Foam Depth Shading (crevice darkening)", Range(0, 1)) = 0.55
        _FoamBump       ("Foam Lump Relief", Range(0, 30)) = 4
        _FoamBumpStep   ("Foam Relief Sample Step (object units)", Range(0.0002, 0.01)) = 0.0006
        _FoamBumpLight  ("Foam Lump Lighting", Range(0, 1)) = 1
        _FoamLightMip   ("Foam Light Sharpness (cube mip)", Range(0, 7)) = 2.5
        _FoamKeyDir     ("Foam Key Light Direction (world)", Vector) = (0.6, 0.55, 0.45, 0)
        _FoamKey        ("Foam Key Strength", Range(0, 1.5)) = 1.3
        _FoamSceneLight ("Foam takes the scene's light probes over the cube", Range(0, 1)) = 0.7
        _FoamLumpy      ("Foam Top Unevenness", Range(0, 0.9)) = 0.35
        _FoamBreak      ("Head Break-up Height (raft ruptures below this, m)", Range(0, 0.05)) = 0.007
        _FoamBreakSoft  ("Head Break-up Edge", Range(0.01, 0.5)) = 0.13
        _FoamMoundStep  ("Foam Mound Sample Step (object units)", Range(0.001, 0.03)) = 0.004
        _FoamMoundScale ("Foam Mound Scale (1/m, low = bigger mounds)", Range(1, 40)) = 4
        _FoamDome       ("Foam Dome (head rises off the wall)", Range(0, 1)) = 0.45
        _FoamCluster    ("Foam Cluster Contrast", Range(0, 1)) = 0.7
        _FoamClusterScale ("Foam Cluster Scale (x tex scale)", Range(0.02, 0.5)) = 0.11
        _FoamBreakup    ("Foam Tile Breakup (2nd octave mix)", Range(0, 0.5)) = 0.5
        _FoamWarp       ("Foam Tile Break (domain warp)", Range(0, 0.06)) = 0
        _FoamCling      ("Foam Cling Above Line (object units)", Range(0, 0.08)) = 0.03
        _FoamDrip       ("Foam Drip Raggedness", Range(0, 1)) = 0.35
        _LegsDrain      ("Legs Drain Rate (1/s; the film of a still spirit)", Range(0.2, 10)) = 4
        _LegsTint       ("Legs Film Tint (how much of the pour's colour the film carries)", Range(0, 1)) = 0.12
        _LegsSheen      ("Legs Film Sheen (grazing reflection of the wet film)", Range(0, 1)) = 0.15
        _FoamLightInfluence ("Foam Light Influence (0 = own colour)", Range(0, 1)) = 0.55
        _FoamHeight     ("Head Height above the waterline (m)", Range(0, 0.06)) = 0.006
        _FoamHeightAgit ("Head Height Agitation Bonus (m)", Range(0, 0.08)) = 0.02
        _FoamSettle     ("Foam Settling Rate (1/s, 0 never clears)", Range(0, 0.5)) = 0.035
        _FoamResidual   ("Foam Residual (skim that never clears)", Range(0, 0.5)) = 0.07
        _FoamWidth      ("Head Soak below the waterline (m)", Range(0, 0.05)) = 0.004
        _FoamWidthAgit  ("Head Soak Agitation Bonus (m)", Range(0, 0.08)) = 0.02

        [Header(Carbonation)]
        [NoScaleOffset] _BubbleTex ("Bubble Map (r bubbles, g noise)", 2D) = "black" {}
        [NoScaleOffset] _WallBubbleTex ("Wall Bubble Map (r bubbles, g release phase, ba normal)", 2D) = "black" {}
        _Carbonation    ("Carbonation", Range(0, 1)) = 0.5
        _FizzSettle     ("Settle Rate (1/s; a closed bottle goes still)", Range(0.01, 2)) = 0.12
        _OpenFizz       ("Open Bottle Fizz (steady outgassing)", Range(0, 1)) = 0.5
        _Opened         ("Bottle Opened (script-driven)", Range(0, 1)) = 0
        _BubbleScale    ("Bubble Scale (1/m)", Range(1, 200)) = 60
        _BubbleFineScale ("Fine Bubble Size (x, higher is smaller)", Range(1, 6)) = 2.4
        _BubbleFineRise ("Fine Bubble Rise (x, small bubbles rise slower)", Range(0.05, 1)) = 0.42
        _BubbleFineMix  ("Fine Bubble Amount", Range(0, 1)) = 0.6
        _BubblePile     ("Bubbles Collecting Under The Surface", Range(0, 2)) = 0.8
        _BubblePileDepth ("Collecting Band Depth (m)", Range(0.002, 0.05)) = 0.012
        _BubbleRise     ("Bubble Rise (m/s)", Range(0, 0.5)) = 0.08
        _BubbleStrength ("Bubble Strength", Range(0, 2)) = 0.8
        _BubbleStreams  ("Bubble Streams (0 = even curtain)", Range(0, 0.9)) = 0.45
        _BubbleFresnel  ("Bubble Rim Power", Range(0.5, 8)) = 2.5
        _BubbleRim      ("Bubble Rim Brightness", Range(0, 4)) = 1.1
        _BubbleCore     ("Bubble Core (hollow = low)", Range(0, 1)) = 0.06
        _BubbleShade    ("Bubble Inner Shade (dark band inside the rim)", Range(0, 2)) = 0.8
        _BubbleGlint    ("Bubble Glint", Range(0, 6)) = 2.2
        _BubbleGloss    ("Bubble Glint Tightness", Range(1, 64)) = 18
        _BubbleRound    ("Bubble Roundness (1 = a true sphere cap)", Range(0, 3)) = 1
        _BubbleLightDir ("Bubble Glint Direction (screen xy)", Vector) = (0.45, 0.62, 0, 0)
        _BubbleRefract  ("Bubble Refraction", Range(0, 0.15)) = 0.035
        _BubbleEta      ("Bubble Eta (gas pocket; >1 leaves a denser medium)", Range(0.6, 1.6)) = 1.2
        _BubbleLens     ("Bubble Lens Strength", Range(0, 1)) = 0.4
        _BubbleWhite    ("Bubble Whiteness (low takes the pour's colour)", Range(0, 1)) = 0.12
        _BubbleRelease  ("Wall Bubble Release Rate (per sec)", Range(0.02, 2)) = 0.16
        _BubbleSlosh    ("Bubble Slosh Carry (m)", Range(0, 0.1)) = 0.02
        _BubbleSloshLift ("Bubble Slosh Lift (share of the surface elevation)", Range(0, 1)) = 0.35
        _BubbleInner     ("Bubbles Rising Inside The Pour (amount)", Range(0, 2)) = 0.7
        _BubbleInnerScale ("Inner Bubble Size (x of the wall scale, lower is bigger)", Range(0.3, 2)) = 0.8
        _BubbleInnerRise ("Inner Bubble Rise (x of the wall rise)", Range(0.2, 3)) = 1.6

        [Header(Far Label)]
        [NoScaleOffset] _LabelTex ("Label (rgb print, a = coverage)", 2D) = "black" {}
        _LabelRotate    ("Label Facing (deg around the axis; match the glass)", Range(-180, 180)) = 0
        _ProjectY       ("Projection Y (object base, top; match the glass)", Vector) = (0, 0.24, 0, 0)
        _LabelBack      ("Label Backside Transmission", Range(0, 2)) = 0.5
        _LabelBackBlur  ("Label Backside Blur (mip)", Range(0, 6)) = 1.5

        [Header(Geometry)]
        _BoundsY ("Cavity Bounds (y bottom, y top, radius, unused)", Vector) = (-0.08, 0.08, 0.035, 0)
        [NoScaleOffset] _ProfileTex ("Vessel Profile (r, top-for, exponent; from BottleShapeGen)", 2D) = "white" {}
        _ProfileOn ("Vessel Profile from the texture (0 = the analytic shoulder)", Float) = 0
        _NeckStartY ("Taper Start (object Y; body radius below)", Float) = 0
        _NeckY      ("Taper End (object Y; straight neck above; 0 = taper to top)", Float) = 0
        _NeckRadius ("Neck Radius (object units; 0 = no taper)", Float) = 0

        [Header(Fill script driven)]
        _Fill ("Fill Fraction (script-driven)", Range(0, 1)) = 0.7

        [Header(Slosh script driven)]
        _SloshEpoch ("Slosh Epoch (script-driven; negative = idle)", Float) = -1
        _SloshState ("Slosh State (sx, sz, sxDot, szDot at epoch)", Vector) = (0, 0, 0, 0)
        _SloshOmega ("Slosh Frequency (rad/s)", Range(1, 40)) = 16
        _SloshDamp  ("Slosh Damping (1/s)", Range(0.05, 8)) = 1.1
        _MaxSlope   ("Max Surface Slope", Range(0.05, 1)) = 0.5

        [Header(Agitation script driven)]
        _AgitationAmp   ("Agitation (script-driven)", Range(0, 1)) = 0
        _AgitationEpoch ("Agitation Epoch (script-driven; negative = calm)", Float) = -1
        _AgitationDecay ("Agitation Decay (1/s)", Range(0.05, 3)) = 0.4

        [Header(Impulse Ripple script driven)]
        _ImpulseAmp   ("Impulse Ripple (script-driven)", Range(0, 1)) = 0
        _ImpulseEpoch ("Impulse Ripple Epoch (script-driven; negative = calm)", Float) = -1
        _ImpulsePhase ("Impulse Ripple Phase (script-driven)", Float) = 0
        _ImpulseOmega ("Impulse Ripple Frequency (rad/s)", Range(5, 80)) = 34
        _ImpulseDamp  ("Impulse Ripple Damping (1/s)", Range(0.2, 8)) = 2.5
        _ImpulseK     ("Impulse Ripple Wavenumber (1/m)", Range(20, 600)) = 250
        _ImpulseStrength ("Impulse Ripple Strength", Range(0, 0.2)) = 0.05

        [Header(Output)]
        [Toggle(_LIGHTVOLUMES_ON)] _LightVolumes ("VRC Light Volumes (only in worlds that have red.sim.lightvolumes)", Float) = 0
        [ToggleUI] _Bloom ("Bloom Glow (PC HDR; off = LDR)", Float) = 0
        _BloomIntensity ("Bloom Intensity (PC only)", Range(1, 8)) = 1.5
    }

    SubShader
    {
        Tags
        {
            // 2501, NOT the 2490 this used to sit at. Unity draws the SKYBOX after
            // the opaque queue, so a GrabPass below 2500 captures the frame before
            // the sky exists and hands back the clear colour: the pour goes black
            // wherever it is held against sky rather than against geometry, which
            // reads as an intermittent dark flicker. Above 2500 the grab has the sky
            // in it. Still ZWrite On and unblended, so it keeps sorting like opaque
            // geometry; only the queue's sort direction changes, which costs nothing
            // for a depth-writing prop.
            "Queue"           = "Transparent-499"
            "RenderType"      = "TransparentCutout"
            "IgnoreProjector" = "True"
            "DisableBatching" = "True"   // object-space cavity + fill math per object
            "VRCFallback"     = "Hidden"  // avatars: with the shader blocked by safety settings draw nothing, not a white blob
        }
        LOD 200

        // No GrabPass: this is the shelf variant (see the header).

        CGINCLUDE
        #define BOTTLE_GRAB 0
        // the whole liquid lives in the include, shared with "Bottle Liquid PC"
        #include "BottleLiquidPC.cginc"
        ENDCG

        Pass
        {
            Name "Body"
            Tags { "LightMode" = "ForwardBase" }
            Cull Back
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment fragBody
            #pragma multi_compile_instancing
            #pragma multi_compile_fog
            #pragma target 4.0
            #pragma shader_feature_local _LIGHTVOLUMES_ON
            ENDCG
        }

        Pass
        {
            Name "Surface"
            Tags { "LightMode" = "ForwardBase" }
            Cull Front
            ZWrite On
            ZTest LEqual

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment fragSurface
            #pragma multi_compile_instancing
            #pragma multi_compile_fog
            #pragma target 4.0
            #pragma shader_feature_local _LIGHTVOLUMES_ON
            ENDCG
        }
    }
    FallBack Off
}
