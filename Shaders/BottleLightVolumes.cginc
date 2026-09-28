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

// Optional VRC Light Volumes support (red.sim.lightvolumes) for the bottle shaders.
// The probe light of the foam and the ambient fill of the cap and the foil come from ONE function each; a
// material with "VRC Light Volumes" ticked (keyword _LIGHTVOLUMES_ON) samples the world's light volumes at the
// bottle's position instead of the renderer's single light probe (and falls back to the probes when the world
// has no volumes). Without the keyword the package include is never compiled, so projects without the package
// build unchanged. Tick the keyword only in projects that have the package installed.

#ifndef OTT_BOTTLE_LIGHT_VOLUMES_INCLUDED
#define OTT_BOTTLE_LIGHT_VOLUMES_INCLUDED

#include "UnityCG.cginc"

#if defined(_LIGHTVOLUMES_ON)
    #include "Packages/red.sim.lightvolumes/Shaders/LightVolumes.cginc"

    // diffuse probe light at a world position for a normal (L0 + L1), never negative
    half3 BottleProbeLight(float3 worldPos, float3 n)
    {
        float3 L0, L1r, L1g, L1b;
        LightVolumeSH(worldPos, L0, L1r, L1g, L1b);
        return max(LightVolumeEvaluate(n, L0, L1r, L1g, L1b), 0.0);
    }

    // the direction the light mostly comes from (zero length when the field carries no direction)
    float3 BottleProbeDirection(float3 worldPos)
    {
        float3 L0, L1r, L1g, L1b;
        LightVolumeSH(worldPos, L0, L1r, L1g, L1b);
        return L1r * 0.30 + L1g * 0.59 + L1b * 0.11;
    }
#else
    half3 BottleProbeLight(float3 worldPos, float3 n) { return max(ShadeSH9(float4(n, 1.0)), 0.0); }
    float3 BottleProbeDirection(float3 worldPos) { return unity_SHAr.xyz * 0.30 + unity_SHAg.xyz * 0.59 + unity_SHAb.xyz * 0.11; }
#endif

#endif
