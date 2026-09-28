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

Shader "OTT Labs/Bottle Liquid PC"
{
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
        [ToggleUI] _SeeThrough ("See Through (GrabPass; off = cubemap)", Float) = 1
        _SeeThroughRefract ("See Through Refraction (0 straight, 1 full lens)", Range(0, 1)) = 0.7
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

        // UNNAMED on purpose. A named grab is copied only ONCE PER FRAME, by
        // whichever object draws first, and every other camera that frame then samples
        // that one copy: with a mirror, or the editor's scene and game views both
        // live, the pour samples a grab taken for a different view and blinks black.
        // Unnamed costs a copy per camera instead of per frame, which is the right
        // trade for one prop, and it is correct in every view.
        GrabPass { }

        CGINCLUDE
        #include "UnityCG.cginc"
        // surface solve, carbonation and head height: shared with the glass so the
        // two can never disagree about where the waterline is
        #include "BottleLiquidCommon.cginc"
        #include "BottleLightVolumes.cginc"

        half4 _ColorDeep, _FoamColor, _TransmitColor, _ScatterColor, _SurfaceLight;
        half4 _GlowColor;
        float _Glow;
        float _TransmitDistance, _ScatterDensity, _ScatterStrength, _ScatterAniso, _SideLight;
        float _Sediment, _SedimentFalloff, _Turbidity, _TurbidityScale;
        float _MeniscusWidth, _MeniscusGain;
        float _RefractEta, _RefractMip;
        float _FresnelPower, _ReflectStrength, _SurfaceGloss, _SurfaceF0;
        sampler2D _RippleTex, _BubbleTex, _WallBubbleTex;
        float4 _BubbleTex_TexelSize;
        float _RippleScale, _RippleSpeed, _RippleStrength, _RippleFizz;
        float _FoamWidth, _FoamWidthAgit;
        float _FoamGain, _FoamLightInfluence, _FoamTexScale, _BlendSharp, _FoamWhiten;
        float _FoamDepth, _FoamDensity, _FoamDepthDark, _FoamMarchAcross;
        float _FoamWet, _FoamWetClear, _FoamWetTint;
        float _FoamBump, _FoamBumpStep, _FoamBumpLight, _FoamLightMip;
        float _FoamLumpy, _FoamMoundStep, _FoamCluster, _FoamClusterScale, _FoamWarp;
        float _FoamBreak, _FoamBreakSoft;
        float _FoamMoundScale, _FoamDome;
        float _FoamBreakup;
        float _FoamCling, _FoamDrip, _FoamResidueThick, _FoamResidueLace, _LegsDrain;
        float _LegsTint, _LegsSheen;
        float4 _FoamKeyDir;
        float _FoamKey, _FoamSceneLight;
        float _BubbleScale, _BubbleRise, _BubbleStrength;
        float _BubbleFineScale, _BubbleFineRise, _BubbleFineMix, _BubblePile, _BubblePileDepth;
        float _BubbleStreams, _BubbleFresnel, _BubbleRim, _BubbleCore, _BubbleSlosh;
        float _BubbleShade, _BubbleGlint, _BubbleGloss, _BubbleRound;
        float _BubbleRefract, _BubbleWhite, _BubbleEta, _BubbleLens, _BubbleSloshLift;
        float _BubbleInner, _BubbleInnerScale, _BubbleInnerRise;
        sampler2D _LabelTex;
        float4 _ProjectY;
        float _LabelRotate, _LabelBack, _LabelBackBlur;
        float _BubbleRelease;
        float4 _BubbleLightDir;
        float _ImpulseOmega, _ImpulseDamp, _ImpulseK, _ImpulseStrength;
        float _Bloom, _BloomIntensity;
        float _SeeThrough, _SeeThroughRefract;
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

        UNITY_DECLARE_SCREENSPACE_TEXTURE(_GrabTexture);

        // center-eye position (shadertrixx, d4rkpl4y3r): both eyes must agree on
        // the underwater decision or the repaint fails to stereo-fuse
        uniform float  _VRChatMirrorMode;
        uniform float3 _VRChatMirrorCameraPos;
        // The direction the foam is MARCHED along. Per eye, the two eyes step
        // through the curd along two rays and accumulate two different mixes of
        // the same field, and the brain cannot fuse a texture that is not the same
        // texture in both eyes: the head shimmers at a depth of its own, which is
        // the "parallax effect" reported in VR. Marched along the ray from the
        // CENTRE eye, both eyes read the same curd at the same point of the
        // surface, and the parallax the march buys survives as motion parallax,
        // which is the kind a head has. Flat screens and mirrors are unchanged.
        float3 MarchDir (float3 pW, float3 rdEye)
        {
        #if defined(USING_STEREO_MATRICES)
            float howOrtho = UNITY_MATRIX_P._m33;
            float3 c = (unity_StereoWorldSpaceCameraPos[0] + unity_StereoWorldSpaceCameraPos[1]) * 0.5;
            return normalize(lerp(pW - c, rdEye, howOrtho));
        #else
            return rdEye;
        #endif
        }

        float3 CenterCam()
        {
        #if defined(USING_STEREO_MATRICES)
            return (unity_StereoWorldSpaceCameraPos[0] + unity_StereoWorldSpaceCameraPos[1]) * 0.5;
        #else
            return (_VRChatMirrorMode != 0) ? _VRChatMirrorCameraPos : _WorldSpaceCameraPos.xyz;
        #endif
        }

        struct appdata
        {
            float4 vertex : POSITION;
            float3 normal : NORMAL;
            UNITY_VERTEX_INPUT_INSTANCE_ID
        };

        struct v2f
        {
            float4 pos    : SV_POSITION;
            float4 wpH    : TEXCOORD0;   // xyz world pos, w = signed height above plane
            float4 planeW : TEXCOORD1;   // xyz plane normal, w = plane offset
            float4 envA   : TEXCOORD2;   // agitation, impulse wave, world XZ scale, underwater flag
            float3 nrm    : TEXCOORD3;
            float3 rayO   : TEXCOORD4;
            float3 rayD   : TEXCOORD5;
            float4 anchor : TEXCOORD7;   // xyz object origin: detail textures are gravity-aligned but ride with the bottle; w signed height above the line the foam was left on
            float4 grabPos : TEXCOORD8;
            float2 still  : TEXCOORD9;   // x signed height above the STILL plane, y slosh envelope there
            UNITY_FOG_COORDS(6)
            UNITY_VERTEX_INPUT_INSTANCE_ID
            UNITY_VERTEX_OUTPUT_STEREO
        };

        // Scattering and extinction at an object-space point. Absorption is the
        // strongly coloured term (it is what reddens a thick pour), scattering the
        // near-grey particle term; sediment thickens both toward the bottom and a
        // gravity-aligned noise makes the murk uneven instead of a clean solution.
        void LiquidCoeffs (float3 pO, out float3 sigmaS, out float3 sigmaT)
        {
            float3 sigmaA = -log(max(_TransmitColor.rgb, 1e-4)) / max(_TransmitDistance, 1e-4);
            float  yRel = saturate((pO.y - _BoundsY.x) / max(_BoundsY.y - _BoundsY.x, 1e-4));
            float  sed  = 1 + _Sediment * exp(-yRel * _SedimentFalloff);
            float3 tp   = pO * _TurbidityScale;
            half   nz   = (tex2Dlod(_BubbleTex, float4(tp.zy, 0, 3)).g
                         + tex2Dlod(_BubbleTex, float4(tp.xz, 0, 3)).g
                         + tex2Dlod(_BubbleTex, float4(tp.xy, 0, 3)).g) * (1.0 / 3.0);
            float  murk = sed * (1 + _Turbidity * (nz * 2 - 1));
            sigmaS = _ScatterColor.rgb * _ScatterDensity * murk;
            sigmaT = sigmaA * murk + sigmaS;
        }

        // Henyey-Greenstein, normalised to 1 at g = 0: forward scattering is what
        // makes a backlit pour glow and the lit side read flatter
        float Phase (float cosT)
        {
            float g2 = _ScatterAniso * _ScatterAniso;
            return (1 - g2) * pow(max(1 + g2 - 2 * _ScatterAniso * cosT, 1e-4), -1.5);
        }

        // head standing above the waterline, with an uneven top so it does not
        // read as a machined cylinder
        // The head sits on the LIQUID surface, which is level with gravity, not with
        // the bottle, so its height field has to be parameterised by the two axes
        // that span THAT surface. Sampling q.xz and calling object +Y the up axis is
        // only correct while the bottle stands upright. Lay it on its side and the
        // liquid surface becomes a plane CONTAINING object Y, so a height field read
        // off q.xz does not vary along the bottle at all: the curd gets extruded
        // into long streaks down its length, and the hardcoded up vector forces the
        // triplanar onto a plane nearly perpendicular to the real surface, which is
        // where the rest of the smearing comes from.
        //
        // The lateral axes are pinned to the bottle's own long axis projected onto
        // the surface, so spinning the bottle still carries the foam with it instead
        // of letting it swim. That projection vanishes as the bottle comes upright,
        // where the axis IS the normal, so it blends over to a lateral axis across
        // the last few degrees rather than popping to it.
        // The bottle's own X in the surface is the frame, and the axis only takes
        // over where X has gone out of the surface (the bottle lying with X up).
        // It used to be the other way round: the axis first, blending to X over
        // the last eleven degrees before upright. But the axis projected onto the
        // surface points WHICHEVER way the bottle leans, so near upright it flips
        // sign with every half cycle of a slosh, and blending X against a vector
        // that keeps reversing passed through zero and spun the whole crown
        // pattern: a bottle wobbling by three degrees had its head shaking as if
        // it had been thrown. X in the surface is one direction for any small
        // lean, and for a lean about Z it is the axis' projection anyway. The two
        // are made to agree in sign before they blend, so the blend, where it
        // happens at all, never crosses zero either.
        void FoamFrame (float3 nOs, out float3 tA, out float3 tB)
        {
            float3 pb = float3(1, 0, 0) - nOs * nOs.x;
            float3 pa = float3(0, 1, 0) - nOs * nOs.y;
            pa = (dot(pa, pb) < 0.0) ? -pa : pa;
            float3 pbn = pb / max(length(pb), 1e-5);
            float3 pan = pa / max(length(pa), 1e-5);
            tA = normalize(lerp(pan, pbn, saturate(dot(pb, pb) * 4.0)));
            tB = cross(nOs, tA);
        }

        // The cylindrical foam projection degenerates on a CAP exactly the way the
        // glass one degenerates on the bottle's base: u is atan2 about the bottle
        // axis, so it sweeps a whole turn across a face lying flat against that
        // axis, and v is q.y, which does not change across such a face at all. The
        // analytic angle derivative goes the same way, running away as the radius
        // approaches the axis, so the mip collapses and the curd fans out of the
        // centre in rays. A shallow pour puts foam on the cavity FLOOR, which is
        // exactly one of those faces, and that is the starburst.
        //
        // Faces that face along the bottle's own axis therefore take the PLANAR
        // branch, framed in object XZ - the plane those faces actually lie in,
        // whichever way up the bottle is being held. Upright, that frame is the
        // gravity frame the crown already uses, so the floor of the pour and the top
        // of it are shaded alike and the two agree where they meet.
        //
        // cylW stays a hard 0/1 pick rather than a blend: FoamFetch branches on it,
        // and blending the two projections costs a tap that the breakup octave is
        // already spending. The changeover lands on the heel fillet, where a pour
        // shallow enough to foam is drowned and low contrast anyway.
        half FoamCylFor (float3 nOs)
        {
            return (abs(nOs.y) < 0.5) ? 1.0 : 0.0;
        }

        // the frame that goes with that choice: gravity round the wall, the bottle's
        // own XZ on a cap, so the planar branch lands in the face's own plane
        float3 FoamUpFor (half cyl, float3 upOs)
        {
            return (cyl > 0.5) ? upOs : float3(0, 1, 0);
        }

        // world up in object space: the still plane's normal, which is what the live
        // plane's normal decays back to, and the frame the wall band's head is read in
        float3 FoamUpStill ()
        {
            return normalize(mul(float3(0, 1, 0), (float3x3)unity_ObjectToWorld));
        }

        // A round trip must be an INTEGER number of tiles or the map does not line
        // up with itself at the back of the bottle, and the wrap shows as a smeared
        // seam running the full height of the glass. Arc length alone does not give
        // that: at scale 90 a turn came to 16.3 tiles and the 0.3 was plainly
        // visible. Snap the count, and give u in TILE units so the caller cannot
        // scale it back off the integer. Same rule the foil neck already lives under.
        float FoamTilesAround (float scale)
        {
            return max(round(6.2831853 * _BoundsY.z * scale), 1.0);
        }

        float2 FoamUVCyl (float3 q, float scale)
        {
            float turns = atan2(q.z, q.x) * 0.15915494;     // -0.5 .. 0.5
            return float2(turns * FoamTilesAround(scale), q.y * scale);
        }

        // Where a WALL field is read. The cling line, the drips along the waterline
        // and the residue lace all live on the vessel wall, and they used to be
        // sampled the way the crown is: a planar projection along up. That is
        // isometric on the crown and on the wall of an upright bottle, but on a
        // bottle lying on its side it runs TANGENT to the two walls that face
        // sideways, so the field collapsed there into stripes running straight up
        // and down, and a shaken bottle lying down drained its foam back in bands.
        // The wall is a cylinder about the bottle's own axis whichever way it lies,
        // and the exact unwrap is isometric on all of it, so wall fields take that;
        // a cap takes the bottle's own XZ, the same split FoamVolume makes.
        float2 FoamUVWall (float3 q, float3 nOs, float scale)
        {
            return (FoamCylFor(nOs) > 0.5) ? FoamUVCyl(q, scale) : q.xz * scale;
        }

        // How far foam still clings ABOVE the foam line. Slosh throws curd up the
        // wall and it drains back down to the line as the agitation decays, which is
        // what the epoch-stamped agitation already describes, so this needs no state
        // of its own and settles exactly at the line rather than running forever.
        //
        // The streak field is STATIC in object space and only the THRESHOLD moves.
        // That is the whole trick: the curd stays stuck to the glass while the level
        // recedes past it, so what you see is foam draining. Scrolling the texture
        // instead, which is what this did first, makes the entire pattern crawl
        // down the bottle like a conveyor, and the curd visibly slides over fixed
        // glass, which is wrong in a way that is hard to unsee. Read through the
        // wall unwrap at a fixed mip: the streaks are centimetre cells, mip 3 is a
        // millimetre a texel, and an explicit mip cannot pick the smeared one at
        // the seam the way an implicit fetch over atan2 does.
        float FoamClingTop (float3 qOs, float3 nOs, float head, float agit)
        {
            half nz = tex2Dlod(_BubbleTex,
                      float4(FoamUVWall(qOs, nOs, _FoamTexScale * 0.09), 0, 3)).g;
            return head + _FoamCling * agit * nz * nz * FoamFreshGate();
        }

        // Foam left on the glass. The head floats on the pour and goes where the
        // pour goes, so when a tilt swings the liquid away from a stretch of wall
        // the foam that was standing there does not follow it down: it has wetted
        // the glass, and what stays behind is a residue that thins and breaks into
        // lace over a few seconds. Keying the wall band to the live plane alone,
        // which is all this did, slid the foam's lower edge down the glass in
        // lockstep with the liquid, so a tilted bottle read as a head that moved
        // rather than a pour that did.
        //
        // The driver stamps the object-space up the bottle last rested at
        // (_FoamUpPrev) and when the pour last moved (_FoamUpEpoch). The residue
        // is the band the head has SWEPT: above the band top (still plane plus
        // envelope plus cling) and below the top of the head that stood on the old
        // line. It is fixed to the glass in
        // the wall's own unwrap; it is whole while the bottle is still moving (the
        // driver keeps the epoch fresh) and once the bottle rests it drains over
        // _FoamClingDrain, losing whole cells from the thinnest up, the way the
        // head itself breaks up. Returns the coverage; thick is how much of a film
        // is left where it still covers.
        half FoamResidue (float3 qOs, float3 nOs, float hNow, float hRef, float clingTop,
                          float head, out half thick)
        {
            float fEp  = UNITY_ACCESS_INSTANCED_PROP(Props, _FoamUpEpoch);
            float gate = FoamFillGate() * saturate((_FoamHeight + _FoamHeightAgit) / 0.0005);
            thick = 0;
            if (fEp < 0 || _Time.y < fEp || gate < 0.05) return 0;
            float age = saturate((_Time.y - fEp) / max(_FoamClingDrain, 1e-3));
            // A film, never a head. What the pour leaves on the glass is wet lace a
            // few bubbles thick, open between the cells from the moment the pour
            // leaves, and it thins from there. Drawn at a head's full depth over the
            // whole swept wall, which is what this did first, a shaken or upended
            // bottle wore a solid slab of foam that hung there, lumpy top edge and
            // all, for as long as it kept moving.
            thick = _FoamResidueThick * lerp(1.0, 0.4, age) * gate;
            half nz = saturate((tex2Dlod(_BubbleTex,
                          float4(FoamUVWall(qOs, nOs, _FoamTexScale * 0.24), 0, 4)).g
                         - 0.45) / 0.47);
            // open from the start, then the drain takes the rest cell by cell; past
            // 1 at the end so the brightest cells go too
            half drain = lerp(_FoamResidueLace, 1.25, age);
            half lace  = smoothstep(drain - 0.1, drain + 0.1, nz + 0.1);
            half band  = smoothstep(clingTop, clingTop + 0.001, hNow)
                       * (1.0 - smoothstep(head, head + 0.002, hRef));
            return lace * band;
        }

        // The head's TOP, as a height field. This used to vary by 9 percent at one
        // fine frequency, which is a cylinder with a slightly fuzzy lip: looking
        // straight down at it there was nothing to see, because a plane is a plane
        // however you texture it. Two octaves and a real amplitude give it mounds
        // you can pick out across the head plus the bubble grain on top, and the
        // disc now shades from the GRADIENT of this rather than from a flat up
        // vector, which is what stops the top reading as a lid.
        // The head's top, as a height field, on its OWN scale rather than a
        // fraction of the curd's. Tied to the curd it came out around ten mounds
        // across a 58 mm head, which is too fine to read as undulation at all: it
        // just adds more speckle to a surface that already has plenty. Measured, the
        // mound was worth 2 of the disc's 13.75 contrast while the fine relief was
        // worth 6, which is exactly backwards for something meant to convey DEPTH.
        // The eye takes depth from large gradients, so the low octave has to be
        // large enough to see across the head, and has to dominate the mix.
        float FoamHeadUV (float2 uv, float agit, float fizz)
        {
            float nominal = FoamNominal(agit, fizz);
            // Read where the RAFT has averaged into a soft field - mip 5 for the
            // shape octave, mip 4 for the fine one. Below that the cell walls are
            // still there as sharp ridges, and a height field with ridges in it
            // stands the head's silhouette up in spikes, which is the failure
            // described below for the high octave and it applies to the low one
            // just the same once the source has edges.
            half  nzA = tex2Dlod(_BubbleTex, float4(uv * _FoamMoundScale, 0, 5)).g;
            half  nzB = tex2Dlod(_BubbleTex, float4(uv * _FoamMoundScale * 4.0, 0, 4)).g;
            // 0.82 to the low octave: it carries the shape, the high one only keeps
            // the rim from reading as a turned edge. Give the high octave real
            // amplitude and the silhouette turns into a row of spikes from above.
            half  nz  = nzA * 0.82 + nzB * 0.18;
            // centred on the raft's mean (0.68; mip 5 spans roughly 0.50 - 0.88),
            // so the lumpiness is zero-mean and the head is not shorter on average
            // than the height it was asked for
            // x2.75 puts the raft's mip-5 spread (std ~0.11) at the spread the old
            // photo gave (nz*2-1, std ~0.3), so _FoamLumpy means what it used to
            return nominal * max(1.0 + _FoamLumpy * ((nz - 0.68) * 2.75), 0.05);
        }

        // A head is a risen MASS, not a plane with noise on it, and no amount of
        // noise amplitude fixes that: noise is symmetric, so it reads as roughness
        // whichever way you scale it. One systematic term does what the noise could
        // not, lifting the middle clear of the wall so the top has an actual shape
        // for the light to run across.
        float FoamDomeFactor (float3 q)
        {
            float rr = VesselRho(q);
            return 1.0 + _FoamDome * (1.0 - saturate(rr * rr));
        }

        // upOs is the LIQUID plane normal in object space, which is gravity, not the
        // bottle's axis; that is the whole point of taking it as an argument
        // How far the pour's top REACHES, as a multiple of the reach an upright
        // bottle's surface has.
        //
        // Upright, the surface is a disc of the cavity's diameter - about 58 mm on
        // this bottle. Laid on its side it is the cavity's whole LENGTH, 240 mm,
        // four times as far. The mound that gives the head its shape is a fixed
        // tiles-per-metre field, so it tiles every 250 mm whatever the vessel is
        // doing: across an upright disc that is a quarter of one lump, which reads
        // fine because the disc is small and the eye takes its shape from the round
        // silhouette instead - and across a bottle on its side it is 0.96 of a lump
        // over the entire head, which has no shape in it at all. That is the flat
        // plate with the knife edge.
        //
        // Scaling the mound's frequency by the reach gives a long head
        // proportionally more lumps and leaves an upright one EXACTLY as authored,
        // because the factor is 1 there by construction. It is the frequency that
        // has to follow the vessel, not the amplitude: making the lumps taller on a
        // long head would just be a taller plate.
        float FoamReach (float3 upOs)
        {
            float L = _BoundsY.y - _BoundsY.x;
            float R = max(_BoundsY.z, 1e-4);
            // upOs.y is how well gravity lines up with the bottle's own axis, so
            // this is 0 standing up and 1 lying down, and the surface reaches along
            // the bottle exactly as that leaves the axis
            float along = sqrt(saturate(1 - upOs.y * upOs.y));
            return lerp(2 * R, max(L, 2 * R), along) / (2 * R);
        }

        float FoamHead (float3 q, float3 upOs, float agit, float fizz)
        {
            float3 tA, tB;
            FoamFrame(upOs, tA, tB);
            // pre-multiplied into the coordinate rather than into _FoamMoundScale,
            // so FoamMoundNormal's finite differences pick the same field up for free
            float r = FoamReach(upOs);
            return FoamHeadUV(float2(dot(q, tA), dot(q, tB)) * r, agit, fizz)
                 * FoamDomeFactor(q);
        }

        // Object-space normal of that surface. The step is in object units and
        // FoamHead answers in world ones, so the slope needs the object scale.
        // Differences taken on the 3D positions rather than on the uv, so the dome's
        // slope lands in the normal too; sample the uv alone and the head domes in
        // silhouette while still shading dead flat.
        // nOs is the LIVE surface normal the relief is built on, so the crown's
        // shading tilts with the slosh; upS is the REST up the pattern lives in
        float3 FoamMoundNormal (float3 qOs, float3 nOs, float3 upS, float agit, float fizz, float objScale)
        {
            float3 tA, tB;
            FoamFrame(upS, tA, tB);
            float  e  = _FoamMoundStep;
            float  h0 = FoamHead(qOs, upS, agit, fizz);
            float  ha = FoamHead(qOs + tA * e, upS, agit, fizz);
            float  hb = FoamHead(qOs + tB * e, upS, agit, fizz);
            float  k  = 1.0 / max(objScale * e, 1e-6);
            // tilt the SURFACE normal by the slope in its own frame, so this is
            // right whichever way up the bottle is
            return normalize(nOs - tA * (ha - h0) * k - tB * (hb - h0) * k);
        }

        // One layer of rising gas, on all THREE planes.
        //
        // The two upright planes scroll in Y, because that is the way the bubbles
        // travel. The third faces along the rise, so bubbles CROSS it rather than
        // slide across it, and scrolling it in Y would be meaningless: that is why
        // this used to be biplanar, with the field faded out wherever the surface
        // faced up. It is sampled as a moving SLICE instead, cross-fading between
        // two decorrelated offsets, so bubbles swell and fade as they pass through
        // it. The shoulder and the floor of the pour carry fizz now instead of
        // going flat, and there is no longer a blend angle where the two upright
        // planes fight each other.
        // returns x = coverage (r), y = silhouette band, zw = the shell normal's xy.
        // Coverage is flat-topped so the rim lands at the silhouette, and the dome
        // is the hemisphere the glint needs, because a flat top has no gradient in
        // its interior for a sphere normal to be built from.
        //
        // The band, 4c(1-c), is taken PER PROJECTION and then blended, never from
        // the blended coverage. Where the two upright sheets cross-fade, a bubble
        // that is on one sheet and not the other used to arrive as half coverage,
        // and half coverage IS the rim as far as that term is concerned: every
        // bubble in the seam was drawn as a ring across its whole disc, cut open
        // wherever the other sheet's bubbles overlapped it - D shapes and nested
        // arcs that crept with the release cycle, on the diagonals of every bottle.
        // Cell hash for the interior cloud (Hoskins, no sine: the sine form
        // falls apart once the rise has carried the cells a few thousand units).
        float4 BubbleHash (float3 p)
        {
            float4 p4 = frac(p.xyzx * float4(0.1031, 0.1030, 0.0973, 0.1099));
            p4 += dot(p4, p4.wzxy + 33.33);
            return frac((p4.xxyz + p4.yzzw) * p4.zywx);
        }

        half4 BubbleFetch (float2 uv)
        {
            return tex2D(_WallBubbleTex, uv);
        }

        // One sheet's disc under its release cycle. The map's B and A are the
        // shell normal's xy, and for a hemisphere that IS the point's place inside
        // its own bubble in radii: 0 at the centre, 1 at the rim. So a bubble can
        // be redrawn at any size about its own centre without knowing where that
        // centre is. Nucleated small, it grows as the square root (diffusion), and
        // over the last tenth of the cycle it SHRINKS UPWARD - a disc of radius
        // 1-k centred k radii up its footprint stays inside the footprint exactly,
        // tangent at the top - so it goes as a bubble that let go, not as one that
        // faded. The old cycle faded the full disc in and out in place, and the
        // lift before that was shared along a smooth field's contours, which is
        // what drew the wood grain. Here nothing leaves its own footprint.
        // rate 0 = no cycle: the map as drawn. slide 0 = shrink in place, for
        // the sheet that faces along the rise.
        half BubbleCycle (half4 t, float rate, half slide, inout half2 u)
        {
            half c = t.r;
            if (rate > 0.0)
            {
                float ph   = frac(_Time.y * rate + t.g);
                half  grow = saturate(ph / 0.9);
                half  k    = saturate((ph - 0.9) / 0.1);
                half  g    = max(lerp(0.35, 1.0, sqrt(grow)) * (1.0 - k), 0.05);
                u.y -= k * slide;
                u   /= g;
                c    = min(c, 1.0 - smoothstep(0.75, 1.0, length(u)));
            }
            // no normal outside the disc: a shrunken bubble's footprint would
            // otherwise hand its steep slopes to whatever the other layer has there
            u *= saturate(c * 4.0);
            return c;
        }

        half4 BubbleLayer (float3 qb, float scale, float rise, half3 tw, float rate)
        {
            float2 uvA = float2(qb.z, qb.y - rise) * scale;
            float2 uvB = float2(qb.x, qb.y - rise * 0.83) * scale;
            half4 zy = BubbleFetch(uvA);
            half4 xy = BubbleFetch(uvB);

            float  t   = rise * scale * 0.5;
            float2 uvC = float2(qb.x, qb.z) * scale + floor(t) * float2(0.37, 0.61);
            half4  xz  = lerp(BubbleFetch(uvC),
                              BubbleFetch(uvC + float2(0.37, 0.61)), frac(t));

            // the shell normal's x and y, stored in the map (0.5 = flat); each
            // sheet's u is horizontal and its v is up, so they blend as one frame
            half2 uZY = zy.ba * 2.0 - 1.0;
            half2 uXZ = xz.ba * 2.0 - 1.0;
            half2 uXY = xy.ba * 2.0 - 1.0;
            half3 c = half3(BubbleCycle(zy, rate, 1.0, uZY),
                            BubbleCycle(xz, rate, 0.0, uXZ),
                            BubbleCycle(xy, rate, 1.0, uXY));
            half3 b = saturate(4.0 * c * (1.0 - c));
            half3 nx = half3(uZY.x, uXZ.x, uXY.x);
            half3 ny = half3(uZY.y, uXZ.y, uXY.y);
            return half4(dot(c, tw), dot(b, tw), dot(nx, tw), dot(ny, tw));
        }

        // A glowing pour: the liquid EMITS. GlowLight is what it hands the foam
        // sitting on it and the pour's own scattering; LiquidRadiance adds the
        // emission along the chord, saturating with depth like the absorption
        // does, so a thin lip of it glows faintly and a deep column fully.
        half3 GlowLight ()
        {
            return _GlowColor.rgb * _Glow;
        }

        half3 SurfaceLight (float3 nW)
        {
            return EnvCube(nW, 6) * _SurfaceLight.rgb + GlowLight() * 0.5;
        }

        // The back of the far wall's label at a point where a ray leaves the cavity,
        // and how much of it covers there. Nothing but the pour can put it in the
        // picture: the glass draws its far pass after the pour has written depth,
        // and its near pass REPLACES the grab, which was taken before either, so
        // whatever the far glass draws never reaches the eye - through the pour or
        // through the air above it alike. The sheet is dim (_LabelBack, what paper
        // transmits), still carries the print, and comes out mirrored on its own
        // because the exit is on the far side. The mip is explicit: the exit jumps
        // between neighbouring pixels wherever the chord does and atan2 wraps at
        // the back, so gradients would pick the smallest mip and smear the seam.
        // `side` keeps it off the floor and the mouth, where there is no label.
        half3 FarLabel (float3 exitOs, half3 lightIn, out half w)
        {
            float2 luv;
            luv.x = atan2(exitOs.z, exitOs.x) * 0.15915494 + 0.5
                  + _LabelRotate * (1.0 / 360.0);
            luv.y = (exitOs.y - _ProjectY.x) / max(_ProjectY.y - _ProjectY.x, 1e-4);
            half4 lab  = tex2Dlod(_LabelTex, float4(luv, 0, _LabelBackBlur));
            half  side = smoothstep(0.80, 0.96, VesselRho(exitOs));
            w = lab.a * side;
            return lab.rgb * lightIn * _LabelBack;
        }

        // Foam takes its own, SHARPER fetch. SurfaceLight reads mip 6, which is so
        // blurred that it is very nearly a constant over direction: perturbing a
        // normal against it changes almost nothing, which is why lump relief showed
        // on the curved wall and vanished on the flat top.
        half3 FoamLight (float3 nW)
        {
            return EnvCube(nW, _FoamLightMip) * _SurfaceLight.rgb;
        }

        // The head under the sky it is actually in. The cube is baked and fixed,
        // so the foam looked the same at sunset as it did indoors, and next to a
        // pour that glows with its own transport it read as unlit. The renderer's
        // light probes carry the world's baked sun and sky in their low orders,
        // which is exactly what a diffuse white scatterer wants. The two passes
        // are ForwardBase now, which is what makes the probe constants valid; the
        // world's directional light is baked, so _LightColor0 is nothing here and
        // the probes are the whole of it.
        half3 FoamProbeLight (float3 wp, float3 nW)
        {
            // the world's light volumes at the foam's position when the material opts in, else the probes
            return BottleProbeLight(wp, nW) * _SurfaceLight.rgb;
        }

        // Foam is a dense multiple-scattering layer, so it is both the brightest
        // thing in the glass and largely its own colour: taking lightIn straight
        // would paint a cream head the same hue as the pour under a strongly
        // coloured probe, and leave it invisible wherever the probe is dim.
        // Foam is THE POUR with gas whipped into it, so it is shaded as a medium and
        // not as a crust. Its brightness is an ALBEDO, and density changes what that
        // albedo is: more curd means more gas interfaces, more scattering and fewer
        // paths that stay in the beer long enough to be absorbed, so it whitens.
        // Thin curd is mostly beer and keeps the beer's own colour.
        //
        // The old form multiplied a fixed foam colour by the density, which is a
        // crust: density there changed BRIGHTNESS, so sparse curd went dark instead
        // of going beer-coloured, and the head came out as pale gravel on a dark
        // ground. Nothing about that reads as a liquid holding bubbles.
        half3 FoamTint (half bub, half3 lightIn)
        {
            half3 L = lerp(half3(1, 1, 1), lightIn, _FoamLightInfluence) * _FoamGain;
            half  wh = saturate(bub * _FoamWhiten);
            return lerp(_ScatterColor.rgb, _FoamColor.rgb, wh) * L;
        }

        // Foam rides WITH the vessel, so it is projected in OBJECT space. The other
        // detail textures deliberately use a world-axis offset from the object
        // origin: bubbles rise along gravity and must not swing round when the
        // bottle is turned. Foam is not like that. It is a structure sitting on the
        // pour, and projecting it in world axes leaves the curd and the head's
        // uneven top standing still while the glass rotates underneath, so the head
        // appears to slide across the liquid whenever the bottle is moved. The
        // triplanar NORMAL has to come into the same space or the three projection
        // planes stop matching the coordinate and the blend seams.
        float3 FoamCoord (float3 wp)
        {
            return mul(unity_WorldToObject, float4(wp, 1)).xyz;
        }
        float3 FoamNrmOS (float3 nW)
        {
            return normalize(mul(nW, (float3x3)unity_ObjectToWorld));
        }

        // House triplanar, same form as OTT Labs/Triplanar Rock: weights from the
        // normal, sharpened and normalised.
        half3 TriplanarWeights (float3 n)
        {
            float3 w = pow(abs(n), _BlendSharp);
            return w / max(w.x + w.y + w.z, 1e-5);
        }

        // Foam curd projected from all three axes. The head's top and its side wall
        // are different surfaces of one lump, so sampling both through this with
        // their own normals is what makes the curd run continuously over the rim
        // instead of changing projection at the edge and drawing a seam.
        // Exact unwrap for the vessel instead of a triplanar guess. A cylinder is
        // DEVELOPABLE: angle times radius is arc length, so (arc, height) is an
        // isometric parameterisation with literally zero stretch on the wall.
        // Triplanar cannot manage that, because it projects a tilted surface onto an
        // axis plane and the density then goes as 1/cos of the tilt: 1.41x oversize
        // at 45 degrees, which on a round bottle pulses FOUR TIMES per revolution.
        // Measured, not assumed. It is also cheaper, two taps against three.
        struct FoamProj
        {
            float3 tA, tB;             // the liquid surface frame, for flat tops
            float2 dxC, dyC, dxP, dyP; // gradients, taken once outside any loop
            half   cylW;               // 1 on the vessel wall, 0 on the pour's top
        };

        // atan2 wraps at the back, and across that wrap ddx reads a whole turn
        // instead of a pixel, picks the smallest mip and smears a seam up the
        // bottle. Take the gradients from a half-turn-rotated copy wherever that is
        // the continuous one, and leave the COORDINATE alone: swapping that too
        // would jump the pattern half a bottle at the changeover.
        FoamProj FoamProjInit (float3 pOs, float3 upOs, half cylW)
        {
            FoamProj p;
            FoamFrame(upOs, p.tA, p.tB);
            p.cylW = cylW;

            // ANALYTIC derivative of the angle, not ddx of the angle itself.
            //
            // atan2 jumps by a full turn at the back of the bottle, so differencing
            // it across that pixel reads a whole revolution and picks the coarsest
            // mip, which is the smeared vertical band that ran the height of the
            // glass. Taking the gradients from a half-turn-rotated copy and keeping
            // whichever looked continuous ALMOST works, and it is what was here
            // before, but choosing between them is a branch: the two charts do not
            // agree to the last bit, so the seam moved rather than went, and it
            // reappeared whenever the bottle was turned so the wrap faced the camera.
            //
            // The position itself never jumps. d(atan2(z,x)) = (x*dz - z*dx) / (x^2
            // + z^2) is therefore continuous everywhere the radius is non-zero, and
            // the radius only vanishes on the bottle's own axis where there is no
            // wall to shade. No chart, no branch, no seam.
            float3 dpx = ddx(pOs), dpy = ddy(pOs);
            float  r2  = max(dot(pOs.xz, pOs.xz), 1e-8);
            float  tiles = FoamTilesAround(_FoamTexScale);
            float  dax = (pOs.x * dpx.z - pOs.z * dpx.x) / r2 * 0.15915494;
            float  day = (pOs.x * dpy.z - pOs.z * dpy.x) / r2 * 0.15915494;
            p.dxC = float2(dax * tiles, dpx.y * _FoamTexScale);
            p.dyC = float2(day * tiles, dpy.y * _FoamTexScale);
            float2 uvP = float2(dot(pOs, p.tA), dot(pOs, p.tB)) * _FoamTexScale;
            p.dxP = ddx(uvP); p.dyP = ddy(uvP);
            return p;
        }

        // cylW is 0 or 1 at every call site, never between, so this PICKS a
        // projection rather than blending two. Blending spent a tap on a sample that
        // was always thrown away; that tap now pays for the breakup below.
        // Twenty copies of the same seventeen blobs is findable however good the map
        // is, so a SECOND sample decorrelates it. On the flat top that sample can
        // simply be rotated and rescaled. Round the bottle it cannot: a rotated
        // tiling does not wrap, so the rotation that hides the repeat reinstates the
        // seam the snapping just removed. There the second octave keeps the same
        // axes and takes a different INTEGER tile count, nudged off the first's
        // parity so the two do not share factors: both wrap cleanly and the pair
        // only repeats at their least common multiple, hundreds of turns away.
        half4 FoamFetch (float3 q, FoamProj p, float scale)
        {
            const float2x2 ROT = float2x2(0.80902, -0.58779, 0.58779, 0.80902);
            const float PHI = 0.61803;
            float2 ua, ub, dua, dva, dub, dvb;

            // The gradients are taken ONCE, at _FoamTexScale, but this is called at
            // other scales too, the cluster octave among them. Handing those the raw
            // gradients asks for a mip eight times too coarse and puts a band across
            // the wrap where the error is worst, so every fetch rescales them to its
            // own frequency first.
            float uR = 1.0, vR = scale / _FoamTexScale;

            if (p.cylW > 0.5)
            {
                float tMain = FoamTilesAround(_FoamTexScale);
                float tA_ = FoamTilesAround(scale);
                float tB_ = max(round(tA_ * PHI), 1.0);
                if (fmod(tB_, 2.0) == fmod(tA_, 2.0)) tB_ += 1.0;
                uR = tA_ / max(tMain, 1e-4);
                float turns = atan2(q.z, q.x) * 0.15915494;
                float k = tB_ / max(tMain, 1e-4);
                ua  = float2(turns * tA_, q.y * scale);
                ub  = float2(turns * tB_, q.y * scale * PHI);
                dua = float2(p.dxC.x * uR, p.dxC.y * vR);
                dva = float2(p.dyC.x * uR, p.dyC.y * vR);
                dub = float2(p.dxC.x * k,  p.dxC.y * vR * PHI);
                dvb = float2(p.dyC.x * k,  p.dyC.y * vR * PHI);
            }
            else
            {
                ua  = float2(dot(q, p.tA), dot(q, p.tB)) * scale;
                ub  = mul(ROT, ua) * PHI;
                dua = p.dxP * vR;  dva = p.dyP * vR;
                dub = mul(ROT, p.dxP) * (vR * PHI);
                dvb = mul(ROT, p.dyP) * (vR * PHI);
            }

            half4 ta = tex2Dgrad(_BubbleTex, ua, dua, dva);
            half4 tb = tex2Dgrad(_BubbleTex, ub, dub, dvb);
            return lerp(ta, tb, _FoamBreakup);
        }

        // NO parallax occlusion here, and that is a decision rather than an
        // omission. Two things rule it out.
        //
        // This shader takes its view ray from the CENTRE EYE on purpose: both eyes
        // have to agree about the underwater test and about where the surface disc
        // writes depth, or the pour fails to stereo-fuse. A parallax march off that
        // ray produces the SAME offset in both eyes, which is zero binocular
        // disparity: in a headset the relief would read as painted on and fight the
        // stereo rather than support it. Feeding it a per-eye ray is possible, but
        // the depth buffer stays flat regardless, so the disparity conflict only
        // moves rather than goes away, and this prop is held at arm's length where
        // that conflict is at its worst.
        //
        // It also looked bad. At grazing angles the ray travels several times the
        // relief depth, and eight steps across a field this fine undersamples badly:
        // the curd came out as radial comet-tails, measurably higher contrast than
        // the flat version and much worse to look at. Fixing that wants sixteen-plus
        // steps with a refinement pass, on a shader that already marches.
        //
        // The height field still drives the surface, through the NORMAL. That costs
        // nothing in stereo, because a normal changes shading only and never claims
        // a position the depth buffer disagrees with.
        half FoamDensityAt (float3 q, FoamProj p)
        {
            half4 t = FoamFetch(q, p, _FoamTexScale);
            half  d = t.g * 0.9 + t.r * 0.6;
            // Mixing two octaves averages their variance away, so the curd goes
            // flat exactly as the breakup is dialled up and it looks like the fix
            // cost contrast. It did not: restore the deviation about the field's
            // own mean by the factor the mix removed.
            half w = _FoamBreakup;
            half k = rsqrt(max(w * w + (1 - w) * (1 - w), 1e-4));
            // pivot = the raft's own mean density (0.68 * 0.9 + 0.065 * 0.6)
            return (d - 0.65) * k + 0.65;
        }

        // A head is centimetres of wet bubbles, not a decal on the glass, and one
        // triplanar sample can only ever paint the boundary. Taking a few steps
        // INTO it along the view ray buys the three things that actually read as
        // volume. PARALLAX: near curd slides across far curd as you move, so the
        // head has an inside instead of being a sticker. EXTINCTION: coverage is
        // accumulated rather than assumed, so a thin lip goes translucent and lets
        // the pour through while a deep bank goes solid, which is what gives the
        // rim its softness. And a DEPTH RAMP: each slice is lit by whatever got
        // past the curd in front of it, so the gaps between lumps fall into shade
        // on their own. That last one is most of the effect; flat foam looks flat
        // mainly because every bubble is equally lit.
        //
        // The march is bounded by _FoamDepth, a few millimetres, which is why this
        // cannot bring back the old swim: the parallax here is real and small,
        // where that was an unbounded error from a clamped plane raise.
        #define FOAM_STEPS 3
        // `wet` is 1 down at the waterline and 0 up at the crown.
        //
        // A head is not a lid sitting on a drink: its underside is DROWNED. The
        // bubbles there are still full of beer, so that part is stained the pour's
        // colour and lets the pour through, and it only turns into dry white curd
        // higher up. Shading the whole head as dry white is exactly what makes it
        // read as something placed on top, because nothing about it agrees with the
        // liquid it is supposed to have come out of. Two things follow from wetness
        // and they have to move together: the optical depth drops, so the pour shows
        // through, and the tint runs to the pour's own colour, so what shows through
        // and what covers it are the same colour.
        // `thick` is how deep the layer IS at this point, as a multiple of the
        // nominal head. A head is a sheet of finite thickness, and how opaque it is
        // anywhere is how much of it there is there - so the march has to cover the
        // real depth and accumulate the real optical depth, not a constant.
        //
        // Marching a fixed depth is what made the two faces of one sheet read as two
        // different materials: the top got all its shape from the mound height field
        // while the underside got none of it at all, because nothing underneath ever
        // asked how tall the head was overhead. Feed the local height in and the
        // layer becomes one object - a thin patch transmits from either side, a lump
        // is dense from either side, and where the raft has opened a hole there is
        // nothing to march through at all.
        half4 FoamVolume (float3 pOs, float3 dOs, float3 nOs, half3 lightIn,
                          float3 upOs, half cylW, half wet, half thick)
        {
            // march INTO the curd whichever face the ray entered through, so the
            // far wall of the head does not step out of the vessel entirely
            dOs = (dot(dOs, nOs) > 0) ? -dOs : dOs;
            FoamProj proj = FoamProjInit(pOs, upOs, cylW);

            // The curd was tinted but never LIT, and that, not the lack of a march,
            // is what made a head read as printed: every lump got the same
            // brightness whichever way it faced. Perturbing the normal by the
            // gradient of the density field and taking the probe along it gives
            // each lump a lit side and a shaded one for a single cube fetch, and
            // that is the cue the eye actually reads as volume. Marching alone
            // cannot do it: accumulating along the ray AVERAGES the depths
            // together, which measurably makes the head change LESS as the camera
            // moves, not more. The march earns its keep on coverage and crevice
            // shade; the relief is what earns the silhouette.
            // The cluster field, taken first and in full RGB, because it does two
            // jobs. Its green gives the curd clusters; all three channels together
            // give a displacement that breaks the tiling. A tiled texture read
            // through a single flat projection lattices visibly, about three repeats
            // across a head, and on a bottle lying down that lattice is the thing
            // that reads as "too repeated" once the streaking is gone. Warping the
            // sample position by a field of a different period shears the lattice
            // apart. It is free: these are the taps the cluster needed anyway.
            half3  cv = FoamFetch(pOs, proj, _FoamTexScale * _FoamClusterScale).rgb;
            half   cl = lerp(1.0, 0.35 + 1.3 * cv.g, _FoamCluster);
            pOs += (cv - 0.5) * _FoamWarp;

            half   d0  = FoamDensityAt(pOs, proj);
            float3 t1  = normalize(abs(nOs.y) < 0.9 ? cross(nOs, float3(0, 1, 0))
                                                    : float3(1, 0, 0));
            float3 t2  = cross(nOs, t1);
            half   gx  = FoamDensityAt(pOs + t1 * _FoamBumpStep, proj) - d0;
            half   gy  = FoamDensityAt(pOs + t2 * _FoamBumpStep, proj) - d0;
            float3 nb  = normalize(nOs - (t1 * gx + t2 * gy) * _FoamBump);
            float3 nbW = normalize(mul(nb, (float3x3)unity_WorldToObject));
            lightIn = lerp(lightIn, FoamLight(nbW), _FoamBumpLight);
            float3 pW  = mul(unity_ObjectToWorld, float4(pOs, 1.0)).xyz;
            lightIn = lerp(lightIn, FoamProbeLight(pW, nbW), _FoamSceneLight);

            // A KEY, because the probe alone cannot do this. Reflection probes are
            // fetched blurred and are very nearly constant over direction, and
            // FoamTint mixes flat white over the top of whatever they return, so
            // tilting a normal against them moved the shade by almost nothing: the
            // mound relief measured as no change at all until this went in. An
            // explicit direction gives guaranteed contrast that does not depend on
            // what the probe happens to contain. Wrapped rather than clamped N.L,
            // since a dense scattering medium has no hard terminator, and applied
            // to the accumulated colour so FoamTint's white floor cannot flatten it
            // back out. Note a key from straight overhead would show nothing on a
            // horizontal head: every mound faces up equally. It has to come in low.
            // The key comes from where the world's light actually comes from. The
            // probes' first-order band points at the dominant light (the baked sun
            // here), so the lumps are lit from its side and shaded on the other,
            // which is the illumination the head was missing under a fixed key
            // that had nothing to do with the sky it stood under. The authored
            // direction is the fallback where the probes carry no direction.
            float3 shDir = BottleProbeDirection(pW);
            float3 keyDir = normalize(_FoamKeyDir.xyz);
            if (dot(shDir, shDir) > 1e-6)
            {
                keyDir = normalize(lerp(keyDir, normalize(shDir), _FoamSceneLight));
            }
            half ndl = saturate(dot(nbW, keyDir) * 0.5 + 0.5);
            // floored, not clamped to zero: foam in shade is still bright, it is a
            // dense scatterer, and letting the key reach 0 punches black holes in it
            half key = lerp(1.0, 0.3 + ndl * ndl * 1.35, _FoamKey);

            // One low octave over the whole march so the curd has CLUSTERS and not
            // just grain. Sampled once, on xz only: it is low frequency enough that
            // a single plane costs nothing visible, and on the wall it smears into
            // vertical streaks, which is what draining foam does anyway.

            half  thk = clamp(thick, 0.0, 3.0);
            // The march is bounded ACROSS the surface as well as into it. A grazing
            // ray lies almost along the surface, so the three samples of an 18 mm
            // march land up to 15 mm apart on the pour's top: on three different
            // rafts, whose union then covers the gaps between them, and close over
            // a wine the foam swallowed the pour. The extinction is per step and
            // does not care how far apart the steps are, so shortening the march
            // to a fraction of a cell of sideways travel costs the coverage
            // nothing where the foam is dense and gives the gaps back where it is
            // not. Only the depth ramp shortens with it, which at a grazing angle
            // is right: there is no depth to look into along the surface.
            float across = length(dOs - nOs * dot(dOs, nOs));
            float travel = _FoamDepth * thk * across;
            float cap    = _FoamMarchAcross / max(_FoamTexScale, 1e-3);
            float dt = _FoamDepth * thk * ((travel > cap) ? cap / travel : 1.0) / FOAM_STEPS;
            half  T   = 1;
            half3 acc = 0;
            [unroll]
            for (int si = 0; si < FOAM_STEPS; si++)
            {
                float3 sp = pOs + dOs * (dt * (si + 0.5));
                half   d  = FoamDensityAt(sp, proj) * cl;
                // per-step so the total optical depth is independent of the count
                half   sig = _FoamDensity * thk * lerp(1.0, 1.0 - _FoamWetClear, wet);
                half   a  = saturate(1 - exp(-d * sig / FOAM_STEPS));
                half3  tnt = lerp(FoamTint(d, lightIn),
                                  _ScatterColor.rgb * lightIn, wet * _FoamWetTint);
                acc += T * a * tnt * lerp(_FoamDepthDark, 1.0, T) * key;
                T   *= 1 - a;
            }
            return half4(acc, 1 - T);
        }

        // the side wall of the head, shaded the same on the near face (body pass)
        // and the far one (surface pass) so the shell reads as one piece

        // Single scattering along one view ray. Light enters through the surface
        // plane and reaches a point s along the ray after travelling d(s) = d0 + k*s
        // straight down, then s back out to the eye, so both legs attenuate over the
        // real path length and the integral closes:
        //     inscat = sigmaS * L * phase * exp(-sigmaT*d0) * (1 - exp(-A*C)) / A
        // with k = -dot(n, rd), A = sigmaT * (1 + k) and C the chord to wherever the
        // ray leaves the liquid (vessel wall, cap or the surface itself).
        half3 LiquidRadiance (float3 pW, float3 rdW, float3 nW, float dP,
                              float objScale, half3 backdrop, half3 lightIn)
        {
            float3 pO  = mul(unity_WorldToObject, float4(pW, 1)).xyz;
            float3 rdO = normalize(mul((float3x3)unity_WorldToObject, rdW));
            float  C   = VesselExit(pO, rdO) * objScale;

            float d0raw = dP - dot(nW, pW);
            float d0 = max(d0raw, 0);
            float dn = dot(nW, rdW);
            if (d0raw >= 0)
            {
                if (dn > 1e-5) C = min(C, d0raw / dn);
            }
            else
            {
                // The point is on the wall ABOVE the pour: the band the slosh
                // wetted, or the dip it left. The ray is in air there, and it is
                // in the liquid only from where it crosses the plane going down
                // to where it leaves the vessel. Taken from the wall point for the
                // whole vessel chord, which is what this did, every ray that ran
                // level or upward shaded the air gap as a full column of pour, so
                // a bottle on its side wore liquid-coloured curd standing above
                // its line up to the band top, coming and going with the slosh.
                if (dn >= -1e-5) C = 0;
                else             C = max(C - d0raw / dn, 0);
            }

            // Sampled at the shaded point, NOT at the chord midpoint. The midpoint
            // slides along the ray as the view turns, so the murk swims about and
            // reads as a pattern that belongs to the camera; how cloudy the liquid
            // is where you are looking is a property of the liquid.
            float3 sigmaS, sigmaT;
            LiquidCoeffs(pO, sigmaS, sigmaT);

            float3 A = sigmaT * (1 - dn);
            float3 f = (1 - exp(-A * C)) / max(A, 1e-4);
            half3  inscat = sigmaS * f * exp(-sigmaT * d0)
                          * lightIn * Phase(dn) * _ScatterStrength;

            // light also comes in sideways through the vessel wall, one wall radius
            // of travel whatever the depth, so only the outward leg varies along the
            // ray. This is what keeps the bottom of a real bottle glowing rather
            // than going black the way a surface-lit-only column does.
            float3 fs = (1 - exp(-sigmaT * C)) / max(sigmaT, 1e-4);
            inscat += sigmaS * fs * exp(-sigmaT * (_BoundsY.z * objScale))
                    * lightIn * _SideLight * _ScatterStrength;

            inscat += GlowLight() * (1 - exp(-sigmaT * C));
            return inscat + exp(-sigmaT * C) * backdrop;
        }

        v2f vert (appdata v)
        {
            v2f o;
            UNITY_SETUP_INSTANCE_ID(v);
            UNITY_INITIALIZE_OUTPUT(v2f, o);
            UNITY_TRANSFER_INSTANCE_ID(v, o);
            UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

            float3 wp = mul(unity_ObjectToWorld, v.vertex).xyz;

            BottleSurface surf = BottleSolveSurface();
            float3 nW      = surf.plane.xyz;
            float  dPlane  = surf.plane.w;
            float  agit    = surf.agit;
            float  scaleXZ = surf.scaleXZ;

            // per-eye ray, ortho-safe (shadertrixx ReferenceSDF pattern)
            float  howOrtho = UNITY_MATRIX_P._m33;
            float3 camW     = UNITY_MATRIX_I_V._m03_m13_m23;
            float3 orthoFwd = -UNITY_MATRIX_I_V._m02_m12_m22;
            float3 c2v      = wp - camW;
            float3 orthoRay = orthoFwd * dot(c2v, orthoFwd);
            o.rayO = lerp(camW, wp - orthoRay, howOrtho);
            o.rayD = lerp(c2v, orthoRay, howOrtho);

            // impulse ripple envelope (uniform per object)
            float iEp  = UNITY_ACCESS_INSTANCED_PROP(Props, _ImpulseEpoch);
            float wave = 0;
            if (iEp >= 0 && _Time.y >= iEp)
            {
                float itau = _Time.y - iEp;
                float iPh  = UNITY_ACCESS_INSTANCED_PROP(Props, _ImpulsePhase);
                wave = UNITY_ACCESS_INSTANCED_PROP(Props, _ImpulseAmp) * exp(-_ImpulseDamp * itau) * sin(_ImpulseOmega * itau + iPh);
            }

            // underwater only counts with the center eye inside the cavity,
            // otherwise looking up at a shelved bottle would trip it
            float3 camC = CenterCam();
            float3 camO = mul(unity_WorldToObject, float4(camC, 1)).xyz;
            // Guarded by vessel SIZE. The cavity test is a cylinder, and the eye
            // enters a 3 cm one simply by holding the bottle up to your face: the
            // surface pass then paints the whole pour _ColorDeep and the bottle
            // blinks dark as you move it. Only something you could actually get your
            // head inside can be looked at from within.
            bool bigEnough = _BoundsY.z * scaleXZ > 0.15;
            bool inCav = bigEnough && length(camO.xz) < _BoundsY.z
                && camO.y > _BoundsY.x && camO.y < _BoundsY.y;
            float uw = (inCav && dot(nW, camC) - dPlane < 0) ? -1.0 : 1.0;

            o.wpH    = float4(wp, dot(nW, wp) - dPlane);
            o.planeW = float4(nW, dPlane);
            o.envA   = float4(agit, wave, scaleXZ, uw);
            o.anchor = float4(unity_ObjectToWorld._m03_m13_m23,
                              dot(surf.planeRef.xyz, wp) - surf.planeRef.w);
            // The foam's own frame. The slosh plane is what the LIQUID does; the
            // foam on the wall is keyed to the still plane plus the slosh envelope
            // at this point, which decays with the slosh instead of oscillating
            // with it. Clamped the way the slope is, so a hard kick cannot throw
            // the envelope further up the wall than the plane could ever reach.
            float2 dxz = wp.xz - surf.centre.xz;
            float2 ab  = float2(dot(surf.sloshEnv.xy, dxz), dot(surf.sloshEnv.zw, dxz));
            float  env = min(length(ab), _MaxSlope * length(dxz)) * FoamFreshGate();
            o.still  = float2(wp.y - surf.planeStill.w, env);
            o.nrm    = UnityObjectToWorldNormal(v.normal);
            o.pos    = UnityObjectToClipPos(v.vertex);
            o.grabPos = ComputeGrabScreenPos(o.pos);
            UNITY_TRANSFER_FOG(o, o.pos);
            return o;
        }


        // Dithered to the display's step. The pour is a large, smooth gradient,
        // and an 8-bit target draws its 1/255 steps as contour lines across it,
        // which magnified through the see-through, the pocket lens or the pour's
        // own cylinder become nested lines curling round every bubble - the
        // "wood grain" reported over the whole liquid, and it creeps as the
        // shading drifts. Everything else shipped in this thread was real, but a
        // high-pass of the frame with the grab switched OFF still showed the
        // contours: they are quantisation, and only noise at the quantum hides
        // them. Interleaved gradient noise on the pixel, one step peak to peak.
        half3 Dither8 (half3 col, float2 px)
        {
            float n = frac(52.9829189 * frac(dot(px, float2(0.06711056, 0.00583715))));
            return col + (n - 0.5) * (2.0 / 255.0);
        }

        half3 ApplyBloomClamp (half3 col)
        {
            if (_Bloom < 0.5) col = saturate(col);
            return col;
        }

        // Body: liquid seen through the near wall, clipped at the plane
        half4 fragBody (v2f i) : SV_Target
        {
            UNITY_SETUP_INSTANCE_ID(i);
            UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
            float  agit = i.envA.x;
            float  fizz = Fizz();
            float3 q    = i.wpH.xyz - i.anchor.xyz;
            float3 qF   = FoamCoord(i.wpH.xyz);
            float3 upOs = normalize(mul(i.planeW.xyz, (float3x3)unity_ObjectToWorld));
            // The frame the foam is SAMPLED in is the rest up, never the live
            // normal. A frame built on the sloshing normal turns with every swing
            // wherever its construction blends between two axes - near upright for
            // the axis-first frame, near lying-with-X-up for the X-first one - and
            // a bottle shaken along its length had its crown pattern turning
            // sideways with each half cycle. Built on the rest up, the frame only
            // changes when the bottle is turned, and the pattern rides the tilting
            // surface as a raft does: it rotates with it and does not slide.
            float3 upS  = FoamUpStill();
            float3 N    = normalize(i.nrm);
            float3 nF   = FoamNrmOS(N);
            float  head = FoamHead(qF, upS, agit, fizz);
            // The band's TOP is measured from the STILL plane, plus the slosh
            // envelope at this point. Clipping against the sloshing plane, which is
            // what this did, swung the top of the foam up and down the glass with
            // every wobble, so lumps of head appeared and vanished at the slosh
            // frequency. The liquid line underneath still wobbles (that is wpH.w);
            // the foam above it holds at its high-water mark and drains with the
            // slosh. The head here is read in the still frame for the same reason.
            float  hStill = i.still.x;
            float  headS  = FoamHead(qF, FoamUpStill(), agit, fizz);
            float  bandTop = FoamClingTop(qF, nF, headS, agit) + i.still.y;
            // What this pour can foam AT ALL. The band above the line was drawn a
            // full head thick whatever the head was, and so was the dip of a slosh,
            // so a still spirit with no head threw up foam wherever the slosh
            // reached. A material that cannot raise half a millimetre of head gets
            // no foam on the wall; it gets the film below instead.
            half   headGate = saturate((_FoamHeight + _FoamHeightAgit) / 0.0005);
            half   thickR;
            half   resid   = FoamResidue(qF, nF, hStill, i.anchor.w, bandTop, headS, thickR);
            bool   oldOnly = (hStill > bandTop) && (resid > 0.5);
            clip(oldOnly ? 1.0 : bandTop - hStill);
            // the residue sits on empty glass: no pour behind it to carry bubbles
            if (oldOnly) fizz = 0;
            float depthB = -i.wpH.w;
            float3 rd = normalize(i.rayD);
            float3 V  = -rd;
            float3 nW = i.planeW.xyz;

            half3 lightIn = SurfaceLight(nW);

            // What is behind the pour. The transport already works out how much of it
            // survives (T = exp(-sigmaT * C)), so the beer's own absorption over the
            // real chord decides how see-through it is: no extra opacity knob, and
            // thin edges go clear while a full width does not. The body pass stays
            // OPAQUE while doing it, which is what keeps the depth-write sorting the
            // whole design rests on. Mirrors fall back to the cube, where grab
            // ordering is not something to rely on.
            // gravity-aligned rising bubbles, anchored to the bottle: two planar
            // projections blended by facing, faded out on floors and shoulders, plus
            // a finer faster stream so the fizz does not read as one sliding sheet.
            // Gas scatters white, so they take the foam colour, not the pour's.
            // The pour swings as it sloshes and carries its bubbles with it. The
            // slosh slope comes straight back out of the surface normal, and the
            // field is sampled in the fluid's own frame: displaced sideways by the
            // swing, and up or down by the local surface elevation (slope . xz is
            // exactly that elevation). Strongest at the surface, nothing at the
            // bottom. Shaking therefore stirs the fizz through the liquid instead
            // of leaving it climbing in tidy columns, and it settles as the same
            // oscillator that drives the surface decays.
            float2 slosh = -nW.xz / max(nW.y, 1e-3);
            float  cavH  = max((_BoundsY.y - _BoundsY.x) * i.envA.z, 1e-4);
            float  sway  = saturate(1 - depthB / cavH);
            float3 qb = q;
            // Two halves of one carry, and only one of them was scaled. Sideways
            // is bounded by _BubbleSlosh: at _MaxSlope that is 10 mm. The vertical
            // half is the local surface elevation, slope . xz, with no knob and no
            // clamp - at the wall of this bottle it reaches 14 mm, HALF THE RADIUS
            // and four to seven bubble widths, so the whole field pumps through the
            // glass every time the pour swings. Same treatment for both, so they
            // cannot disagree about how hard the fluid drags its bubbles.
            qb.xz -= slosh * _BubbleSlosh * sway;
            qb.y  -= dot(slosh, q.xz) * sway * _BubbleSloshLift;

            // The sheets blend SHARPER for the bubbles than the curd does. A sheet
            // projected onto a wall that is turning away from it is stretched, and
            // its bubbles arrive as tall ellipses and then as lines; at the curd's
            // sharpness that sheet still carried a tenth of the field sixty degrees
            // off its axis, and close up the pour was crossed with wavy vertical
            // hairlines that crept with the rise, wood grain over the whole wall.
            half3 tw = TriplanarWeights(N);
            tw = tw * tw * tw;
            tw /= max(tw.x + tw.y + tw.z, 1e-5);

            // Which nucleation site this column belongs to. Sampled BEFORE the rise
            // because the rise now depends on it: sites do not release in lockstep.
            // The curd channel is a raft of packed bubble DOMES now - bright at
            // each centre, ~0.2 in the gaps - and three things in this shader read it as if it were still the
            // old photographed foam with a mean of 0.54. Each of them wants a
            // different thing from it, and each gets it by reading at the mip where
            // that thing lives, then remapping against the statistics the generator
            // prints (mean 0.68; mip 5 spans about 0.50 - 0.88, mip 4 about
            // 0.45 - 0.92). Read at mip 0 with the old remap, the stream mask
            // masked out most of the wall and the wall bubbles all but vanished.
            //
            // The stream mask wants which COLUMN a bubble is in: smooth and low
            // frequency, so mip 5, where the cells have averaged into a soft field.
            half stream = saturate((tex2Dlod(_BubbleTex,
                              float4(q.xz * _BubbleScale * 6, 0, 5)).g - 0.50) / 0.38);


            // the small ones never really stick; they just drift up slowly
            float rise = _Time.y * _BubbleRise;

            // Two sizes, and the fine one rises SLOWER. That is the way round it
            // happens: drag scales with radius while buoyancy scales with volume,
            // so a small bubble climbs at a fraction of a large one's speed. The
            // old second octave was finer AND faster, which is backwards, and it
            // is what made the fizz read as one sheet sliding past rather than as
            // two populations moving through each other.
            // The ones ON THE GLASS nucleate, grow, let go and are gone, and a new
            // one takes the spot: a cycle on each bubble's OWN phase, read from
            // the map with the bubble, so neighbours release at different moments
            // and no two points of one bubble ever disagree (see BubbleCycle). The
            // phase used to be a smooth field of the wall times 7.3, which wrapped
            // along that field's iso-lines: seven contours per blob of snapped,
            // fading bubbles, nested and creeping with the cycle - the "wood grain"
            // and "fingerprint" reported over the pour.
            half4 coarse = BubbleLayer(qb, _BubbleScale, 0.0, tw, _BubbleRelease);
            half4 fine   = BubbleLayer(qb, _BubbleScale * _BubbleFineScale,
                                       rise * _BubbleFineRise, tw, 0.0);
            // Bubbles COLLECT under the surface. Every bubble in the column rises
            // the height of the pour and then arrives at the plane, where it sits
            // until it bursts through into the head - so the last centimetre under
            // the waterline holds far more of them than the body of the pour does.
            // Look at any glass of lager: a packed band of bubbles right under the
            // head, thinning to a few rising streams below. Two things happen in
            // that band: the fine population fills in, and the stream mask stops
            // applying, because bubbles that have finished rising are no longer in
            // the columns they rose through.
            // depth clamped at the line: above the pour the exponential ran away,
            // marked every bubble present and let their rims show through the wet
            // foot of the head as rings and grain across the whole band
            half pile = exp(-max(depthB, 0.0) / max(_BubblePileDepth, 1e-4)) * _BubblePile;
            half fineMix = saturate(_BubbleFineMix + pile);
            half core = saturate(coarse.x + fine.x * fineMix);
            half bandL = saturate(coarse.y + fine.y * fineMix);
            float2 bnxy = coarse.zw + fine.zw * fineMix;

            // carbonation nucleates at a few spots on the glass and climbs in
            // streams, not as an even curtain. The mask is a function of xz only,
            // so a stream stands still while its bubbles rise through it.
            half mask = saturate((stream - _BubbleStreams) / max(1 - _BubbleStreams, 1e-3));
            // a shaken bottle fizzes off its whole wall, not from a few fixed spots;
            // and the band under the surface is full whatever the streams are doing.
            // The mask is a PRESENCE, applied to the whole bubble: coverage, rim,
            // shade and glint all fade together where a column is not. Scaling the
            // coverage alone, which is what this did, handed the rim term a thinned
            // disc, and a thinned disc IS an edge to 4c(1-c): the mask's own
            // contours were drawn across the pour as wood grain.
            half pres = lerp(mask, 1.0, saturate(agit + pile));
            // and only IN the pour: the wall above the line carries foam, not
            // bubbles on the glass, faded in over the first millimetres down
            pres *= saturate(depthB / 0.003);
            core  *= pres;
            bandL *= pres;


            // The sphere normal is needed BEFORE the backdrop is sampled, because a
            // bubble is a gas lens sitting in the pour and what it does to the view
            // is displace what is behind it. Built off the DOME, not the coverage:
            // coverage is flat inside a bubble, so a normal from it only tilts at
            // the rim and the highlight collapses onto the outline.
            half   cov  = saturate(core);
            float3 bn   = normalize(float3(bnxy * _BubbleRound,
                                           sqrt(saturate(1.0 - dot(bnxy, bnxy)))));

            // the ray refracted INTO the pour: the grab below follows it to its exit,
            // and the bubbles rising inside the pour are sampled along it
            float3 rdIn0 = refract(rd, N, _RefractEta);
            rdIn0 = (dot(rdIn0, rdIn0) > 1e-6) ? normalize(rdIn0) : rd;

            half3 seen;
            if (_SeeThrough > 0.5 && _VRChatMirrorMode == 0)
            {
                // Sample where the bent ray actually LEAVES the pour, projected back
                // to the screen. A flat screen-space nudge along the normal cannot
                // lens: a cylinder of liquid inverts what is behind it, and only
                // following the real refracted ray to its exit reproduces that. The
                // chord comes from the same analytic vessel solve the transport uses.
                float3 rdIn = rdIn0;

                // A bubble clinging to the wall is a POCKET OF GAS between the glass
                // and the pour, so the ray crossing it steps glass -> gas -> beer
                // rather than glass -> beer. That is a much bigger index step, and
                // the pocket is a spherical cap, so it works as a DIVERGING lens:
                // what is behind a bubble is displaced further than what is behind
                // the wall beside it, and at a grazing angle the step goes past the
                // critical angle and the bubble turns mirror instead. Offsetting the
                // grab by the bubble's own normal, which is all this used to do,
                // only slides the backdrop about - it never changes the MEDIUM, so
                // the rings kept reading as decals printed on the glass.
                float3 rdGas = refract(rd, N, _BubbleEta);
                half   tir   = (dot(rdGas, rdGas) > 1e-6) ? 0.0 : 1.0;
                rdGas = (tir < 0.5) ? normalize(rdGas) : reflect(rd, N);
                // The lens is faded out as the bubble field is MAGNIFIED. Displacing
                // the grab across a bubble's edge spreads whatever lies behind it,
                // and behind it is an 8-bit grab of a smooth wall: its 1/255 steps,
                // invisible at their own spacing, came out as nested contour lines
                // curling round every bubble once a texel spanned pixels, and they
                // crept with the rise. A bubble a hand's width from the eye is
                // sixty pixels across and lenses nothing worth seeing; the fade
                // starts where a texel is a couple of pixels, the same yardstick the
                // glint uses to give up.
                float  bubTpp  = length(fwidth(qb)) * _BubbleScale * _BubbleTex_TexelSize.z;
                half   lensRes = smoothstep(0.05, 0.6, bubTpp);
                float3 rdInL = normalize(lerp(rdIn, rdGas, cov * _BubbleLens * lensRes));

                // The exit is where the ray leaves the LIQUID, which is the surface
                // when that comes first, exactly as the transport's chord is cut.
                // Taken always to the far wall, as this was, a fragment just under
                // the waterline of a tilted bottle sent its sample most of a bottle
                // length up the neck, to wherever the room happened to be behind
                // that point, and since the transport had let nearly all of it
                // through, that is what the pixel showed. Where the room there was
                // the horizon, the bubble lens - a per-pixel nudge to the ray, so a
                // per-pixel walk of the far exit - scattered the sample across sky
                // and sea, and the band edge wore horizon-coloured speckle at every
                // viewing angle that laid the refracted rays along the wall.
                float3 pOg  = mul(unity_WorldToObject, float4(i.wpH.xyz, 1)).xyz;
                float3 rdOg = normalize(mul((float3x3)unity_WorldToObject, rdIn));
                float  Cg   = VesselExit(pOg, rdOg) * i.envA.z;
                float  dnG  = dot(nW, rdIn);
                if (dnG > 1e-5) Cg = min(Cg, depthB / dnG);
                Cg = max(Cg, 0.0);
                // the lens is a bubble's own doing and reaches a bubble's distance:
                // its deflection rides the first two radii of the chord, not all of it
                float  lensReach = min(Cg, 2.0 * _BoundsY.z * i.envA.z);
                float3 exitW = i.wpH.xyz + rdIn * Cg + (rdInL - rdIn) * lensReach;
                float4 esp = ComputeScreenPos(UnityWorldToClipPos(exitW));

                float2 straightUV = i.grabPos.xy / max(i.grabPos.w, 1e-4);
                // an exit that projects behind the eye has no screen position;
                // take the straight sample rather than a corner of the frame
                float2 bentUV     = (esp.w > 1e-4) ? esp.xy / esp.w : straightUV;
                float2 guv = saturate(lerp(straightUV, bentUV, oldOnly ? 0.0 : _SeeThroughRefract)
                                      + bn.xy * (_BubbleRefract * cov * fizz * lensRes));
                seen = UNITY_SAMPLE_SCREENSPACE_TEXTURE(_GrabTexture, guv).rgb;

                // the back of the far wall's label, where the ray leaves the pour
                half  labB;
                half3 paperB = FarLabel(mul(unity_WorldToObject, float4(exitW, 1)).xyz,
                                        lightIn, labB);
                seen = lerp(seen, paperB, labB);
            }
            else
            {
                seen = EnvCube(refract(rd, N, _RefractEta), _RefractMip);
            }
            // Looking UP through the pour, what lies beyond it is not the world
            // behind the bottle: it is the UNDERSIDE of the head. The transport
            // already stops its chord at the surface plane, but the backdrop it
            // carried through was still whatever the grab or the cube saw, so from
            // below a head two centimetres thick simply was not there - you could
            // look up into the bottle and see straight past the foam. The surface
            // pass cannot cover this either: it is Cull Front, so its plane hit sits
            // BEHIND the near wall the body pass has already written, and it loses
            // the depth test every time. Stand the head up at the crossing instead,
            // the same way the far label is stood up at its own exit.
            //
            // Shaded DROWNED, at the wet end of FoamVolume, because that is the face
            // being looked at: the underside of a head is still full of beer, so it
            // is stained the pour's colour and lets the pour through. Shading it dry
            // would put a white lid across the top of the bottle seen from below,
            // which is the exact failure the wet term was added to fix on the wall.
            // Same runaway on the way up: a ray nearly parallel to the surface
            // reaches it a long way off, the crossing goes as 1/upDot, and the foam
            // sampled there has derivatives that streak it to the horizon. It is
            // also looking through that entire length of pour, which is the same
            // thing the transport says, so the honest move is to fade the
            // substitution out as the ray grazes rather than to trust a coordinate
            // that has stopped meaning anything.
            float upDot = dot(nW, rd);
            half  upLook = smoothstep(0.06, 0.25, upDot);
            if (upLook > 0.001)
            {
                float tPlane = (i.planeW.w - dot(nW, i.wpH.xyz)) / upDot;
                float3 pOgU  = mul(unity_WorldToObject, float4(i.wpH.xyz, 1)).xyz;
                float3 rdOgU = normalize(mul((float3x3)unity_WorldToObject, rd));
                // only when the ray really reaches the surface: a shallow one leaves
                // through the side wall long before it ever gets there, and standing
                // the head up on that would paint foam across the whole far wall
                float  tWall = VesselExit(pOgU, rdOgU) * i.envA.z;
                if (tPlane > 0 && tPlane <= tWall)
                {
                    float3 qU    = FoamCoord(i.wpH.xyz + rd * tPlane);
                    float3 uN    = FoamMoundNormal(qU, upOs, upS, agit, fizz, i.envA.z);
                    float  headU = FoamHead(qU, upS, agit, fizz);

                    // The same raft, so the same holes. The crown dissolves on the
                    // break-up threshold and this did not, which is how one layer
                    // ended up disagreeing with itself about whether it was there:
                    // a bottle whose head had settled back to _FoamResidual showed
                    // bare liquid from above and a full sheet of foam from below.
                    float3 sA, sB;
                    FoamFrame(upS, sA, sB);
                    float2 qS2   = float2(dot(qU, sA), dot(qU, sB));
                    half   nzU   = saturate((tex2Dlod(_BubbleTex,
                                     float4(qS2 * _FoamTexScale * 0.24, 0, 4)).g - 0.45) / 0.47);
                    half   drainU = 1.0 - saturate(headU / max(_FoamBreak, 1e-5));
                    half   coverU = smoothstep(drainU - _FoamBreakSoft,
                                               drainU + _FoamBreakSoft, nzU + _FoamBreakSoft);

                    // Thickness against the AUTHORED head, never against the current
                    // nominal. FoamHead returns nominal * lumpiness, so head/nominal
                    // is scale FREE - it sits around 1 whether there are twelve
                    // millimetres of foam up there or less than one, and a layer
                    // measured that way can never thin out. Measured against
                    // _FoamHeight it tracks the real head: full when the bottle is
                    // fresh, a film once it has settled, thinner again lying down.
                    half4  fv = FoamVolume(qU, rdOgU, uN, lightIn, upS, 0.0, _FoamWet,
                                           headU / max(_FoamHeight, 1e-5));
                    seen = lerp(seen, fv.rgb + seen * (1 - fv.a), upLook * coverU);
                }
            }

            // no pour behind the residue: nothing to transport through
            half3 body = oldOnly ? seen
                       : LiquidRadiance(i.wpH.xyz, rd, nW, i.planeW.w, i.envA.z, seen, lightIn);

            // A bubble is a SPHERE of gas, and the eye finds spheres by their
            // highlight. A broad fresnel ring with a flat interior lights the whole
            // disc evenly, which reads as a painted dot however it is tinted: that
            // is what made the carbonation look like specks of mould stuck to the
            // glass. Three things fix it and none of them costs another tap.
            //
            // The RING goes tight, because a shell only turns edge-on at the very
            // rim; broad is what made it a splat. Just inside it goes DARK, which is
            // what total internal reflection does to a bubble wall and what gives
            // the thing an inside. And a small off-centre GLINT rides on the shell's
            // own sphere normal, which the map stores (B, A) and bilinear filtering
            // reproduces exactly at any magnification; differencing a height field
            // for it drew the texel grid as facets, then as nested lines. The
            // glint direction is a fixed SCREEN direction on purpose: a bubble's
            // highlight only has to be consistent, and chasing a world light through
            // a field that has no real geometry buys nothing.
            // the silhouette band comes from the projections, blended (see
            // BubbleLayer); rebuilt from the blended coverage it read every
            // cross-fade and every half-weight layer as an edge
            half  band = bandL;
            half  rim  = pow(band, _BubbleFresnel);
            // the shade fills the INSIDE of the shell, not a second ring inside the
            // first: a bright rim with a dark rim inside it is two concentric edges
            // on every bubble, which close up read as a fingerprint's whorls
            half  dark = saturate(cov - rim) * 0.5;

            half   spec = pow(saturate(dot(bn, normalize(float3(_BubbleLightDir.xy, 0.55)))),
                              _BubbleGloss) * cov;

            // the shaded side is a loss of light, so it multiplies the pour rather
            // than adding a grey wash over it
            // A gas shell is not a white wire. It is bright because it is
            // reflecting, and what it reflects is mostly the POUR around it, so the
            // rim carries the liquid's own colour and only a fraction of the foam's
            // white. Pure _FoamColor is what made the rings read as drawn-on.
            half3 bubTint = lerp(_ScatterColor.rgb, _FoamColor.rgb, _BubbleWhite);

            // Bubbles rising INSIDE the pour, not on the glass. The wall field is a
            // sheet: two planar projections blended by facing and read at the wall
            // point, so every bubble in the bottle sat on its near wall and the fizz
            // read as a wet decal however it was shaded. A pour is a volume, and the
            // eye knows a bubble is inside it by parallax and by the beer in front
            // of it. So: three samples along the refracted ray through the pour,
            // each reading a POINT field, rising in their own columns, carried by
            // the slosh like the wall ones, lit by what reaches their depth and
            // seen through the beer in front of them.
            //
            // The point field is ANALYTIC: a jittered grid of spheres, two grids
            // half a cell apart so the lattice does not show, each cell hashed for
            // its bubble's place, size and presence, each column for its pace. It
            // used to be the map read on the two upright sheets and the bubble
            // taken where BOTH had one - the intersection of two unrelated
            // flat-topped discs, which is a lens with two corners, a wedge or a
            // sliver far more often than a disc: the blocky chevrons that rose
            // from the base. A sphere cut by the sample surface is always a circle,
            // and it stays inside its own cell, so nothing is ever clipped square.
            // Applied before the wall bubbles, so those stay in front.
            if (_BubbleInner > 0.001 && fizz > 0.001 && depthB > 0.0)
            {
                float3 pOgI  = mul(unity_WorldToObject, float4(i.wpH.xyz, 1)).xyz;
                float3 rdOgI = normalize(mul((float3x3)unity_WorldToObject, rdIn0));
                float  Cin   = VesselExit(pOgI, rdOgI) * i.envA.z;
                float  dnI   = dot(nW, rdIn0);
                // the ray may leave through the surface before the far wall
                if (dnI > 1e-5) Cin = min(Cin, depthB / dnI);
                Cin = max(Cin, 0.0);
                float3 sigSI, sigTI;
                LiquidCoeffs(pOgI, sigSI, sigTI);
                // The cell is one bubble SPACING, not one map tile: the map holds
                // 520 bubbles of 3.2 to 11 px in 1024, a spacing of about a
                // 22nd of the tile, and the spheres take the map's own radii in
                // those cells. A cell the size of the tile put a sphere a third of
                // it across, centimetres of gas rising up the glass.
                float  scI   = _BubbleScale * _BubbleInnerScale * 22.0;
                float  riseI = _Time.y * _BubbleRise * _BubbleInnerRise * scI;
                half   agI   = saturate(agit);
                // cells per pixel at the wall: softens the rim to the pixel and
                // fades the cloud out once a bubble is a speck, the same yardstick
                // the lens and the glint give up by
                float  pxI   = length(fwidth(i.wpH.xyz)) * scI;
                half   gI    = fizz * _BubbleStrength * _BubbleInner
                             * (1.0 - smoothstep(0.35, 1.0, pxI));
                [unroll]
                for (int bi = 0; bi < 3; bi++)
                {
                    float  ti = Cin * (0.12 + 0.3 * bi);
                    float3 pI = i.wpH.xyz + rdIn0 * ti;
                    float  dI = max(depthB - ti * dnI, 0.0);
                    float3 qI = pI - i.anchor.xyz;
                    float  swI = saturate(1 - dI / cavH);
                    qI.xz -= slosh * _BubbleSlosh * swI;
                    qI.y  -= dot(slosh, qI.xz) * swI * _BubbleSloshLift;
                    float3 cq = qI * scI;
                    half   cI = 0.0;
                    [unroll]
                    for (int gi = 0; gi < 2; gi++)
                    {
                        float3 cg  = cq + float3(0.5, 0.37, 0.5) * gi;
                        float2 col = floor(cg.xz);
                        float4 hc  = BubbleHash(float3(col.x, 7.0 + 13.0 * gi, col.y));
                        // its own column, its own pace: a stream is one file of
                        // bubbles, and neighbouring streams do not keep step
                        float  yy  = cg.y - riseI * (0.7 + 0.6 * hc.x);
                        float3 id  = float3(col.x, floor(yy), col.y);
                        float4 h   = BubbleHash(id + 29.0 * gi);
                        // a bubble born inside the pour still rises in a stream
                        // from wherever it nucleated: presence per COLUMN from the
                        // same mask the wall uses, read at the column's centre so
                        // it is constant over the bubble and never cuts one
                        half strC = saturate((tex2Dlod(_BubbleTex,
                                        float4((col + 0.5) / scI * _BubbleScale * 6, 0, 5)).g
                                        - 0.50) / 0.38);
                        half mskC = saturate((strC - _BubbleStreams) / max(1 - _BubbleStreams, 1e-3));
                        half prob = lerp(mskC, 1.0, agI) * 0.6;
                        half here = step(h.w, prob);
                        half r    = lerp(0.07, 0.24, saturate(h.w / max(prob, 1e-4)));
                        // the centre keeps its radius clear of every face of the cell
                        float3 c  = 0.5 + (h.xyz - 0.5) * (1.0 - 2.0 * r);
                        float3 lp = float3(cg.x - id.x, yy - id.y, cg.z - id.z) - c;
                        float  d  = length(lp) / r;
                        half   w  = max(0.25, pxI / r);
                        cI = max(cI, here * (1.0 - smoothstep(1.0 - w, 1.0, d)));
                    }
                    half  bandI = saturate(4 * cI * (1 - cI));
                    half  rimI  = pow(bandI, _BubbleFresnel);
                    half  darkI = saturate(pow(bandI, _BubbleFresnel * 0.4) - rimI);
                    half3 Ti   = exp(-sigTI * ti);
                    half3 litI = lightIn * (0.35 + 0.65 * exp(-sigTI * dI));
                    body *= 1.0 - Ti * darkI * cI * _BubbleShade * 0.5 * gI;
                    body += Ti * cI * (rimI * _BubbleRim + _BubbleCore * 3.0) * bubTint * litI * gI;
                }
            }

            body *= 1.0 - saturate(dark * _BubbleShade * fizz * _BubbleStrength);
            body += (rim * _BubbleRim + cov * _BubbleCore)
                  * fizz * _BubbleStrength * bubTint * lightIn;
            // the glint stays white: it is a specular, and speculars do not take
            // the colour of the thing they are on
            body += spec * _BubbleGlint * fizz * _BubbleStrength * lightIn;

            half fres = pow(1 - saturate(dot(N, V)), _FresnelPower);
            half3 refl = EnvCube(reflect(-V, N), _RefractMip * 0.5);
            if (_Bloom > 0.5) refl *= _BloomIntensity;
            body += refl * fres * _ReflectStrength * (oldOnly ? 0.0 : 1.0);

            // the head, fading out over the soak depth below it
            // the soak takes what the standing head leaves of the budget: 2 cm of it
            // is nothing in an upright column and most of the pour lying down
            float soak = min(_FoamWidth + _FoamWidthAgit * agit,
                             max(FoamBudget() - FoamNominal(agit, fizz), 0));
            // Drips. A straight lower edge reads as a painted band however well the
            // curd inside it is shaded, so the soak depth varies along the
            // waterline. Read through the wall unwrap, which is isometric on the
            // wall whichever way the bottle lies.
            half dripNz = tex2Dlod(_BubbleTex,
                          float4(FoamUVWall(qF, nF, _FoamTexScale * 0.09), 0, 3)).g;
            soak *= 1.0 + _FoamDrip * (dripNz * 2.0 - 1.0);
            half  foam = smoothstep(-max(soak, 1e-5), 0.0, i.wpH.w);

            // Meniscus: surface tension pulls the pour up the wall, so the waterline
            // is a thin lens that both thins the liquid and catches light. Killed
            // where the head covers it, because a waterline under two centimetres of
            // foam has nothing to catch: left ungated it burns a bright horizontal
            // line straight through the head, which is the disc's rim seen edge-on
            // and reads as a scratch across the glass.
            half men = (1 - smoothstep(0, max(_MeniscusWidth, 1e-5), depthB))
                     * (1 - foam);
            body += men * men * _MeniscusGain * _ScatterColor.rgb * lightIn;

            // foam is a real layer, not an edge band: solid from the plane up to
            half3 col = body;
            if (foam > 0.001)
            {
                float3 dOs = normalize(mul((float3x3)unity_WorldToObject, MarchDir(i.wpH.xyz, rd)));
                // drowned at the waterline, dry at the crown; i.wpH.w is the
                // signed height above the pour, so this needs no extra solve
                half wet = _FoamWet * (1.0 - saturate(i.wpH.w / max(head, 1e-5)));
                // the residue is a draining film: wet through and thinning
                if (oldOnly) wet = _FoamWet;
                // Below the foam line and above the liquid: the dip of a slosh,
                // or the floor of a drained bottle. That foam is as thick as the
                // head is, so the leftover puddle subsides with it instead of
                // lying there as a full raft until the line finally passes it.
                // half wet: fully wet took the pour's colour and the puddle read as
                // a dark pool of beer rather than the tan foam it is
                half   thickB = headGate;
                if (hStill < 0.0)
                {
                    // Below the still level and above the pour: the floor of a
                    // drained bottle, or the dip of a slosh. The floor keeps its
                    // half-wet ring that subsides with the head. The dip is the
                    // head's own side, as deep as the band above it and wetted on
                    // the same ramp from the LIVE line; given the floor's constant
                    // wetness instead, the still level drew a horizon across the
                    // wall between dry foam above and wet foam below, wherever the
                    // pour had swung away from it.
                    half fresh = FoamFreshGate();
                    thickB = lerp(saturate(headS / max(_FoamHeight, 1e-5)), headGate, fresh);
                    wet    = lerp(_FoamWet * 0.5, wet, fresh);
                }
                half   cylF = FoamCylFor(nF);
                half4  fv  = FoamVolume(qF, dOs, nF, lightIn,
                                        FoamUpFor(cylF, upS), cylF, wet,
                                        oldOnly ? thickR : thickB);
                // premultiplied, so what the curd does not cover keeps the pour
                col = lerp(body, fv.rgb + body * (1 - fv.a), foam);

                // A still spirit leaves no head on the glass; it leaves a FILM. The
                // wall the slosh reached stays wet and drains back in streaks, the
                // legs of a swirled whisky: transparent, the pour behind it tinted
                // a shade, a sheen where the film faces the light, streaked DOWN
                // GRAVITY whichever way the bottle is held (a wall frame of the
                // horizontal tangent and the still up, not the bottle's own unwrap,
                // which ran the legs sideways on a bottle on its side), and gone
                // on its own clock.
                if (headGate < 0.999 && !oldOnly)
                {
                    float3 tL = cross(upS, nF);
                    tL = (dot(tL, tL) > 1e-6) ? normalize(tL) : float3(1, 0, 0);
                    // centimetre streaks, eight times longer than wide
                    float2 legsUV = float2(dot(qF, tL), dot(qF, upS) * 0.12) * _FoamTexScale * 0.6;
                    half  legsNz = tex2Dlod(_BubbleTex, float4(legsUV, 0, 2)).g;
                    half  legs = saturate((legsNz - 0.34) * 2.5);
                    // the film drains on its own clock, from the last shake, and
                    // its wet mark recedes toward the line as it goes: the slosh
                    // envelope it sits under is kept up by every twitch of the hand
                    float agEp  = UNITY_ACCESS_INSTANCED_PROP(Props, _AgitationEpoch);
                    half  drainL = (agEp >= 0 && _Time.y >= agEp) ? exp(-_LegsDrain * (_Time.y - agEp)) : 0.0;
                    // the wet mark is the whole band top: the slosh envelope plus
                    // the splash the agitation threw up (_FoamCling), so a shake
                    // straight along the axis, which sloshes nothing, wets the wall too
                    half  topL   = max(bandTop, 0.0) * drainL;
                    half  film = (1.0 - headGate) * foam * FoamFreshGate() * legs * drainL
                               * (1.0 - smoothstep(max(topL - 0.002, 0.0), topL + 1e-4, hStill));
                    // a film, not a layer: a few hundredths of a millimetre of
                    // spirit on the glass tints what is behind it barely and shows
                    // mostly as a sheen where it faces the light
                    half3 tintF = lerp(half3(1, 1, 1), _TransmitColor.rgb, _LegsTint);
                    half  sheen = pow(1.0 - saturate(dot(N, V)), 3.0) * _LegsSheen;
                    col = lerp(col, body * tintF + refl * sheen, film);
                }
            }

            col = Dither8(ApplyBloomClamp(col), i.pos.xy);
            half4 c = half4(col, 1);
            UNITY_APPLY_FOG(i.fogCoord, c);
            return c;
        }

        // Surface: interior backfaces; flat disc where the eye ray crosses the
        // plane inside the vessel, true depth written for correct sorting
        half4 fragSurface (v2f i, out float outDepth : SV_Depth) : SV_Target
        {
            UNITY_SETUP_INSTANCE_ID(i);
            UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
            outDepth = i.pos.z;
            float3 nW = i.planeW.xyz;
            float  dP = i.planeW.w;
            float  agit = i.envA.x;
            float  fizz = Fizz();
            half3  lightIn = SurfaceLight(nW);
            half3  col;

            if (i.envA.w < 0)
            {
                col = _ColorDeep.rgb * lightIn + GlowLight();   // eye inside the liquid
            }
            else
            {
                float3 rd = normalize(i.rayD);
                float  dn = dot(nW, rd);
                // crossing the plane on the way UP means the eye is under the pour
                bool   fromBelow = dn > 0;
                float  tFrag = length(i.wpH.xyz - i.rayO);
                float  tP0 = (abs(dn) > 1e-5) ? (dP - dot(nW, i.rayO)) / dn : -1.0;
                float3 pS0 = i.rayO + rd * tP0;
                float3 pS0o = mul(unity_WorldToObject, float4(pS0, 1)).xyz;
                float  rVessel = VesselRadiusAt(pS0o);

                // Validity is decided on the LIQUID plane, which is a clean
                // ray-plane hit that covers the whole cross-section. The head top is
                // a noisy offset from it, and re-testing the RAISED hit fails
                // wherever the noise pushes it past the wall or the cavity top,
                // which punches holes straight through the head.
                bool disc = tP0 > 0 && tP0 < tFrag
                    && length(pS0o.xz) <= rVessel * 1.02
                    && pS0o.y >= _BoundsY.x && pS0o.y <= _BoundsY.y;

                // what you see on top is the top of the head, not the waterline;
                // clamped so a full vessel cannot push it out through the cavity top
                float3 upOs = normalize(mul(nW, (float3x3)unity_ObjectToWorld));
                float3 upS  = FoamUpStill();
                // clamped by where the glass is still this wide, not by the cavity
                // top: a column out near the wall runs into the neck long before it
                // reaches the top
                float  nominal  = FoamNominal(agit, fizz);
                float  headFull = FoamHead(pS0o, upS, agit, fizz);
                float  head = min(headFull,
                                  max(VesselTopForAt(pS0o) - pS0o.y, 0)
                                  * i.envA.z);

                // The head top is a shift of head/dn along the ray from the liquid
                // hit, and that shift is taken HONESTLY. It runs away as the ray
                // goes parallel to the surface - head/dn reaches 20x the head at the
                // floor on dn - and the temptation is to clamp it to something the
                // cavity can hold. Do not: a clamped shift lands somewhere the head
                // top is not, and that somewhere is IN FRONT of the near wall, so
                // the disc wins the depth test against the body pass and paints a
                // bright ribbon of foam straight across the middle of the head,
                // sticking out past it at both ends. A grazing ray cannot see the
                // top of the head through the side of the glass at all, and the
                // honest shift says exactly that by landing outside the vessel,
                // where onTop rejects it.
                float  dnSafe = (dn < 0) ? min(dn, -0.05) : max(dn, 0.05);
                // Raised to the head's TOP only when looking down at it. From
                // underneath, the first thing the ray meets is the head's BOTTOM
                // face, which is the liquid plane itself - raising through the layer
                // there shades the far side of the sheet and writes its depth, so
                // the underside was being drawn as the top seen through the foam.
                float  tP = fromBelow ? tP0 : tP0 + head / dnSafe;
                float3 pS = i.rayO + rd * tP;

                // Raising the plane slides the hit along the RAY, so it lands at a
                // different xz, not just a different height: the radius it was
                // tested at down on the liquid plane says nothing about whether it
                // still fits up here. Test the raised hit itself. Where it does not
                // fit, the ray is meeting the head's side wall rather than its top.
                float3 pSo = mul(unity_WorldToObject, float4(pS, 1)).xyz;
                // The Y bounds are not optional here. VesselRadius CLAMPS its argument,
                // so it hands back a legal radius for any height at all, and a point
                // that has run far in front of the bottle still passes a radius-only
                // test whenever the ray lies near the bottle's axis. It then writes
                // SV_Depth in FRONT of the glass, the glass fails ZTest and is thrown
                // away, and the foam draws straight over the label.
                bool onTop = length(pSo.xz) <= VesselRadiusAt(pSo) * 1.02
                    && pSo.y >= _BoundsY.x - 1e-4 && pSo.y <= _BoundsY.y + 1e-4
                    && tP > 0 && tP <= tFrag;

                // the head's own surface normal, so the top is a lumpy mound instead
                // of a lid with a pattern printed on it; shared by both crown paths
                float3 mN = FoamMoundNormal(pS0o, upOs, upS, agit, fizz, i.envA.z);

                // Which FACE of the head this is. Crossing the plane on the way UP
                // means the eye is under the pour, so what it meets there is the
                // head's DROWNED underside, not its dry crown. Same surface, other
                // side: turn the mound normal round to face the eye and take the wet
                // end of FoamVolume. Shading it dry from below is what makes the
                // inside of a bottle look like it has a white lid fitted to it - the
                // same failure the wet term was added to fix on the wall, in the one
                // place the wall term never reaches.
                // The WETNESS flips, the normal does not. FoamVolume already turns
                // its march round to enter through whichever face the ray arrived at
                // (`dot(dOs, nOs) > 0`), so handing it a downward normal on top of
                // that buys nothing - and it costs the lighting, because the relief
                // probe is then sampled pointing at the ground and the whole
                // underside comes out grey-green instead of creamy. A head is lit
                // from ABOVE whichever side of it you are standing on; what changes
                // underneath is that it is drowned, not which way the light comes.

                // ONE crown path. The raised hit decides where the depth is written
                // and nothing else: where it lands outside the vessel (a small neck
                // disc seen from a hand's width away at a grazing angle throws it
                // out for most of the disc) the surface is still the top of the
                // head and is shaded exactly as it is anywhere else, from the flat
                // waterline hit. A separate fallback drew the curd here WITHOUT the
                // raft mask, so a wine that should show its pour between rafts went
                // solid foam the moment the eye came close to it.
                if (disc)
                {
                    float3 pSh = onTop ? pS : pS0;
                    float wallDist = max(rVessel - length(pS0o.xz), 0) * i.envA.z;

                    // Textured from pS0, the flat waterline hit, NOT from pS. pS is
                    // pS0 pushed along the VIEW RAY by head/dn, so its xz carries a
                    // term of rd.xz * head/dn: the sample point slides sideways as
                    // the camera turns, and the whole head appears to swim over the
                    // pour. It is not a small error either. With a 12 mm head, going
                    // from a 25 degree view down to 65 moves the sample 0.7 of the
                    // bottle's radius, and at 10 degrees it is past two radii.
                    // pS0 lies on a FIXED plane, so anything keyed to it is stable
                    // under camera motion. pS stays what it must be, the thing the
                    // depth write uses, because that genuinely is where the head top
                    // is in space. (A real ray/height-field intersection was tried
                    // here for VR and made the stereo rivalry WORSE: the hit differs
                    // per eye and drags the texture with it.)
                    // two counter-scrolling octaves so the tile never reads as one
                    // The crown's own 2D coordinate, taken in the SURFACE's frame
                    // rather than in object XZ. Object XZ only spans the surface
                    // while the bottle is upright. Lay it on its side and the pour's
                    // top lies in a plane that CONTAINS the object Y axis, so .xz
                    // throws the long axis away: every field keyed to qS goes
                    // constant down the length of the bottle and comes out as
                    // straight lines running to the vanishing point. Recognise it by
                    // the lines being parallel to the bottle rather than radial -
                    // radial means atan2, parallel means a collapsed axis.
                    //
                    // FoamFrame already builds the frame that spans the surface for
                    // any orientation, and it is what FoamVolume projects the curd
                    // in, so keying these to it also puts them in step with the curd
                    // instead of in a frame of their own. Upright it is object XZ up
                    // to a mirror, so nothing standing on a shelf changes.
                    float3 sA, sB;
                    FoamFrame(upS, sA, sB);
                    float2 qS = float2(dot(pS0o, sA), dot(pS0o, sB));
                    float2 ruvA = (qS + _Time.y * _RippleSpeed * float2(1, 0.7)) * _RippleScale;
                    float2 ruvB = (qS - _Time.y * _RippleSpeed * float2(0.63, -0.91)) * _RippleScale * 2.7;
                    float3 ripA = UnpackNormal(tex2D(_RippleTex, ruvA));
                    float3 ripB = UnpackNormal(tex2D(_RippleTex, ruvB));
                    // The amplitude has to SETTLE, like everything else here does.
                    // A flat 0.25 floor meant a sealed bottle that had not been
                    // touched still had two normal octaves scrolling across its
                    // surface for ever - the one thing in this shader that never
                    // came to rest, on the one surface that most obviously should.
                    // Still beer is a mirror.
                    //
                    // The residual belongs to CARBONATION, not to a constant: a
                    // carbonated surface really is micro-disturbed by bubbles
                    // breaking at it, and fizz already decays to nothing for a sealed
                    // bottle and holds steady for an opened one, which is exactly the
                    // behaviour wanted. Agitation still overrides it when the bottle
                    // is moved.
                    half ripAmp = saturate(max(agit, fizz * _RippleFizz));
                    float2 g = (ripA.xy + ripB.xy * 0.55) * _RippleStrength * ripAmp;
                    float2 rdir = pS0o.xz / max(length(pS0o.xz), 1e-4);
                    float3 rdirW = mul((float3x3)unity_ObjectToWorld, float3(rdir.x, 0, rdir.y));
                    rdirW.xz /= max(length(rdirW.xz), 1e-4);
                    g += i.envA.y * cos(_ImpulseK * wallDist) * rdirW.xz * _ImpulseStrength;
                    float3 nS = normalize(nW + float3(g.x, 0, g.y));

                    half3 refl = EnvCube(reflect(rd, nS), _RefractMip * 0.5);
                    if (_Bloom > 0.5) refl *= _BloomIntensity;

                    half F = _SurfaceF0 + (1 - _SurfaceF0) * pow(1 - saturate(dot(nS, -rd)), 5);
                    if (fromBelow)
                    {
                        // Looking UP at the surface from inside the pour, the ray is
                        // LEAVING the liquid. Refracting it down into the beer and
                        // running the transport - which is what happens when this
                        // branch is reached from either side - shades the far side of
                        // the surface as more beer, so every hole the raft has opened
                        // reads as a black hole punched in the head instead of as
                        // daylight coming through it.
                        //
                        // Out through the surface with the reciprocal index, against
                        // the far side of the plane. Past the critical angle there is
                        // no way out: the underside of a liquid surface is a MIRROR
                        // there, and what it mirrors is the pour, which is the effect
                        // anyone who has looked up underwater has seen.
                        float3 rdOut = refract(rd, -nS, 1.0 / _RefractEta);
                        if (dot(rdOut, rdOut) > 1e-6)
                        {
                            // through the surface into the air above it and out of the glass:
                            // the room beyond, from the grab where there is one
                            float3 rdOutN = normalize(rdOut);
                            float3 pSoU = mul(unity_WorldToObject, float4(pSh, 1)).xyz;
                            float3 rdOoU = normalize(mul((float3x3)unity_WorldToObject, rdOutN));
                            float3 exitU = pSh + rdOutN * (VesselExit(pSoU, rdOoU) * i.envA.z);
                            float4 espU = ComputeScreenPos(UnityWorldToClipPos(exitU));
                            float2 suvU = i.grabPos.xy / max(i.grabPos.w, 1e-4);
                            float2 guvU = saturate(lerp(suvU, (espU.w > 1e-4) ? espU.xy / espU.w : suvU, _SeeThroughRefract));
                            if (_SeeThrough > 0.5 && _VRChatMirrorMode == 0)
                            {
                                col = UNITY_SAMPLE_SCREENSPACE_TEXTURE(_GrabTexture, guvU).rgb;
                            }
                            else
                            {
                                col = EnvCube(rdOutN, _RefractMip * 0.5);
                                if (_Bloom > 0.5) col *= _BloomIntensity;
                            }
                            // the far wall's label, where the ray leaves the air pocket
                            half  labU;
                            half3 paperU = FarLabel(mul(unity_WorldToObject, float4(exitU, 1)).xyz,
                                                    lightIn, labU);
                            col = lerp(col, paperU, labU);
                        }
                        else
                        {
                            col = LiquidRadiance(pSh + nW * 1e-4, reflect(rd, -nS), nW, dP,
                                                 i.envA.z, _ColorDeep.rgb * lightIn, lightIn);
                        }
                    }
                    else
                    {
                        // refract down into the pour and run the same transport, then
                        // split against the mirror by Schlick instead of adding a sheen
                        float3 rdIn = refract(rd, nS, _RefractEta);
                        rdIn = (dot(rdIn, rdIn) > 1e-6) ? normalize(rdIn) : rd;
                        // what lies beyond the pour along the refracted ray: the far wall's
                        // projection in the grab with the back of its label stood up at the
                        // exit, the way the body pass does it. A flat deep colour here made
                        // the surface an opaque pool floating in a clear spirit.
                        float3 pSoD = mul(unity_WorldToObject, float4(pSh, 1)).xyz;
                        float3 rdIoD = normalize(mul((float3x3)unity_WorldToObject, rdIn));
                        float3 exitD = pSh + rdIn * (VesselExit(pSoD, rdIoD) * i.envA.z);
                        float4 espD = ComputeScreenPos(UnityWorldToClipPos(exitD));
                        float2 suvD = i.grabPos.xy / max(i.grabPos.w, 1e-4);
                        float2 guvD = saturate(lerp(suvD, (espD.w > 1e-4) ? espD.xy / espD.w : suvD, _SeeThroughRefract));
                        half3 backD = (_SeeThrough > 0.5 && _VRChatMirrorMode == 0)
                                    ? UNITY_SAMPLE_SCREENSPACE_TEXTURE(_GrabTexture, guvD).rgb
                                    : EnvCube(rdIn, _RefractMip);
                        half  labD;
                        half3 paperD = FarLabel(mul(unity_WorldToObject, float4(exitD, 1)).xyz,
                                                lightIn, labD);
                        backD = lerp(backD, paperD, labD);
                        half3 below = LiquidRadiance(pSh - nW * 1e-4, rdIn, nW, dP, i.envA.z, backD, lightIn);
                        col = lerp(below, refl, saturate(F * _SurfaceGloss));
                    }

                    float foamW  = (_FoamWidth + _FoamWidthAgit * agit) * 2.0;

                    // The plane hit RUNS AWAY as the ray goes parallel to the
                    // surface - tP0 goes as 1/dn - so at grazing angles qS has
                    // enormous screen derivatives and anything keyed to it comes
                    // apart. An implicit-mip fetch there picks whatever the
                    // derivative asks for and flickers between mips as the camera
                    // moves, and a hard threshold on top of that is what turns the
                    // flicker into bright bands streaking to the vanishing point.
                    //
                    // Two halves of one fix. The fetch takes an EXPLICIT mip that
                    // coarsens as the angle grazes, so it settles on the field's
                    // average instead of chasing a derivative; and the threshold
                    // WIDENS toward a plain ramp over the same range, because a raft
                    // whose holes you cannot resolve should read as its average
                    // coverage, not as a stencil cut out of noise.
                    // x10, not x4. The mip and the threshold only have to give way
                    // where the 1/dn blow-up is actually severe, which is the last
                    // couple of degrees; at x4 the damping started at 14 degrees off
                    // the surface, which is most of the head seen from inside a
                    // bottle, and washed the curd flat in a way that visibly changed
                    // as the camera turned. An angle-dependent fix has to be narrower
                    // than the angles the thing is normally looked at from.
                    half  graze  = saturate(abs(dn) * 10.0);
                    // which CELL pops: read where a cell is one value, mip 4, so a
                    // draining raft loses whole cells rather than pin-holes
                    half  foamNz = tex2Dlod(_BubbleTex,
                                            float4(qS * _FoamTexScale * 0.24, 0,
                                                   lerp(6.0, 4.0, graze))).g;

                    // A raft does not thin evenly away to nothing, it RUPTURES.
                    // Draining opens holes where the film is thinnest, they grow
                    // into each other, what is left goes to islands, and the last of
                    // it is the ring against the glass where surface tension holds
                    // it. Scaling the whole cover by its height keeps a CONTINUOUS
                    // sheet all the way down to zero, which reads as a head going
                    // transparent rather than one breaking up.
                    //
                    // Worse, it barely faded at all: the local head comes out of
                    // FoamHeadUV as nominal * lumpiness, so head/nominal is roughly
                    // constant and headMix sat at 1 however little foam was left. A
                    // half-drunk bottle kept a full lid on it.
                    //
                    // Coverage is therefore a THRESHOLD on the curd field with the
                    // threshold rising as the head runs out, which gives holes that
                    // open and grow for free. Driven by headFull, the UNCLAMPED
                    // height: the rim taper drives head itself toward 0 at the edge
                    // of the disc, so rupturing on that would open the holes exactly
                    // where a real head survives longest.
                    half  drain  = 1.0 - saturate(headFull / max(_FoamBreak, 1e-5));
                    // the curd tap is already here for the ring; spread it over 0..1
                    // so the drain sweeps the whole field rather than a slice of it
                    half  nz01   = saturate((foamNz - 0.45) / 0.47);
                    half  soft   = lerp(1.0, _FoamBreakSoft, graze);
                    // + soft: a FULL head is fully intact everywhere, and the
                    // weakest cells go first only once drain has actually started;
                    // without it the bottom of the field sat half-open at drain 0
                    half  intact = smoothstep(drain - soft, drain + soft, nz01 + soft);
                    half  headMix = smoothstep(0, max(nominal * 0.5, 1e-5), head) * intact;

                    // the rim outlives the middle, but it does not outlive the head:
                    // left ungated the wall ring stands on a surface with no foam on
                    // it at all, which is a clean glass with a collar painted round it
                    half  ring   = (1 - smoothstep(0, max(foamW, 1e-4), wallDist))
                                 * (0.55 + 0.45 * foamNz)
                                 * (1.0 - smoothstep(0.72, 1.0, drain));
                    // one march for both: the head standing on the surface and the
                    // ring climbing the wall are the same curd, and shading them in
                    // two passes used to double the tint where they overlap
                    half  fMix   = saturate(max(headMix, ring));
                    if (fMix > 0.001)
                    {
                        float3 dOs = normalize(mul((float3x3)unity_WorldToObject, MarchDir(pS0, rd)));
                        // (mN is built before the branch: the fallback shades with it too)
                        // PURE PLANAR, with no handover to the wall's frame at all.
                        // Cylindrical is (arc length, height), and on a surface
                        // perpendicular to the axis the height is CONSTANT, so the
                        // whole disc collapses to a line in uv and the texture is
                        // extruded radially. It is degenerate there at any blend
                        // width, which is why narrowing the band only shrank the
                        // starburst to a fringe round the rim instead of curing it.
                        // Each surface therefore takes the unwrap that is isometric
                        // for IT: planar for the pour's top, cylindrical for the
                        // wall. The pattern changes direction where they meet, but
                        // they meet at a right angle, where real curd would break
                        // anyway, and the thing that must match across that edge is
                        // texel DENSITY, which now does exactly.
                        // the disc is the crown, the driest part of the head
                        half4  fv  = FoamVolume(pS0o, dOs, mN, lightIn, upS, 0.0,
                                                fromBelow ? _FoamWet : _FoamWet * 0.12,
                                                headFull / max(_FoamHeight, 1e-5));
                        col = lerp(col, fv.rgb + col * (1 - fv.a), fMix);
                    }

                    // the wall meniscus curls up into a near-vertical mirror, but
                    // only while there is a liquid surface there to curl
                    half men = 1 - smoothstep(0, max(_MeniscusWidth, 1e-5), wallDist);
                    col += men * men * _MeniscusGain * refl * (1 - headMix);

                    // The disc is an ANALYTIC surface competing for depth with a
                    // RASTERISED one: the body pass's near wall comes off the cavity
                    // mesh, this comes off VesselRadius' piecewise profile, and the
                    // two disagree by a fraction of a millimetre around the shoulder.
                    // Where the disc wins by that margin it paints a hairline of dry
                    // planar curd across the head along the far waterline, between
                    // two stretches the body pass shades wet and cylindrical. The
                    // head top is never the FIRST thing a ray meets inside the
                    // glass, so biasing the depth away from the eye can only ever
                    // give the body pass the tie, and 3% of the cavity is far more
                    // than the profiles disagree by and far less than the head is
                    // thick.
                    if (onTop)
                    {
                        float  zBias = (_BoundsY.y - _BoundsY.x) * i.envA.z * 0.03;
                        float4 cp = UnityWorldToClipPos(i.rayO + rd * min(tP + zBias, tFrag));
                        outDepth = cp.z / cp.w;
                    }
                }
                else if (i.wpH.w <= 0)
                {
                    // far wall under the liquid; almost always covered by the body pass
                    col = _ColorDeep.rgb * lightIn + GlowLight();
                }
                else
                {
                    // The head is a solid shell, so the far wall inside the band is
                    // foam too. Clipping it (the ray never crossed the liquid plane
                    // before hitting it, so it is not the disc) leaves a gap between
                    // the top and the glass right round the back of the vessel.
                    float3 qW    = FoamCoord(i.wpH.xyz);
                    float3 nW2   = FoamNrmOS(normalize(i.nrm));
                    // still frame and still height, same as the near wall, or the
                    // two disagree about the band top and it tears round the back
                    float  hStillW = i.still.x;
                    float  headW = FoamHead(qW, FoamUpStill(), agit, fizz);
                    float  topW  = FoamClingTop(qW, nW2, headW, agit) + i.still.y;
                    half   thickW;
                    half   residW = FoamResidue(qW, nW2, hStillW, i.anchor.w, topW, headW,
                                                thickW);
                    bool   residOnly = hStillW > topW;
                    bool   bareW     = residOnly && residW < 0.5;
                    // The back of the far label, on this wall: it is the exit of every
                    // ray crossing the air above the pour, and the glass cannot show it
                    // (see FarLabel). Bare glass above the band used to be clipped
                    // whole; now only where no paper is, so everywhere else the room
                    // stays the glass near pass's own grab.
                    half   labW;
                    half3  paperW = FarLabel(mul(unity_WorldToObject, float4(i.wpH.xyz, 1)).xyz,
                                             lightIn, labW);
                    if (bareW && labW < 0.02)
                    {
                        clip(-1);
                        col = 0;
                    }
                    else
                    {
                        // the room behind the far glass, whatever the band leaves uncovered
                        // (a still spirit has no band, and painting the wall above its line
                        // in _ColorDeep drew an opaque strip along the surface of a clear
                        // flask), with the paper over it; inside the head the shell of foam
                        // stands in front of both
                        half3 backW;
                        if (_SeeThrough > 0.5 && _VRChatMirrorMode == 0)
                        {
                            float2 suv = i.grabPos.xy / max(i.grabPos.w, 1e-4);
                            backW = UNITY_SAMPLE_SCREENSPACE_TEXTURE(_GrabTexture, suv).rgb;
                        }
                        else
                        {
                            backW = EnvCube(rd, _RefractMip);
                        }
                        backW = lerp(backW, paperW, labW);
                        half4 fv = half4(0, 0, 0, 0);
                        if (!bareW)
                        {
                            float3 dOs = normalize(mul((float3x3)unity_WorldToObject, MarchDir(i.wpH.xyz, rd)));
                            half wetW = residOnly ? _FoamWet
                                      : _FoamWet * (1.0 - saturate(i.wpH.w / max(headW, 1e-5)));
                            half thickBW = saturate((_FoamHeight + _FoamHeightAgit) / 0.0005);
                            if (hStillW < 0.0)
                            {
                                // same split as the near wall: floor ring, or the dip
                                // of a slosh wetted from the live line
                                half freshW = FoamFreshGate();
                                thickBW = lerp(saturate(headW / max(_FoamHeight, 1e-5)), thickBW, freshW);
                                wetW    = lerp(_FoamWet * 0.5, wetW, freshW);
                            }
                            half cylW2 = FoamCylFor(nW2);
                            fv = FoamVolume(qW, dOs, nW2, lightIn,
                                            FoamUpFor(cylW2, upS), cylW2,
                                            wetW, residOnly ? thickW : thickBW);
                        }
                        col = fv.rgb + backW * (1 - fv.a);
                    }
                }
            }

            col = Dither8(ApplyBloomClamp(col), i.pos.xy);
            half4 c = half4(col, 1);
            UNITY_APPLY_FOG(i.fogCoord, c);
            return c;
        }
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
