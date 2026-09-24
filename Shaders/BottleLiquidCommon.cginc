// MIT License - Copyright (c) 2026 Cyrie. See Bottle Liquid PC.shader.
//
// Shared by "OTT Labs/Bottle Liquid PC" and "OTT Labs/Bottle Glass PC".
//
// The glass has to agree with the liquid about EXACTLY where the surface is, or
// the waterline it lights up sits a millimetre off the one the liquid draws and
// the pair reads as two objects. The slosh is also evaluated per frame from an
// epoch rather than stamped per tick, so the driver cannot hand the glass a plane
// without the glass juddering while the liquid stays smooth. So both shaders solve
// the same surface from the same state, out of this one file.
//
// Both materials therefore carry these properties, and BottleLiquidDriver copies
// the static ones from the liquid material onto the glass renderer at init so they
// cannot drift. A driverless shelf bottle has to have them matched by hand.

#ifndef OTT_BOTTLE_LIQUID_COMMON_INCLUDED
#define OTT_BOTTLE_LIQUID_COMMON_INCLUDED

UNITY_INSTANCING_BUFFER_START(Props)
    UNITY_DEFINE_INSTANCED_PROP(float,  _Fill)
    UNITY_DEFINE_INSTANCED_PROP(float,  _SloshEpoch)
    UNITY_DEFINE_INSTANCED_PROP(float4, _SloshState)
    UNITY_DEFINE_INSTANCED_PROP(float,  _AgitationAmp)
    UNITY_DEFINE_INSTANCED_PROP(float,  _AgitationEpoch)
    UNITY_DEFINE_INSTANCED_PROP(float,  _ImpulseAmp)
    UNITY_DEFINE_INSTANCED_PROP(float,  _ImpulseEpoch)
    UNITY_DEFINE_INSTANCED_PROP(float,  _ImpulsePhase)
    UNITY_DEFINE_INSTANCED_PROP(float,  _Opened)
    UNITY_DEFINE_INSTANCED_PROP(float4, _FoamUpPrev)
    UNITY_DEFINE_INSTANCED_PROP(float,  _FoamUpEpoch)
    UNITY_DEFINE_INSTANCED_PROP(float,  _FoamFillPrev)
    UNITY_DEFINE_INSTANCED_PROP(float,  _FoamFillEpoch)
UNITY_INSTANCING_BUFFER_END(Props)

float4 _BoundsY;
float _NeckStartY, _NeckY, _NeckRadius;
// The vessel PROFILE for a bottle that is not the two-segment longneck: a 512 x 1
// texture from BottleShapeGen. Over v = (y - base) / height, R is the cavity
// radius as a fraction of _BoundsY.z, B the cross-section's superellipse
// exponent / 16 (2 = round, 8 = a rounded square, and it may change with height,
// so a square body rounds off into its neck) and A its aspect, the z half width
// over the x one (1 round, 0.4 a flat flask). Over u = r / _BoundsY.z, G is the
// highest point at which the cavity is still that wide (VesselTopFor). _ProfileOn
// 0 keeps the analytic shoulder below, so the older bottles are untouched.
sampler2D _ProfileTex;
float4 _ProfileTex_TexelSize;
float _ProfileOn;
// The profile texture may be taller than its one profile row: rows 1 and up are the
// VOLUME table BottleShapeGen bakes with it (see PlaneOffsetFor). Row 0 is read at
// its own centre, so the two never bleed into each other.
#define PROFILE_ROW_V (0.5 * _ProfileTex_TexelSize.y)
float _SloshOmega, _SloshDamp, _MaxSlope;
float _AgitationDecay;
float _Carbonation, _FizzSettle, _OpenFizz;
float _FoamSettle, _FoamResidual;
float _FoamHeight, _FoamHeightAgit, _FoamMaxShare, _FoamLiquidShare, _FoamClingDrain, _FoamDissolve, _FoamClingLag;

// body radius below _NeckStartY, linear shoulder taper to _NeckRadius at
// _NeckY, straight neck above, so the surface disc cannot leak outside a
// bottle shoulder or neck
// The highest point at which the vessel is still at least this wide. The taper is
// linear, so it inverts exactly, and inverting it is the only way to clamp a column
// of foam honestly: a head standing at radius r cannot rise past the height where
// the glass has narrowed to r. Clamping to the cavity TOP instead, which is what
// this did, is right only for a column on the axis. Anything further out gets raised
// into the neck, lands outside it, fails the onTop test, and the crown shows a hole
// where the head should have closed over.
float VesselTopFor (float r)
{
    float R    = _BoundsY.z;
    float rTop = (_NeckRadius > 0) ? _NeckRadius : R;
    float yEnd = (_NeckY > _NeckStartY) ? _NeckY : _BoundsY.y;
    float t    = saturate((R - r) / max(R - rTop, 1e-5));
    float top  = (r <= rTop) ? _BoundsY.y : lerp(_NeckStartY, yEnd, t);   // narrower than the neck: no limit
    if (_ProfileOn > 0.5)
    {
        float u = saturate(r / max(_BoundsY.z, 1e-5));
        top = _BoundsY.x + tex2Dlod(_ProfileTex, float4(u, PROFILE_ROW_V, 0, 0)).g * (_BoundsY.y - _BoundsY.x);
    }
    return top;
}

// x: the cavity radius at height y (the superellipse's half width along x); y: the
// cross-section's exponent there, 2 for a round one; z: its aspect, the z half
// width over the x one, 1 for a round one
float3 VesselProfile (float y)
{
    float rTop = (_NeckRadius > 0) ? _NeckRadius : _BoundsY.z;
    float yEnd = (_NeckY > _NeckStartY) ? _NeckY : _BoundsY.y;
    float t    = saturate((y - _NeckStartY) / max(yEnd - _NeckStartY, 1e-4));
    float3 pr  = float3(lerp(_BoundsY.z, rTop, t), 2.0, 1.0);
    if (_ProfileOn > 0.5)
    {
        float v = saturate((y - _BoundsY.x) / max(_BoundsY.y - _BoundsY.x, 1e-4));
        float4 p = tex2Dlod(_ProfileTex, float4(v, PROFILE_ROW_V, 0, 0));
        pr = float3(p.r * _BoundsY.z, max(p.b * 16.0, 2.0), clamp(p.a, 0.05, 1.0));
    }
    return pr;
}

float VesselRadius (float y)
{
    return VesselProfile(y).x;
}

// How much further out than the x half width the wall sits in the direction of
// xz: 1 everywhere on a round section, up to 2^(1/n) at the corners of a square
// one, down to k on the flat face of a flask of aspect k. The section is the
// superellipse |x/R|^n + |z/(kR)|^n = 1.
float VesselShape (float2 xz, float n, float k)
{
    float2 a = abs(xz) / max(length(xz), 1e-6);
    float  s = pow(pow(a.x, n) + pow(a.y, n) / pow(k, n), -1.0 / n);
    return (n <= 2.001 && k >= 0.999) ? 1.0 : s;
}

// the wall's distance from the axis at p's height, in p's own direction
float VesselRadiusAt (float3 p)
{
    float3 pr = VesselProfile(p.y);
    return pr.x * VesselShape(p.xz, pr.y, pr.z);
}

// p's distance out as a fraction of the wall's: 1 is on the wall
float VesselRho (float3 p)
{
    return length(p.xz) / max(VesselRadiusAt(p), 1e-5);
}

// VesselTopFor at p: the radius it stands at, taken back to the round equivalent
float VesselTopForAt (float3 p)
{
    float3 pr = VesselProfile(p.y);
    return VesselTopFor(length(p.xz) / VesselShape(p.xz, pr.y, pr.z));
}

// exit distance (object units) of a ray fired from inside the cavity:
// side wall solved as a cylinder at the local radius, refined once at the
// chord midpoint so a shoulder taper does not over-run, plus the two caps
// The start point is NEVER outside the vessel. It is a fragment of the cavity mesh
// or a point already inside it, and where it lands a hair outside the analytic
// profile that is the mesh and the profile disagreeing by a fraction of a
// millimetre, not a ray that started in the room. Left as it was, that hair was
// enough: c came out positive, a ray refracted nearly tangent to the wall missed
// the cylinder, and t stayed at its miss value of ten kilometres. The grab then
// sampled where a point ten kilometres down the ray projects to, which for a
// near-horizontal ray is the HORIZON, so the rim of the crown wore a ring of
// horizon-coloured speckle at exactly the viewing angles where the refracted
// rays run along the wall. Clamping c to the wall (a point outside is treated as
// on it) means the quadratic always has a root: a tangent ray gets a chord of
// nothing, which is what a tangent ray through a wall has. And the miss value is
// a vessel diagonal, not a distance to the horizon.
float VesselExit (float3 ro, float3 rd)
{
    // The caps first: the floor and the mouth bound every ray.
    float tCap = 2.0 * (_BoundsY.y - _BoundsY.x) + 4.0 * _BoundsY.z;
    if (rd.y < -1e-6) tCap = min(tCap, (_BoundsY.x - ro.y) / rd.y);
    if (rd.y >  1e-6) tCap = min(tCap, (_BoundsY.y - ro.y) / rd.y);
    // The wall is BISECTED on the section's own implicit form, |x/R|^n + |z/(kR)|^n
    // = 1, read at the ray's height at every step, so a shoulder, a square body or a
    // flat flask all exit where their wall is. A cylinder of the local radius refined
    // once at the midpoint, which is what this was, ran a chord through a flask's
    // thin side out to twice its thickness, and the pour behind that chord was the
    // sky tinted to opacity. The section is taken 2% wide so a start point a hair
    // outside the profile (the mesh and the profile disagree by that much) still
    // counts as inside and gets its chord; a ray that never leaves the section exits
    // through a cap.
    float lo = 0.0, hi = tCap;
    [unroll]
    for (int it = 0; it < 10; it++)
    {
        float  tm = 0.5 * (lo + hi);
        float3 p  = ro + rd * tm;
        float3 pr = VesselProfile(p.y);
        float2 q  = abs(p.xz) / max(pr.x * 1.02, 1e-5);
        q.y /= max(pr.z, 0.05);
        float  F  = pow(q.x, pr.y) + pow(q.y, pr.y) - 1.0;
        if (F > 0.0) hi = tm; else lo = tm;
    }
    return max(0.5 * (lo + hi), 0.0);
}

float AgitationNow ()
{
    float aEp = UNITY_ACCESS_INSTANCED_PROP(Props, _AgitationEpoch);
    return (aEp >= 0 && _Time.y >= aEp)
        ? UNITY_ACCESS_INSTANCED_PROP(Props, _AgitationAmp) * exp(-_AgitationDecay * (_Time.y - aEp))
        : 0.0;
}

// Carbonation activity. A sealed bottle holds its CO2 in solution: it only
// fizzes where it has been disturbed and then settles back to still, which is
// the _FizzSettle envelope off the agitation epoch (slower than the slosh, so
// the bubbles outlast the wobble). An opened one outgasses steadily instead.
float Fizz ()
{
    float aEp = UNITY_ACCESS_INSTANCED_PROP(Props, _AgitationEpoch);
    float shaken = (aEp >= 0 && _Time.y >= aEp)
        ? UNITY_ACCESS_INSTANCED_PROP(Props, _AgitationAmp) * exp(-_FizzSettle * (_Time.y - aEp))
        : 0.0;
    float opened = UNITY_ACCESS_INSTANCED_PROP(Props, _Opened);
    return _Carbonation * saturate(max(shaken, opened * _OpenFizz));
}

// Support half-extent of the cavity along WORLD UP. Upright that is half the
// bottle's length; on its side it collapses to the radius. It is how deep the
// contents can possibly be, whatever the orientation.
float CavityExtentAlong (float3 upW)
{
    float3 axisCol = unity_ObjectToWorld._m01_m11_m21;
    float  scaleY  = length(axisCol);
    float  scaleXZ = length(unity_ObjectToWorld._m00_m10_m20);
    float  Hw  = 0.5 * (_BoundsY.y - _BoundsY.x) * scaleY;
    float  Rw  = _BoundsY.z * scaleXZ;
    float  tUp = abs(dot(axisCol, upW) / max(scaleY, 1e-6));
    return Hw * tUp + Rw * sqrt(saturate(1.0 - tUp * tUp));
}
float CavityExtent () { return CavityExtentAlong(float3(0, 1, 0)); }

// The fill plane's height over the cavity centre, along the up it is solved for,
// as a fraction of the support extent along that up: -1 is the cavity's lowest
// point, +1 its highest. cosTilt is the cavity axis against that up, signed, so
// -1 is a bottle standing on its head.
//
// The plane has to close the same VOLUME the upright bottle holds at this fill,
// whatever the tilt. Sizing it by the bounding cylinder's support extent, which
// is what this was, is exact for a cylinder and only for one: it takes the
// bottle's widest radius everywhere, so where the surface stands in a neck four
// times narrower than the body (the Turban, the Gourd, a longneck filled past its
// shoulder) a tilt swings the plane by a body radius and the liquid climbs the
// neck. Tilt the Turban 60 degrees and the level rose twenty millimetres up the
// axis; at 75 the neck read full. BottleShapeGen therefore integrates the real
// profile offline and bakes the answer into the rows above the profile row of
// _ProfileTex, over fill (u) and tilt (v, 0 to 180 degrees), normalised by the
// same extent the shader computes; a bottle without those rows (an old profile
// asset, or the shader's default texture) keeps the cylinder rule. Upright the
// two agree exactly, so nothing standing on a shelf moved.
float PlaneOffsetFor (float fill, float cosTilt)
{
    float2 size = _ProfileTex_TexelSize.zw;        // width, height in texels
    if (size.x < 256.0 || size.y < 2.5) return 2.0 * fill - 1.0;
    float t = acos(clamp(cosTilt, -1.0, 1.0)) / 3.14159265;
    float v = (1.5 + t * (size.y - 2.0)) * _ProfileTex_TexelSize.y;
    return 2.0 * tex2Dlod(_ProfileTex, float4(fill, v, 0, 0)).r - 1.0;
}

// Nominal head height, capped at a share of what is actually in the vessel.
// Foam floats on liquid, so a fixed head over a nearly empty bottle is all
// foam and no drink; capping by the contents keeps the ratio steady as a
// drinking script empties it, and at any normal fill the cap is slack and
// the head is simply _FoamHeight.
//
// The cap has to measure the liquid ALONG GRAVITY, not along the cavity's long
// axis. A bottle on its side has only its diameter of depth, roughly a quarter of
// its length, so a head sized for the upright column swallows the entire pour and
// the bottle turns into a tube of foam.
// Total foam allowance: this share of the depth of pour there actually is. Both
// the standing head and the soak below the waterline come out of it, so no amount
// of agitation can turn the bottle into a tube of foam.
// The fill the FOAM believes in. The head is budgeted by the contents, and with
// the budget on the real fill the last of the head was cut with the last of the
// beer: drink a bottle empty and the foam vanished in the same tick the pour did.
// Foam does not do that. It stays behind and subsides on its own time. So the
// foam's fill relaxes toward the real one over _FoamDissolve seconds, on the way
// DOWN only: the driver stamps the foam fill it last saw (_FoamFillPrev) and when
// (_FoamFillEpoch) whenever the real fill changes, and this closes the gap from
// there. Refilling (corking) jumps the real fill up and the foam fill goes with it,
// because the max never lets it sit below the contents.
float FoamFill ()
{
    float fill = UNITY_ACCESS_INSTANCED_PROP(Props, _Fill);
    float ep   = UNITY_ACCESS_INSTANCED_PROP(Props, _FoamFillEpoch);
    if (ep >= 0 && _Time.y >= ep)
    {
        float prev = UNITY_ACCESS_INSTANCED_PROP(Props, _FoamFillPrev);
        fill += max(prev - fill, 0.0) * exp(-(_Time.y - ep) / max(_FoamDissolve, 1e-3));
    }
    return fill;
}

float FoamBudget ()
{
    return FoamFill() * 2.0 * CavityExtent() * _FoamMaxShare;
}

// Two gates, because "is there foam" and "can foam form" part company the moment
// the bottle is empty. FoamFillGate follows the foam's own fill: what is still
// there (the residue, the puddle a drained bottle keeps) fades out with it over
// the last few percent, on the dissolve time. FoamFreshGate follows the REAL fill:
// the cling above the line, the slosh envelope the band rides and the agitated
// head are foam being MADE, and an empty bottle makes none however it is shaken.
// Before these, a shaken empty bottle grew flecks of foam out of its floor.
float FoamFillGate ()
{
    return smoothstep(0.0, 0.04, FoamFill());
}
float FoamFreshGate ()
{
    return smoothstep(0.0, 0.04, UNITY_ACCESS_INSTANCED_PROP(Props, _Fill));
}

// Foam is a fixed VOLUME floating on the surface, so its thickness is that volume
// over the surface area it has to cover. Tip the vessel and the surface stretches
// from a small circle into a long ellipse, so the same foam spreads thinner: a head
// that stands tall upright is a film when the bottle is on its side.
//
// A horizontal plane cutting a cylinder whose axis leans by theta has area
// pi*R^2 / cos(theta), so thickness scales with cos(theta), which is exactly the
// axis's alignment with world up. The floor is the flat case, where the cut stops
// growing because it is bounded by the cylinder's LENGTH rather than by the lean.
float FoamTiltScale ()
{
    float3 axisCol = unity_ObjectToWorld._m01_m11_m21;
    float  scaleY  = length(axisCol);
    float  scaleXZ = length(unity_ObjectToWorld._m00_m10_m20);
    float  tUp = abs(axisCol.y / max(scaleY, 1e-6));
    float  R = _BoundsY.z * scaleXZ;
    float  H = (_BoundsY.y - _BoundsY.x) * scaleY;
    return max(tUp, 3.14159265 * R / max(2.0 * H, 1e-4));
}

// How much of the head is still standing. A head is not a constant: it is what
// survives of the last pour or shake, and it drains and bursts away over a minute
// or two until the bare liquid surface is showing again. Closed form off the same
// epoch the agitation already uses, so it costs no state, needs nothing synced, and
// every client agrees on it without being told.
//
// _FoamSettle is the rate in 1/s; 0 means a head that never clears, which is the
// old behaviour and still what a piece of scene dressing usually wants.
// _FoamResidual is the fraction that never goes, the skim and the ring round the
// wall, because a glass that has held beer does not come back to perfectly clear.
//
// An UNSTAMPED bottle reads as fully headed rather than fully settled. A bottle
// that has never been touched has no epoch to decay from, and answering zero there
// would strip the head off every bottle in the scene the moment this shipped.
float FoamLife ()
{
    if (_FoamSettle <= 0.0) return 1.0;
    float ep = UNITY_ACCESS_INSTANCED_PROP(Props, _AgitationEpoch);
    if (ep < 0.0 || _Time.y < ep) return 1.0;
    return _FoamResidual + (1.0 - _FoamResidual) * exp(-_FoamSettle * (_Time.y - ep));
}

float FoamNominal (float agit, float fizz)
{
    // the agitation term is the fresh head a shake throws up, so it rides on top of
    // whatever is left of the standing one rather than decaying with it; and it is
    // fresh foam, so an empty bottle throws up none (the standing term is what a
    // drained bottle keeps, and the budget on the foam fill lets it subside)
    return min((_FoamHeight * FoamLife()
                + _FoamHeightAgit * max(agit, fizz) * FoamFreshGate())
               * FoamTiltScale(), FoamBudget());
}

struct BottleSurface
{
    float4 plane;    // xyz world normal of the liquid surface, w plane offset
    float  agit;     // agitation envelope
    float  fizz;     // carbonation activity
    float  scaleXZ;  // object to world scale (uniform scale contract)
    float  ext;      // support half-extent of the cavity along world up
    float3 centre;   // cavity centre in world space
    float4 planeRef; // the line the foam last stood on: the settled plane at the last rest
    float4 planeStill; // the fill plane with no slosh on it (world up, w = its height)
    float4 sloshEnv;   // slosh ENVELOPE coefficients: xy cosine, zw sine, both pre-decayed
};

BottleSurface BottleSolveSurface ()
{
    BottleSurface o;

    // slosh slopes: closed-form underdamped oscillator from stamped state
    float2 s = 0;
    float4 se = 0;
    float  ep  = UNITY_ACCESS_INSTANCED_PROP(Props, _SloshEpoch);
    float4 st  = UNITY_ACCESS_INSTANCED_PROP(Props, _SloshState);
    float  tau = _Time.y - ep;
    if (ep >= 0 && tau >= 0)
    {
        float E = exp(-_SloshDamp * tau);
        float S, C;
        sincos(_SloshOmega * tau, S, C);
        float2 B = (st.zw + _SloshDamp * st.xy) / _SloshOmega;
        s = E * (st.xy * C + B * S);
        // The same oscillator's ENVELOPE. The plane's height at a horizontal
        // offset d from the axis swings as E * (dot(st.xy, d) * C + dot(B, d) * S),
        // whose amplitude is E * sqrt(dot(st.xy, d)^2 + dot(B, d)^2): the high-water
        // mark of the slosh at that point, decaying with it and never below it.
        // The foam top rides this, not the plane itself; see BottleSurface.
        se = float4(E * st.xy, E * B);
    }
    float sMag2 = dot(s, s);
    if (sMag2 > _MaxSlope * _MaxSlope) s *= _MaxSlope * rsqrt(sMag2);
    float3 nW = normalize(float3(-s.x, 1.0, -s.y));

    o.agit = AgitationNow();
    o.fizz = Fizz();

    // fill plane: support extent of the cavity cylinder along world up,
    // anchored on the cavity axis (volume-conserving to first order,
    // correct through inversion), evaluated fresh every frame
    float  scaleXZ = length(unity_ObjectToWorld._m00_m10_m20);
    float3 cW  = mul(unity_ObjectToWorld, float4(0, 0.5 * (_BoundsY.x + _BoundsY.y), 0, 1)).xyz;
    float  ext = CavityExtent();
    float  fill = UNITY_ACCESS_INSTANCED_PROP(Props, _Fill);
    // The head is part of the contents, not a slab stacked on top of them:
    // fill 1 is full to the brim INCLUDING foam, so the liquid line drops as
    // the head rises instead of the head pushing the total past the fill line.
    //
    // But it drops by the LIQUID in the head, not by the head. Foam is mostly
    // gas - a head is around nine parts air to one part beer - so a 4 cm head
    // took roughly 4 mm of pour out of the pool to make, not 4 cm. Dropping the
    // plane by the full height sank the beer line by the whole head every time
    // a bottle was shaken and stood the foam in the gap, which reads as the
    // foam getting DEEPER into the liquid rather than as a head forming on top
    // of it. Look at any poured glass: the beer line stays where it is and the
    // head sits above it. _FoamLiquidShare is that liquid fraction.
    float  headNom = FoamNominal(o.agit, o.fizz);
    float  margin = 0.02 * ext + 0.001;
    // the cavity axis against world up, signed: the tilt the volume table is read at
    float  scaleY = length(unity_ObjectToWorld._m01_m11_m21);
    float  cosUp  = unity_ObjectToWorld._m11 / max(scaleY, 1e-6);
    float  yPlane = clamp(cW.y + PlaneOffsetFor(fill, cosUp) * ext - headNom * _FoamLiquidShare,
                          cW.y - ext + margin, cW.y + ext - margin);
    // The foam's own line. It is the liquid line as long as there is liquid, and
    // it stays on the floor while there is foam and none: the empty target below
    // parks the LIQUID plane out of the cavity so the pour is gone, but the foam a
    // drained bottle keeps sits on the bottom of it and subsides there. Once that
    // foam is gone too (the foam's own fill, which lingers on the dissolve time)
    // the foam line parks as well, below. Left on the floor for good, it cut a
    // sliver off the bottom of the cavity that the far wall painted in the pour's
    // deep colour: a shaken empty bottle showed a little beer rolling about its
    // lowest corner.
    float  yFoam  = yPlane;
    float  ff     = FoamFill();
    if (ff < 0.02)    yFoam  = lerp(cW.y - ext * 1.5, yFoam, ff * 50.0);
    // The plane is anchored on the cavity AXIS and TILTED, so its height away from
    // the axis swings by the slope times the distance out. Upright that distance is
    // one radius and the swing is nothing, but laying the bottle down puts the neck
    // most of a bottle-length from the centre, while `ext` collapses to the radius:
    // the empty target then sits one and a half RADII below the centre and a shake
    // swings the plane tens of millimetres above it, so an empty bottle shows a pool
    // of beer up in the neck every time it is shaken. Clear the empty and full
    // targets by the swing as well as by the extent.
    float  aUp    = abs(cosUp);
    float  reach  = 0.5 * (_BoundsY.y - _BoundsY.x) * scaleY
                    * sqrt(saturate(1.0 - aUp * aUp)) + _BoundsY.z * scaleXZ;
    float  swing  = length(s) * reach;
    // blend past the margin clamp near empty/full so draining never stalls and then pops
    if (fill < 0.02)  yPlane = lerp(cW.y - ext * 1.5 - swing, yPlane, fill * 50.0);
    if (fill > 0.98)  yPlane = lerp(yPlane, cW.y + ext * 1.5 + swing, (fill - 0.98) * 50.0);

    o.plane   = float4(nW, dot(nW, float3(cW.x, yPlane, cW.z)));
    // the same fill plane with the slosh taken off: what the wobble is a wobble OF
    // (and, empty, the floor the leftover foam sits on rather than the parked plane)
    o.planeStill = float4(0, 1, 0, yFoam);
    o.sloshEnv   = se;

    // The line the foam was left on. It LAGS the real one: the driver keeps an
    // object-space up that relaxes toward the bottle's current up over
    // _FoamClingLag and stamps it (_FoamUpPrev) with the moment (_FoamUpEpoch)
    // on every move, and this closes the same gap while the bottle rests. The
    // same fill plane solved along that lagged up, with no slosh on it, is where
    // the head stood a moment ago, and the residue on the glass is keyed to it.
    // A FIXED rest line, which is what this was first, kept the residue on every
    // wall the pour had ever left for as long as the bottle was in a hand, and a
    // lace the liquid had since washed over came back when the liquid receded.
    // Object space, because "where on the glass" is the whole point.
    float3 upRefW = float3(0, 1, 0);
    float  fEp = UNITY_ACCESS_INSTANCED_PROP(Props, _FoamUpEpoch);
    if (fEp >= 0)
    {
        float3 upNowOs = normalize(mul(float3(0, 1, 0), (float3x3)unity_ObjectToWorld));
        float3 upPrvOs = UNITY_ACCESS_INSTANCED_PROP(Props, _FoamUpPrev).xyz;
        if (dot(upPrvOs, upPrvOs) < 1e-6) upPrvOs = upNowOs;
        float  k = 1.0 - exp(-max(_Time.y - fEp, 0.0) / max(_FoamClingLag, 1e-3));
        float3 upLagOs = normalize(lerp(normalize(upPrvOs), upNowOs, k));
        upRefW = normalize(mul((float3x3)unity_ObjectToWorld, upLagOs));
    }
    float extR = CavityExtentAlong(upRefW);
    float marR = 0.02 * extR + 0.001;
    float cosR = dot(unity_ObjectToWorld._m01_m11_m21 / max(scaleY, 1e-6), upRefW);
    float offR = clamp(PlaneOffsetFor(fill, cosR) * extR - headNom * _FoamLiquidShare,
                       -extR + marR, extR - marR);
    o.planeRef = float4(upRefW, dot(upRefW, cW + upRefW * offR));

    o.scaleXZ = scaleXZ;
    o.ext     = ext;
    o.centre  = cW;
    return o;
}

#endif
