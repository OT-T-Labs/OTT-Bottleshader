# OTT Labs Liquids - Half-Life:Alyx style bottle liquid (PC only)

A sloshing liquid-in-container system in the Half-Life:Alyx lineage: plane-clipped
liquid volume, analytically flat surface disc, damped-spring wobble, agitation-driven
foam and bubbles. Built for VRChat worlds on the built-in RP, Worlds SDK 3.10.4,
PC only (D3D11).

## Parts

| File | Purpose |
|---|---|
| `Shaders/Bottle Liquid PC.shader` | The liquid: two cutout-queue passes (body + surface disc), all motion evaluated in-shader from epoch-stamped params |
| `Audio/Bottle Drink Loop.wav` | Seamless glug loop played while pouring (CC0, see `Audio/LICENSES.md`) |
| `Shaders/Bottle Glass PC.shader` | Companion vessel: fresnel glass with its own unnamed GrabPass refraction (one frame copy per bottle and camera), cubemap fallback in mirrors, plus cylindrically projected label / seam / grime maps |
| `Shaders/Bottle Liquid PC Shelf.shader`, `Shaders/Bottle Glass PC Shelf.shader` | The same two shaders WITHOUT their GrabPass (cubemap refraction only, the path the originals take in mirrors), for bottles that only stand in the background: see Shelf variant below |
| `Shaders/BottleLiquidPC.cginc`, `Shaders/BottleGlassPC.cginc` | The bodies of the two shaders; each `.shader` file is Properties + SubShader + `#define BOTTLE_GRAB 1` (original) or `0` (Shelf) + the include |
| `Shaders/BottleLiquidCommon.cginc` | The surface solve, carbonation and head height, shared by both shaders so they cannot disagree about the waterline |
| `Shaders/BottleLightVolumes.cginc` | Optional VRC Light Volumes lighting (material toggle `_LightVolumes`, keyword `_LIGHTVOLUMES_ON`): the Light Volumes include is compiled only behind that keyword (see VRC Light Volumes below) |
| `Textures/` | The label, normal, wear, foil, bubble and profile maps the shaders read: every bottle's clean and damaged generic label with the normal map that carries its paper edge, the plain and the moulded-pattern normals for the unlabeled ones |
| `Udon/BottleLiquidDriver.cs` | UdonSharp driver: ~12 Hz delayed loop (idle ticks early-out after a cheap moved-check) that samples the transform and stamps oscillator state, plus the fill / opened API for drinking scripts; no Update(). Optional `farRenderers` hand a far LOD the same surface state (see Far LOD below) |
| `Udon/BottleLiquidSync.cs` | The manually synced fill / opened state on a child object, so late joiners land on the current pour (see Setup) |
| `Udon/OttLabs.BottleShader.Udon.asmdef` | The drivers' own assembly, with its UdonSharp assembly asset next to it (since 1.6.1). Unity compiles no loose scripts inside `Packages/`, so without it a VPM install showed every driver as a missing script; constrained to `UDONSHARP` like the scripts themselves |
| `Editor/BottleProfileFromMesh.cs`, `Editor/BottleProfileBake.cs` | `OTT Labs > Bottle Shader > Profile from Mesh` (since 2.0): bakes the profile texture and the fill plane's volume table from the cavity mesh of a bottle of your own, sets both materials up for it and checks the meshes (see Your own bottle). The bake is the one `BottleShapeGen` uses for the package's shapes; editor-only assembly `OttLabs.BottleShader.Editor` |
| `Avatar/` | The same bottles as VRCFury avatar props: prefabs, avatar materials, and the pop, shake and drink animations. Needs VRCFury; see `Avatar/README.md` and Avatars below |
| `Prefabs/*.prefab` | Twenty-four bottles, each unlabeled, with its generic label and with that label damaged, plus a `Low` variant of every lathed one: drop one into a world and it works (see Prefabs) |
| `Textures/Bottle Label Template.psd` | The empty label, layered, for a label of your own: paint, drop it in, assign (see Your own label) |
| `Brands/` | The island's own bottles as 1.7.0 shipped them (Textures, Materials, Prefabs, Avatar), GUIDs unchanged, for the worlds and avatars built on them (since 2.0.1; see What is not in the package) |

### Shelf variant (no GrabPass)

Every bottle of the original pair costs two full-frame copies per camera: the liquid's GrabPass at 2501 and the
glass's at 3010, both UNNAMED on purpose (a named grab is copied once per frame by the first object and reused by every
other camera in that frame, so mirrors and the editor's scene + game views would sample a copy taken for another view).
That is the right trade for a bottle in the hand and the wrong one for a bar: thirty bottles on a shelf are sixty HDR
frame copies per eye (measured in the Cyrus Apartment world: 6.3 of 8.9 ms in the bar view on an RTX 5090, 2.1 ms
with the grabs gone).

`OTT Labs/Bottle Liquid PC Shelf` and `OTT Labs/Bottle Glass PC Shelf` are the same shaders compiled with
`BOTTLE_GRAB 0`: no GrabPass, no screen read, what is behind the pour and the wall comes from the cubemap refraction ray
(exactly what the originals show in mirrors). Same properties (minus See Through / Screen Refraction), same textures,
meshes and driver, so switching is a material shader swap: duplicate the bottle's two materials, set the Shelf shaders
on the copies, assign them to the bottles that only stand around. Keep the originals on the bottles people pick up and
drink from.

The cubemap path is a FAKE GRAB when `_EnvProbe` is on: `EnvCubeAt` samples the reflection probe the bottle is lit by
where the refracted ray leaves the probe's box (Unity box projection, `unity_SpecCube0_BoxMin/Max/ProbePosition`), so
what shows through the pour is the wall, shelf or lamp that really stands behind the bottle, not a blurred average of
the room. For that the world needs a box-projected probe around the shelf (a 512 cube looks sharp through a bottle in
the hand) and `_RefractMip` near 0.5 on the Shelf materials (the default 3 is the soft cube look of the original). What
it cannot show: things that are not in the probe (avatars, the other bottles, anything that moves).

### VRC Light Volumes (optional)

Tick **VRC Light Volumes** (`_LightVolumes`, keyword `_LIGHTVOLUMES_ON`, since 1.7.0) on a bottle's liquid and glass
materials, the Shelf ones included, and the foam's probe light, the direction its key light comes from and the glass's
cap / foil / label ambient come from the world's VRC Light Volumes at the bottle's position instead of its light probes:
a bottle on a bar lit by baked volumes then sits in the same light as the counter under it. `BottleLightVolumes.cginc`
includes the Light Volumes package (`red.sim.lightvolumes`) only behind that keyword, so a project without it builds
unchanged; leave the toggle off there.

### Far LOD (a stand-in under a LODGroup)

The Shelf variant takes the screen copies away, but a bottle on the full shaders still draws five passes (the liquid's
body and surface disc, the glass's three), each with some two hundred material properties, through two property
blocks. That is the right cost for a bottle in front of you and the wrong one for a bottle forty pixels tall across the
room (measured in the Cyrus Apartment world for its three counter bottles: 0.19 ms of main thread, 0.155 ms of render
thread and 0.12 ms of GPU per frame, all of it gone with a stand-in in their place).

`BottleLiquidDriver.farRenderers` (since 1.7.0) lets a cheap stand-in take over at a distance without leaving the bottle
behind: put a LODGroup on the bottle root with the liquid and glass renderers in LOD 0 and the stand-in in LOD 1, and
list the stand-in's renderer in `farRenderers`. The driver stamps it with the same property block it stamps the glass
with, which carries the per-bottle state (`_Fill`, `_Opened`, `_CapOff`, the slosh, agitation and foam epochs) AND the
liquid material's surface constants (`_BoundsY`, the neck, `_ProfileOn` / `_ProfileTex`, the slosh, fizz and foam
constants). A stand-in shader that includes `Shaders/BottleLiquidCommon.cginc` and calls `BottleSolveSurface()` in its
vertex stage therefore gets the very liquid plane the two full shaders solve: the level, a slosh in progress, a drained
bottle and an opened cap all match across the switch. Two conditions:

- the stand-in renders in the LIQUID's space (same transform as the liquid renderer, uniform scale), because the surface
  constants are object space;
- its own material carries the same surface constants (copy them from the liquid material), for the editor and for the
  frames before the driver's first stamp.

The package ships no stand-in shader: what a bottle should look like from across a room depends on the room. The Cyrus
Apartment bakes its counter bottles into the atlas of its bar props (one low-poly shell per bottle, the label and pour
colours baked, the fill line cut per pixel against the solved plane) and fits each bottle's far material against
same-frame renders of the full shaders over the scene and over flat black and grey cards, so transmission and the
pour's own light are matched apart. Unity's LOD heights are screen fractions before `QualitySettings.lodBias`: in VR
(about 100 degrees of vertical field) a 0.24 m bottle at a 4 % switch with a bias of 2 changes over at about 5 m.

### What is not in the package

The tools that BUILD the bottles, and the rigs that test them, are development
tooling rather than something a consumer needs, so they live in the world project
(`Assets/OTT Labs/Liquids Tools/` in Cyrus_Construct) and not here:

| Moved | Was | Purpose |
|---|---|---|
| `Liquids Tools/Editor/BottleShapeGen.cs` | `Editor/` | Lathes whole bottles from a radius profile: glass with a cork stopper, cavity, and the profile texture the shaders read, with the fill plane's volume table above it (see Bottle shapes, and "The level climbed the neck"); `Rebake Bottle Profiles` rewrites the textures alone, the longneck's included |
| `Liquids Tools/Udon/BottleSpinRig.cs`, `Liquids Tools/Testing/Bottle Spin Rig.prefab` | new in 2.0 | Turns every bottle through a full revolution in play mode (three rows of eight, kinematic, each about its own middle) for watching the level hold through every tilt. It rests inactive and untagged, since the SDK strips EditorOnly objects when play starts: switch it on inside play mode (`OTT Labs > Liquids > Spin Rig On`, or the Hierarchy checkbox) and off before an upload |
| `Liquids Tools/Editor/BottleCapGen.cs` | `Editor/` | Welds the crown cap onto the glass mesh, and fits the liquid cavity to the glass (`SetLiquidRadius`) |
| `Liquids Tools/Udon/BottleFoamRig.cs` | `Udon/` | Drives the foam rig's stations in play mode (`Bottle Foam Rig`, EditorOnly) |
| `Liquids Tools/Testing/` | `Testing/` | The static test rig, the eight driven `Rig/*.prefab` variants, the `TEST *` materials and `No Label.png` |
| `Liquids Tools/Generators/BottleTextureGen.py` | `Textures/` | Renders the labels, their normal maps, the moulded-pattern normals, the foil and wear maps, and the PSD template (2.0: the generic set and the island's brands from one file) |
| `Liquids Tools/Generators/BottleSetGen.py` | new in 2.0 | Derives the package's whole bottle set from its masters: the unlabeled and damaged twins of every material and prefab, the `Low` variants, and the avatar props (see Prefabs) |
| `Liquids Tools/Generators/gen_bottle_avatar.py` | `Avatar/Tools/` | The VRCFury avatar props, one per world prefab, with their `Low` variants (see `Avatar/README.md`) |
| `Liquids Tools/Generators/LiquidBubblesGen.py`, `BottleAudioGen.py` | `Textures/`, `Audio/` | The bubble maps and the glug loop, from their CC0 sources |
| `Liquids Tools/Generators/Fonts/` | `Textures/Fonts/` | The three IBM Plex Serif faces the labels are set in (OFL); the labels ship rasterised, no font file does |

The meshes, prefabs and textures those tools produced DO ship: the package carries
the results, not the machinery. The Python side needs Pillow and numpy and nothing
else; every generator writes into the package by a path relative to its own.

The island's own bottles left the package in 2.0.0 and are back in 2.0.1, under
`Brands/`: the Moonwater, Whalegate, Salt House, Wallfoot, Moonhorn, Moonwell and
Otter labels and glass normals, the materials that carry them and the world and avatar
prefabs built on them, with the GUIDs they had in 1.7.0. The worlds built on them
reference those assets directly (the Cyrus Apartment's bar materials print its labels
on its own shelf bottles, its Quest tier does the same, and avatars carry the brand
props), so an update must not take them away. They are 1.7.0's files but
for one change, the one the generic longnecks got in 2.0.0: every longneck material
references `Profile Longneck` for the fill plane's volume table. The generic set
described under Prefabs is what a new bottle starts from. The sections below are a
development log and still refer to the brand bottles and to the moved files by their
original names and paths.


## How it works

- The liquid surface is the world-space plane whose XZ slope follows a two-axis
  underdamped harmonic oscillator. The driver stamps state (slope + slope velocity)
  and an epoch at ~12 Hz only while the bottle moves; the shader advances the
  oscillator in closed form from `_Time.y` every frame, so motion is continuous
  and pop-free regardless of the stamp cadence. Restamps re-supply the analytically
  advanced current state, so they are position-continuous by construction; only
  velocity jumps, which is physically what an impulse is.
- Fill level is computed per frame in the vertex shader from `unity_ObjectToWorld`,
  with no script involvement: `_Fill` is a height fraction of the cavity UPRIGHT, and
  at any other tilt the plane is the world-horizontal one that closes the same
  volume, read from a table `BottleShapeGen` bakes from the real profile into the
  rows above the profile row of `_ProfileTex` (fill along u, tilt from upright to
  inverted along v; see "The level climbed the neck" below). A table baked as a
  VOLUME table (Profile from Mesh, see Your own bottle) makes `_Fill` the share of
  the volume instead, upright included; the shaders read both alike. Before 2.0 the plane
  was sized by the support extent of the cavity's bounding cylinder, which is exact
  for a cylinder and swung the level up any neck narrower than the body; a bottle
  without the table (an old profile asset) still gets that rule.
- The EMPTY and FULL targets have to clear the cavity by the slosh SWING, not just
  by the extent. The plane is anchored on the cavity axis and tilted, so its height
  away from the axis swings by the slope times the distance out. Upright that
  distance is one radius and the swing is nothing. Lay the bottle down and it is
  most of a bottle-length, while the extent along world up collapses to the radius -
  so an empty target parked one and a half RADII below the centre is swung metres
  clear of that at the ends, and an empty bottle shows a pool of beer up in the neck
  every time it is shaken. The targets therefore subtract `|s| * reach`, where reach
  is the cavity's own horizontal half-extent (`Hw * sin(lean) + Rw`), which puts the
  plane's HIGHEST point over the cavity half an extent below the cavity's lowest
  whatever the slope does. Symptom to recognise: contents in a bottle the fill says
  is empty, at one END of it, only while it is moving and only while it is not
  upright.
- Pass "Body" (Cull Back, ZWrite On, Blend Off, queue 2490) draws the liquid seen
  through the side wall, clipped at the plane: volumetric transport (below),
  cubemap fake refraction behind the pour, fresnel reflection, agitation-faded
  world-mapped rising bubbles, meniscus and the head at the waterline.
- The head is part of the contents, not a slab stacked on top of them. `_Fill` 1 is
  full to the brim INCLUDING foam, so the liquid plane drops by the head rather than
  the head pushing the total past the fill line, and the height is capped at
  `_FoamMaxShare` of what is actually in the vessel. Without that cap a fixed head
  over a nearly empty bottle is all foam and no drink, which is what a drinking
  script walks straight into as it drains one. At any normal fill the cap is slack
  and the head is simply `_FoamHeight`. The vertex shader needs the agitation
  envelope BEFORE the fill plane for this, so that block sits above it.
- The foam head is a layer with real thickness, not an edge band. `FoamHead` gives
  its height above the plane (uneven, so the top does not read as a machined
  cylinder); the body pass clips against THAT rather than against the plane, so the
  head stands above the waterline on the wall, and the surface pass raises its disc
  by the same height, so what you see on top is the top of the head. That raise is
  shading only: the disc's **validity** is still decided on the liquid plane, which
  is a clean ray-plane hit covering the whole cross-section. Re-testing the raised
  hit against the wall radius and the cavity top instead fails wherever the noise
  pushes it past either, and punches see-through holes through the middle of the
  head. Anything painted foam takes `FoamTint` too, ring included, or the perimeter
  draws a dark rim around a bright head.
- Head thickness scales with TILT, because foam is a fixed volume floating on the
  surface and its thickness is that volume over the area it has to cover. Tip the
  vessel and the surface stretches from a small circle into a long ellipse, so the
  same foam spreads thinner: a head that stands tall upright is a film on its side.
  A horizontal plane cutting a cylinder leaning by theta has area `pi*R^2/cos(theta)`,
  so thickness scales with `cos(theta)`, which is exactly the axis's alignment with
  world up. The floor is the flat case, where the cut stops growing because it is
  bounded by the cylinder's LENGTH rather than by the lean. `_FoamHeight` is
  therefore the height UPRIGHT, not in all orientations.
- `_FoamMaxShare` is a budget for TOTAL foam, and it measures the pour ALONG
  GRAVITY (`CavityExtent`), not along the cavity's long axis. A bottle on its side
  has only its diameter of depth, roughly a quarter of its length, so a head and a
  soak sized for the upright column swallow the entire pour and the bottle reads as
  a tube of foam with a line of beer under it. The standing head takes what it needs
  of the budget and the soak takes the remainder, so no amount of agitation can
  spend more than the share.
- The head is a closed shell, and all three of its faces have to be drawn or it
  reads as a floating lid. The near wall comes from the body pass; the top disc and
  the FAR wall both come from the surface pass, and the far wall is not the disc
  (the ray never crossed the liquid plane before hitting it), so it needs its own
  branch. Clipping it instead leaves a gap between the top and the glass right round
  the back. The disc also keeps the radius it was tested at down on the liquid plane,
  so where the vessel narrows above that the top is brought down to meet the wall;
  without it the disc keeps the wider radius and pokes out through the glass. A
  straight wall has `rTop == rHere` and keeps its full head.
- The raised hit must land INSIDE the cavity, and the radius test alone does not
  ensure that. `VesselRadius` clamps its argument, so it hands back a legal radius
  for any height at all, and a point that has run far in front of the bottle still
  passes a radius-only test whenever the ray lies near the bottle's axis. `SV_Depth`
  is then written in FRONT of the glass, the glass fails ZTest and is thrown away,
  and the foam draws straight over the label. `onTop` therefore tests the Y bounds
  and `0 < tP <= tFrag` as well. Symptom to recognise: a white band across an
  OPAQUE label. If the label's alpha is 1 there, nothing is showing through it and
  the glass is not being drawn at all, so look at what wrote depth in front of it
  rather than at the glass shader.
- `onTop` is a guard on the depth WRITE, not on whether the pixel is the head. It
  fails wherever the lift walks the hit past the wall, and the lift walks SIDEWAYS
  as well as up, because it runs along the view ray: the hit drifts by `rd.xz` times
  the lift. Two attempts to stop it failing at all - clamping `head` against the
  neck taper (`VesselTopFor`), then bounding the lift by `VesselExit` - both left
  the holes, because `VesselExit` approximates the taper while `onTop` tests it
  exactly, so near the neck the two never agree. The hole is closed on the other
  side instead: there is ONE crown path, shaded from the flat waterline hit, and
  `onTop` gates nothing but the `SV_Depth` write (the transport is run from the
  raised hit only where it is valid, `pSh`). It used to be a separate `else if
  (disc)` fallback that shaded "the same", and it did not: it had no raft mask, so
  a wine's rafts went to an unbroken lid the moment the eye came within a hand's
  width of its 11 mm neck disc, where a grazing view throws the raised hit out of
  the vessel for most of the disc. Symptoms to recognise: a crescent-shaped patch
  of liquid colour in the middle of an otherwise unbroken head, moving as the camera
  moves (the old wall-shaded fallback), or a head that closes over its pour as you
  lean in (a fallback without the mask). Colour the branch to confirm which one
  paints it before touching the geometry.
- **Do not clamp the raise.** `tP = tP0 + head/dn` runs away as the ray goes
  parallel to the surface - 20x the head at the floor on `dn`, the whole length of
  the bottle - and clamping it to something the cavity can hold looks like the
  obvious guard against a nonsense `SV_Depth`. It is the opposite: a clamped shift
  lands somewhere the head top is not, that somewhere is IN FRONT of the near wall,
  the disc wins the depth test against the body pass, and the liquid surface paints
  a bright ribbon of foam straight across the middle of the head, sticking out past
  it at both ends. Two clamps did this - `clamp(head/dn, -cavityHeight, ...)` and a
  `tP0 * 0.5` floor - and a third that looked principled (floor `tP` at the cavity
  ENTRY, solved backwards with `VesselExit`) only moved it, because that solve is
  degenerate from a point sitting exactly on the wall and hands back a chord far
  longer than the real one. A grazing ray cannot see the top of the head through the
  SIDE of the glass at all, and the honest shift says so by landing outside the
  vessel, where `onTop` rejects it and the fragment's own depth is kept.
- The disc's `SV_Depth` is BIASED away from the eye by 3% of the cavity. It is an
  analytic surface competing for depth with a rasterised one - the body pass's near
  wall comes off the cavity mesh, the disc comes off `VesselRadius`' piecewise
  profile - and the two disagree by a fraction of a millimetre around the shoulder.
  The head top is never the FIRST thing a ray meets inside the glass, so a bias away
  from the eye can only ever hand the body pass the tie, and it is far more than the
  profiles disagree by and far less than the head is thick. Symptom to recognise: a
  cream HAIRLINE lying across the head along the far waterline, brighter than the
  foam either side of it because the disc shades dry and planar where the body pass
  shades wet and cylindrical. It survives every fix aimed at the disc's SHADING
  (same normal, same wetness, same projection) because it is not a shading bug, it
  is a pixel-thin depth win, and it vanishes the moment the disc writes the
  fragment's own depth - which is the test that tells the two apart.
- `_FoamHeight` is how tall the head stands and `_FoamWidth` how far it soaks down
  into the pour. Both have agitation bonuses, so a shaken bottle foams up and settles as the envelope decays. Foam takes its own brightness
  and colour (`_FoamGain`, `_FoamLightInfluence`): as a dense multiple-scattering
  layer it is the brightest thing in the glass, and reading `lightIn` straight would
  paint a cream head the same hue as the pour under a strongly coloured probe.
- Shading is single-scattering transport over the real optical path, not a depth
  ramp. `VesselExit` solves the chord `C` from the shaded point to wherever the view
  ray leaves the liquid (side wall at the local `VesselRadius`, refined once at the
  chord midpoint for the shoulder taper, or a cap, or the surface plane itself).
  Light arrives two ways, both Beer-Lambert over their own travel distance: down
  through the surface (path `d0 + k*s`, which keeps the closed form
  `sigmaS * L * phase * exp(-sigmaT*d0) * (1 - exp(-A*C)) / A`, `A = sigmaT*(1+k)`)
  and sideways through the vessel wall (a constant wall radius of travel, so only
  the outward leg varies). Surface-only light alone sends the bottom of a bottle
  black; the side term is what keeps a real one glowing.
- Coefficients are per channel: `_TransmitColor`/`_TransmitDistance` give the
  strongly coloured absorption, `_ScatterColor`/`_ScatterDensity` the near-grey
  particle scattering, and `_ScatterAniso` a Henyey-Greenstein phase so a backlit
  pour glows. Splitting them is what shifts the hue from amber at a thin edge to
  deep red-brown through a full pour, and what lets the environment show through
  where the chord is short. `_Sediment` thickens both coefficients toward the
  bottom and `_Turbidity` mottles them with a gravity-aligned noise, so the murk
  is uneven the way a real unfiltered liquid is.
- Pass "Surface" (Cull Front) draws the flat top: where the per-eye ray crosses the
  plane inside the vessel it shades the disc at the intersection (ripple normal,
  two counter-scrolling ripple octaves, impulse standing wave, foam ring and
  meniscus at the wall) and writes the true plane depth via
  SV_Depth, so props dipped into the liquid sort correctly and the surface fuses in
  stereo. Everything above the plane clips.
- Because both passes are cutout-style with depth writes, the liquid sorts like
  opaque geometry: no GrabPass, no `_CameraDepthTexture`, no screen-space reads.
  Mirrors, particles, avatars and other transparents compose correctly by
  construction. The glass draws around it later in the transparent queue.
- Agitation (head height and soak, bubbles, ripple amplitude) and the impulse ripple are
  exponential-decay envelopes stamped the same epoch way. They only perturb colors
  and normals, never the plane, and the impulse ripple carries its accumulated
  phase across restamps, so stamps cannot pop anything visible.
- Foam curd and the turbidity noise are triplanar, in the house form used by
  `OTT Labs/Triplanar Rock`: weights `pow(abs(n), _BlendSharp)` normalised, sampling
  `zy`/`xz`/`xy`. It is not decoration here. The head's top and its side wall are
  different surfaces of one lump, and projecting them separately changes projection
  at the rim and draws a seam right around the head; one triplanar sample taken with
  each surface's own normal runs the curd continuously over the edge. Turbidity is a
  volume sample with no surface normal, so its three projections are blended evenly,
  which approximates 3D noise far better than the sheared single projection it
  replaced.
- Shaking carries the bubbles, it does not just add more of them. The slosh slope
  comes straight back out of the surface normal (`nW` is `normalize(-s.x, 1, -s.y)`,
  so `s = -nW.xz / nW.y`), and the bubble field is sampled in the fluid's own frame:
  displaced sideways by `_BubbleSlosh` times the swing, and up or down by the local
  surface elevation, which is exactly `dot(s, xz)`. Strongest at the surface and
  nothing at the bottom. It needs no new state and no script involvement, because it
  rides the oscillator that is already solving the surface, so the stir decays into
  stillness on the same curve the slosh does. A shaken bottle also fizzes off its
  whole wall rather than from a few fixed nucleation spots, so `_BubbleStreams` is
  faded out by agitation.
- Bubbles are the deliberate exception and stay on the two upright axes. They scroll
  in Y to rise, and the xz plane has no Y to scroll, so weighting that plane in
  would freeze them wherever a surface turned to face up. They take the triplanar
  weights all the same, so both agree about which axis is facing.
- Detail textures (bubbles, foam noise, surface ripple) live in a gravity-aligned
  frame anchored to the bottle origin: they never rotate with the bottle (the Alyx
  world-mapping insight) but ride along when it is carried.
- Carbonation is state, not animation. A sealed bottle holds its CO2 in solution:
  it fizzes only where it has been disturbed and then settles back to still over
  `_FizzSettle` (deliberately slower than the slosh, so the bubbles outlast the
  wobble). An opened one outgasses steadily at `_OpenFizz` instead, and keeps a head
  while it is open, because the head height takes `max(agitation, fizz)`. `_Opened`
  is instanced, so the driver drives it per bottle. `_Carbonation` is the master
  slider: 0 is a still drink and the whole bubble path costs nothing visible.
- A bubble is drawn as a gas shell, not a white dot: `4c(1-c)` on the coverage is
  the fresnel ring where the wall of the sphere turns edge-on to the eye, peaking at
  its silhouette, and `_BubbleFresnel` tightens that ring the way a higher power
  tightens any fresnel. `_BubbleCore` is what survives through the middle, so low
  reads hollow. They are also gated by `_BubbleStreams`, a mask in xz only: real
  carbonation nucleates at a few spots on the glass and climbs in streams, so the
  mask stands still while its bubbles rise through it, and 0 gives the old even
  curtain. Bubbles want to be a couple of millimetres across for any of this to
  resolve; below that the ring is sub-pixel and they are just specks again.
- Bubbles and foam carry separate texture scales (`_BubbleScale`, `_FoamTexScale`)
  on purpose. The bubble dots occupy about 1% of a tile, so a scale fine enough for
  foam curd puts an individual bubble below a pixel and the fizz vanishes; bubbles
  want roughly 6-10 per metre, foam curd around 110.
- Zero-Udon mode: with the material's default epoch sentinels (-1) a bottle with no
  driver still shows a gravity-correct, properly filled, softly shimmering liquid
  that follows tilt instantly. Use for decorative shelf bottles.

## Foam is the pour with gas in it, shaded as a medium

The head kept coming out as gravel, and better textures and better lighting both
failed to fix it because the MODEL was wrong. It was being shaded as a crust: a fixed
foam colour multiplied by the curd density. Density there changes BRIGHTNESS, so
sparse curd goes dark, and a field of light and dark grains on a dark ground is
gravel no matter what the grains are shaped like.

Foam is the pour with gas whipped into it, so it is a MEDIUM and its brightness is an
ALBEDO. Density changes what that albedo IS, not how bright it is: more curd means
more gas interfaces, more scattering, and fewer paths that stay in the beer long
enough to be absorbed, so it whitens. Thin curd is mostly beer and keeps the beer's
colour. `FoamTint` now interpolates `_ScatterColor` to `_FoamColor` by density
(`_FoamWhiten`), and the head became a creamy mass that is continuous with the pour
instead of a crust sitting on it.

The crust-era shading then has to come DOWN, or it fights the medium: `_FoamKey` from
1.3 to 0.45 and `_FoamBump` from 4 to 1.2. Those were cranked up to force contrast
into a model that could not produce it, and left high they carve grain back into
something that should read as smooth.

**The waterline meniscus has to be gated by the head.** Surface tension catches light
at the waterline, but a waterline under two centimetres of foam has nothing to catch.
Ungated it burns a bright horizontal line straight through the head, which is the
disc's rim seen edge-on and reads as a scratch across the glass. That meant hoisting
the foam coverage mask above the meniscus, since it is what does the gating.

## The curd is a raft of bubbles now, not a photograph

The photographed sea foam that follows this section served until the reference for a
poured lager was put next to it: a head is not a dense white mass with speckle on it,
it is a raft of touching BUBBLES, and bubbles are not opaque. `LiquidBubblesGen.py`
generates the G channel now - no download - as packed Worley domes: about 100 cells per
tile (1.1 mm at the shader's 90 tiles/m, the small end of what a head shows), each a
dome that is 1 at its own centre and falls to the cell edge, with ~45% of the cells
subdivided into a finer raft a whole cell at a time. Cells vary in size together
because they grew together. Wrapped in both axes.

Three things had to be found on the way, and each is worth keeping:

**Walls are the wrong thing to draw.** The first raft was a honeycomb - thin bright
walls, dark interiors - and it read as webbing over black, and looked it. A head does
not read by its walls. Every bubble is a bright convex BODY and the seams between them
are the darker, thinner part where the pour shows through. Inverting to domes fixed it
in one step: bright centres, ~0.2 in the gaps.

**The raft was invisible at first, and the breakup octave was not why.** With the
domes in, the crown rendered as flat cream. The obvious suspect was `_FoamBreakup`
averaging two decorrelated rafts - the union of two packed rafts has no gaps - and a
sweep from 0.5 to 0 showed it made almost no difference. The structure was there at
low contrast. What brought it out was the RELIEF: `_FoamKey` 0.45 -> 0.85 and
`_FoamBump` 1.2 -> 2.5, so every dome gets a lit side and a shaded one. Those were
turned down deliberately when the field was gravel, because relief on gravel is more
gravel; on a raft of domes the per-bubble lit side is the entire read. `_FoamBreakup`
went to 0.2 anyway: with 100 cells per tile the repeat is far less findable than it
was with seventeen blobs, and the second octave only has to soften it.

**Not opaque.** `_FoamDensity` 16 -> 4 and `_FoamWhiten` 1.6 -> 1.1, so the gaps between
bubbles let the pour through (about half) while a bubble's body stays near-opaque, and
the gaps take the pour's colour instead of being floored at white.

**Everything that read the curd had to be re-pointed.** The photo had a mean of 0.54;
the domes have 0.68 with a very different distribution, and three consumers used the
old statistics implicitly: the stream mask (reads mip 5 now, remapped to its 0.50 -
0.88 span - at mip 0 with the old remap it masked out most of the wall and the rising
bubbles vanished), the break-up threshold on both faces (mip 4, remapped, plus an
offset so a full head is intact everywhere and whole cells pop as it drains), and the
mound (mips 5/4, recentred on 0.68 with the spread matched, because reading the raft's
sharp ridges at mip 2 stood the collar up in spikes). The generator prints the
statistics; any future change to the channel means re-pointing those three.

## The curd is a photograph, not noise

The head's grain used to be multi-octave value noise. Noise gives a field with the
right statistics and the WRONG STRUCTURE: bubbles in a real head touch, share walls
and vary in size together, and no amount of octave tuning reproduces that. It kept
landing somewhere between gravel and mould.

The G channel of `Liquid Bubbles.png` now comes from ambientCG **Foam 003** (CC0),
downloaded by `LiquidBubblesGen.py` at build time so the repo carries the result and
not the 30 MB source. See `Textures/LICENSES.md`.

The remap is the whole job, and skipping it is worse than using noise. The source is
sea foam shot over dark water, so its black is WATER rather than shadow. Straight in,
those holes read as mould on a puddle. A gamma lifts them into crevices and the field
is then forced to the mean and spread the shader was already tuned against, so none
of the foam tuning had to move.

The map went to 1024 for this. Worth knowing if it is ever resized again: the bubble
disc COUNT must not scale with resolution, only the radii. Scaling both quadruples
the coverage, which is exactly how the carbonation went from 9 to 24 percent of the
wall on the first attempt at 1024.

## The head from below: the pour has to carry it as its backdrop

Seen from under the waterline the head was simply absent - look up into the bottle and
you saw straight past two centimetres of foam to whatever was behind it. Neither pass
was going to put it there.

The surface pass cannot: it is Cull Front, so the plane hit it shades sits BEHIND the
near wall the body pass has already written depth to, and it loses ZTest every time.
The body pass was not going to either, because its foam is keyed to the FRAGMENT
height above the pour, which paints the head onto the wall around the waterline and
says nothing about a wall low down whose view ray happens to leave through the surface.

The transport already had the geometry right - LiquidRadiance clamps its chord to the
surface plane whenever the ray heads up - it was the BACKDROP that was wrong. Beyond
the pour, looking up, is not the world behind the bottle: it is the underside of the
head. So it is stood up at the crossing, exactly the way the far label is stood up at
its own exit, and the existing Beer-Lambert term over the chord then attenuates it
correctly: close under the surface the head is there, and through the length of a full
bottle it is not, which is what looking up through beer actually does.

Guarded on the ray REALLY reaching the surface (VesselExit against the plane distance),
because a shallow upward ray leaves through the side wall long before it gets there and
standing the head up on that paints foam across the whole far wall.

It is shaded at the wet end of FoamVolume. The underside of a head is still full of
beer, so it is stained the pour colour and lets the pour through; shading it dry puts a
white lid across the top of the bottle seen from below, which is the same failure the
wet term was added to fix on the wall. Rays pointing DOWN skip the branch entirely, so
the ordinary view of a bottle is untouched.

## The head is drowned at the bottom, dry at the top

A head is not a lid sitting on a drink. Its underside is DROWNED: those bubbles are
still full of beer, so that part is stained the pour's colour and lets the pour
through, and it only becomes dry white curd higher up. Shading the whole head as dry
white is exactly what makes it read as something placed on top, because nothing about
it agrees with the liquid it came out of.

`FoamVolume` takes a `wet` term, 1 at the waterline and 0 at the crown, and two things
move with it together, which is the point:

- **optical depth drops** (`_FoamWetClear`), so the pour shows through the base
- **the tint runs to the pour's own colour** (`_FoamWetTint`), so what shows through
  and what covers it are the same colour

Doing only the first gives a head you can see through that is still the wrong colour,
which reads as a hole rather than as wet foam. On the wall it comes free from
`i.wpH.w`, the signed height above the pour, over the head's own thickness; the disc
is the crown and passes almost none.

## The wrap seam: take the derivative, do not pick a chart

The cylindrical unwrap left a smeared vertical band running the height of the glass,
and it survived two earlier attempts. `atan2` jumps by a full turn at the back of the
bottle, so differencing it across that pixel reads a whole revolution and selects the
coarsest mip.

Snapping the tile count to an integer was necessary but not sufficient: it makes the
VALUE continuous across the wrap, and the band was in the gradient. Taking gradients
from a half-turn-rotated copy and keeping whichever looked continuous almost works,
and is what was there before, but choosing between them is a BRANCH: the two charts
do not agree to the last bit, so the seam moved rather than went, and it came back
whenever a bottle was turned so the wrap faced the camera. That is why the Worn
bottle, yawed 200 degrees, showed it so plainly while the others did not.

The position itself never jumps, so the angle's derivative can be written down:
`d(atan2(z,x)) = (x*dz - z*dx) / (x^2 + z^2)`, continuous everywhere the radius is
non-zero, and the radius only vanishes on the bottle's own axis where there is no wall
to shade. No chart, no branch, no seam.

## Bubbles on the glass: refraction, tint, and cling-then-release

**The rim is not white.** A gas shell is bright because it REFLECTS, and what it
reflects is mostly the pour around it, so the rim carries the liquid's colour and
only `_BubbleWhite` of the foam's. Pure `_FoamColor` is what made the rings read as
drawn on. `_BubbleWhite` ended at 0.12 and `_BubbleRim` at 1.1: bubbles clinging to
glass are a faint warm outline, not a white wire, and the first pass at this was
still far too bright. The glint stays white, because a specular does not take the
colour of the thing it sits on.

**They refract.** Gas in liquid is a DIVERGING lens, so a bubble pushes what is
behind it outward rather than merely veiling it. That meant hoisting the whole bubble
field above the backdrop sample, because the grab is read before the bubbles existed:
the sphere normal now bends `guv` by `_BubbleRefract`. That is what turns the rings
from decals into things with a pour visible through them.

**Bubbles on the glass nucleate, grow, then let go.** They do not climb steadily. The
wall layer runs a CYCLE on each bubble's own phase (`BubbleCycle`): the bubble starts
at a third of its size, grows as the square root of time the way a diffusing gas
pocket does, and over the last tenth of the cycle shrinks upward and is gone, and a
new one nucleates where it was. Neighbouring bubbles release at different moments
instead of the whole wall breathing at once. The map makes the growth possible: its
B and A channels are the shell normal's xy, and for a hemisphere that is the point's
own place inside its bubble in radii, so a disc can be redrawn at any size about a
centre the shader never has to know. The detach is a disc of radius 1-k centred k
radii up the footprint, which stays inside the footprint exactly, tangent at the top:
nothing ever leaves its own texels, so there is nothing to clip and no contour to
snap along. An earlier version faded the full disc in and out in place, which read as
bubbles blinking rather than releasing; the version before that lifted the sheet
along a smooth phase field and drew wood grain. The phase is a random number per
bubble stored in the wall's own map (see "The wall bubbles have their own map"). The
fine layer never really sticks and just drifts up at `_BubbleRise`, slow enough to
cross the pour in about fifteen seconds.

An earlier attempt made the whole stream pulse by varying its SPEED. Worth recording
why that is a trap: a varying rate has to be INTEGRATED, because rate times elapsed
time runs the bubbles backwards every time the rate falls, and it only misbehaves
while the rate is dropping, which is a slow thing to catch.

## The base is not a cylinder, and the cylindrical projection knows it

Everything on the glass is projected cylindrically: u is atan2 about the bottle axis,
v is height. On the base both halves of that collapse. u sweeps a whole turn around
the centre of a flat disc, and v does not change across it at all, so every map read
with it - normal, wear, and the cling field - is dragged out of ONE texel row into a
radial starburst. The tangent frame goes the same way, because cross(axis, N) vanishes
exactly as N turns to face along the axis. That is why the bottom of the bottle came
out as rays fanning from a point instead of as moulded glass.

The base therefore gets its own projection: a planar disc in object XZ, divided by the
bottle HEIGHT so the texel density matches what the wall has in v and the grain does
not change size across the heel, with a frame off the object own X and Z. The two are
blended by how far the surface has turned to face along the axis. Take abs() of that
alignment, not the signed value: the INSIDE of the base is a back face and VFACE has
already flipped its normal back toward the viewer, so a signed test leaves the inside
smeared while fixing the outside. The gradients are taken outside the branch, since
ddx/ddy in non-uniform flow is undefined.

Pockets are then kept OFF the base entirely. They cling to the WALL; the base is a
thick punt seen through the length of the bottle, and carpeting it with the wall field
is what put a starburst of half-bubbles across the bottom.

What replaces them is what a moulded base actually has, analytically and concentric,
the way the heel knurl is already done: a bearing ring just inside the heel that the
bottle stands on, a punt domed up from it to the centre, and the faint rings the mould
leaves. The punt is a paraboloid, so its slope grows linearly out of the centre and
goes flat in the middle - a cone would put a crease at the axis. The rings take the
heel knurl per-pixel fade, or they alias into crawling moire as soon as you step back.

## The glass's own cling was a ring with nothing in it

The liquid shader's bubbles got the whole sphere treatment. The glass shader, which
draws the pockets stuck to the INSIDE of the wall (`_Cling*`), kept the first version
of it: a `4c(1-c)` band raised to a power, multiplied by `_LiquidGlowColor` and added
on. Three things follow from that and all three are what makes it read as a decal.

**The tint was a fixed pale colour.** A gas shell is bright because it REFLECTS, and
what it reflects is mostly the pour immediately around it. Nothing in an amber bottle
is cream, so a cream ring can only look painted on. The ring now takes the BACKDROP
it is standing on - the composited `glass` at that pixel - and only `_ClingWhite` of
the pale colour, so it cannot be the wrong hue whatever the bottle is filled with.

**It was added, never subtracted.** A ring with an untouched interior is a circle
drawn on the wall. `_ClingShade` now darkens the band just inside the rim, which is
what total internal reflection does to a bubble wall and what gives the thing an
inside, and `_ClingFresnel` went 1.6 -> 3 so the bright part lands at the silhouette
instead of lighting the whole disc.

**It did not refract.** The field was sampled AFTER the grab, so it could only ever be
printed over the backdrop rather than displace it - the same mistake the liquid shader
made and the same fix: the cling solve moved above the grab, and the normal off the
dome (`b`, which the bubble map has carried since the curd rewrite) perturbs the
normal used for the wall refraction by `_ClingLens`. The perturbation is applied ONLY
to the transmitted ray, because these pockets are on the inner face: feeding it to the
shared normal puts their relief into the fresnel and the reflection too, which is a
bottle with bumps on the outside.

`_ClingBrightness` came down 0.75 -> 0.35 with all of that, since a ring that now
carries the backdrop's own colour needs far less gain to read.

**The tile is squared against the body radius.** The cylindrical projection is not
area preserving - u is one whole turn whatever the radius is, v is the whole height -
so an equal tile count on both axes lands as a tall narrow tile and the pockets come
out as vertical smears. The turn count is rounded to an INTEGER (or the field does not
meet itself at the back seam) and the v count is derived from it so a tile is square
at `_BoundsY.z`, which is where the pour is actually seen through the wall. The neck
is a much smaller radius and still stretches; that is the price of one calibration
radius and a seamless wrap.

## The square specks were an unresolvable specular

A glint as tight as `_ClingGloss` 22, on a bubble only a couple of pixels across, cannot
be resolved. It lands on one or two pixels at full brightness and reads as a hard DOT
rather than as a highlight - and it gets worse with fizz, because fizz means more
pockets and every one of them carries the same unresolvable spike.

Two wrong turns worth recording, because each of them ruled something out:

- **Texture format.** BC7 at 1024 against DXT at 512 made no visible difference at all.
  That is the test that proved the problem was not in the data.
- **Widening the lobe.** The obvious move, and the wrong one: a broader lobe over the
  same normal just makes the hard patch BIGGER. A gloss sweep shows it plainly - by 2.5
  the bubbles are blown out white and still hard edged.

What identified it was bisecting the cling's own terms: `_ClingGlint` 0 removed the
specks completely and left clean rings, while `_ClingLens` 0 changed nothing.

`_ClingGlintAA` fades the glint as the feature stops being resolvable, which is the
standard treatment for a sub-pixel specular. Texels per pixel comes free from the
gradients already computed for the mip. Near 1:1 the glint is kept in full; once a
bubble is down to a couple of pixels it goes, and the rim and the inner shade carry the
read on their own - which they do, as the bisect showed.

## Square glints: never build a normal from ddx of a texture fetch

The cling pockets showed hard SQUARE white dots inside their rings, worst when the
bottle was shaken because that is when the fizz turns the glint up.

`ddx`/`ddy` of a texture FETCH is a difference across the 2x2 pixel quad. The moment a
texel covers more than a pixel that reads zero inside a texel and a step at its edge -
so the normal built on it is flat with jumps rather than smooth, and a tight specular
riding that normal can only land in squares. It is the screen-space difference that is
wrong, not the data: BC7 at 1024 made no visible difference at all, which is the test
that told the two apart.

The gradient now comes from the TEXTURE - two extra taps at a fixed texel offset,
differenced against the centre sample. Smooth, and the same at any magnification.
`FoamVolume` has always done it this way for the curd relief (`_FoamBumpStep`); the
cling was the odd one out.

That was the state for a while. Worth repeating as a rule: a normal wants a gradient
of the FIELD, not a gradient of what happened to land on this quad of pixels.

**And now it is not differenced at all.** Bilinear filtering is exact for a linear
field and a run of straight ramps for anything else. A pocket's dome is a dozen
texels across, so once the eye was close enough for a texel to span several pixels
it came out piecewise linear, its differenced normal piecewise CONSTANT, and every
facet edge drew a ring on the bubble. A Hermite warp of the fetch (tried next) has a
continuous derivative but one that swells and shrinks once per texel, which the
glint drew as nested lines. So the map now stores the shell's own sphere normal,
x and y in B and A: a sphere cap's normal is LINEAR across the disc, bilinear
magnification hands it back exactly, and there is nothing to difference. One tap
instead of three, `_ClingRound` (1 = a true cap) in place of `_ClingRelief` and
`_ClingBumpStep`.

## The bubble map cannot be block compressed

The B and A channels of `Liquid Bubbles.png` carry the bubble's sphere normal (they
were a hemisphere height field to be DIFFERENTIATED when this was written; the
argument is the same, a normal's precision is the whole point of the channel).
`bn` used to come from `ddx(dome)`, `ddy(dome)` scaled by `_BubbleRelief` 22.

A channel that is going to be differentiated and then multiplied by 22 cannot be stored
in 4x4 blocks with 5-bit endpoints. Measured against the source:

    dome channel value error   mean 0.0031   max 0.1647
    dome channel GRADIENT err  mean 0.0064   max 0.5660

The README already records that the dome varies by 0.105 inside a bubble. The worst-case
compression error is 0.165 - larger than the signal - and the gradient error reaching
0.57 becomes 12.5 of normal tilt once `_BubbleRelief` has it. Blocks are 4x4 texels, so
what that produces on screen is SQUARE specular dots, and they show worst when the
bottle is shaken, because the glint is scaled by fizz.

It was also being imported at `maxTextureSize` 512 while the file is 1024, halving the
disc resolution the curd rewrite deliberately went to 1024 for.

Now `CompressedHQ` (BC7 on desktop - same 4x4 blocks, far more endpoint precision and
modes) at 1024. If square dots survive that, this map wants `Uncompressed`: it is one
texture and precision is the whole reason the channel exists.

They survived it. Reported as "bubbles sometimes create weird blocky patterns when they
emerge from the base", and measured on the wall map by reading the IMPORTED texture back
(`texture/export` hands it back sRGB-encoded, so decode before comparing): inside the discs
BC7 puts the release phase (G, constant over a bubble by construction) up to 56/255 off,
1.5 s of the 6.7 s cycle, and one texel in ten is more than 0.08 s off during a fade-in
that lasts 0.47 s; the normal's x and y are off by 19/255 at the 95th percentile and up
to 70/255; the coverage is 23/255 off at the 95th percentile along the disc edge, where
`4c(1-c)` reads it. All of it in 4x4 blocks, which is exactly what it looked like on the
glass: rims drawn as ragged rings, the glint as a jagged polygon rather than a highlight,
and a bubble fading in arriving block by block as each block's phase reached its own
moment. The same import with `Uncompressed` reads back exact (max error 1/255, the
readback's own rounding) and the same bubbles render as smooth domes with one soft
highlight. So both maps import `Uncompressed` now, 1024 RGBA32 with mips, 5.3 MB each.
That is the price of a channel that must come back exactly, and the map is shared by
every bottle in the scene.

Worth checking the same way before trusting any other map that gets differentiated
rather than displayed.

## Bubbles have to look like spheres, not specks

Carbonation was reading as specks of mould stuck to the glass. The cause was that a
bubble was being drawn as a lit DISC, and three things had to change together.

**Coverage needed a flat top.** The rim comes from `4c(1-c)`, which peaks at c = 0.5,
so over a soft `(1-d^2)` blob it peaks somewhere in the middle of the bubble and
lights the whole disc evenly. The R channel is now flat-topped with the fall in the
last quarter, so the rim lands where a shell actually turns edge-on.

**Coverage had to be allowed to reach 1.** The generator normalised R to a fixed MEAN,
which quietly scales the peaks down the moment the profile covers more area: the
flat-top discs came out topping at 0.41, and a field that never reaches 1 can never
silhouette, because `4c(1-c)` needs both ends. Density is set by the number of discs
now, not by rescaling values.

**The glint needed its own channel.** A sphere is found by its highlight, and a
highlight needs a normal. Building one from the gradient of COVERAGE cannot work once
coverage is flat: the gradient is zero in the interior, so the normal only ever tilts
at the rim and the highlight collapses onto the outline. The unused B channel now
carries the same discs as a hemisphere height, and the normal comes off that. Same
taps, one more channel: measured inside a bubble, coverage varies by 0.014 and the
dome by 0.105.

Shading is then a tight silhouette ring, a dark band just inside it (which is what
total internal reflection does to a bubble wall, and what gives the thing an inside),
and an off-centre glint. The interior mostly transmits, so the pour shows through.
The glint direction is a fixed SCREEN direction on purpose: a bubble's highlight only
has to be consistent, and chasing a world light through a field with no real geometry
buys nothing.

## Horizon-coloured speckle along the band edge: the grab exit ran to the far wall

At some viewing angles a thin line of rainbow speckle appeared along the edge of the
head band, and the colours were the horizon's. That observation was the diagnosis.
The speckle was the GRAB sample, and it was landing on the horizon.

The body pass samples what is behind the pour where the refracted ray LEAVES it,
because a cylinder of liquid lenses and only the real exit reproduces that. The exit
was always the far vessel wall. For a fragment just under the waterline of a tilted
bottle that is most of a bottle length up the neck, so the sample came from wherever
the room happened to be behind that far point, and since the transport's chord is cut
at the surface, which is a few millimetres away, nearly all of it came through. Add the
bubble lens, which nudges each fragment's ray by its own bubble coverage, and the far
exit walked from pixel to pixel across whatever stood there. Where that was the
horizon the samples alternated sky and sea, and the band edge wore speckle. Two
things, both real, made it angle-dependent: the refracted rays have to lie along the
wall for the exit to be far, and the far point has to project onto something with
contrast in it.

Three changes, in [Bottle Liquid PC.shader](Shaders/Bottle Liquid PC.shader) and
[BottleLiquidCommon.cginc](Shaders/BottleLiquidCommon.cginc):

- The grab exit stops at the SURFACE when the ray leaves through it, cut exactly the
  way the transport cuts its chord, and never goes negative for a fragment above the
  plane. The sample then comes from a few millimetres away, which is what the
  transport let through.
- The bubble lens deflection rides the first two radii of the chord, not all of it.
  It is a bubble's own doing and reaches a bubble's distance; on a long chord it was
  scattering the exit by centimetres.
- `VesselExit` can no longer miss. Its start point is a fragment of the cavity mesh,
  and where that sits a hair outside the analytic profile the two are disagreeing
  by a fraction of a millimetre, not the ray starting in the room; left as it was, a
  nearly tangent ray missed the cylinder and kept the miss value of ten kilometres,
  which projects to the horizon too. The point is clamped onto the wall, so the
  quadratic always has a root, and the miss value is a vessel diagonal. The bent uv
  also falls back to the straight one when the exit projects behind the eye.

The interior bubble march got the same guard: it is skipped above the plane and its
chord is clamped at zero, since a negative chord fed `exp(-sigmaT * t)` a positive
argument.

Verified on the rig from 14 degrees above with the horizon behind: the 25 and 55
degree stations carried speckle lines along their band edges before, and the same
capture is clean after; the upright station's see-through look is unchanged.

## Bubbles inside the pour, not only on the glass

Every bubble in the bottle sat on its near wall. The wall field is a SHEET: two
planar projections blended by the wall's facing and read at the wall point, so however
carefully a bubble was shaded as a sphere it was still painted onto the surface, and
the fizz read as a wet decal. A pour is a volume, and the eye knows a bubble is inside
it by two things the sheet cannot give: parallax against the wall as the view turns,
and the beer in front of it.

`_BubbleInner` adds a second population that is sampled INSIDE the pour. The body pass
already refracts the view ray into the liquid to find where the grab sample leaves;
the same ray now carries three samples, at 12, 42 and 72 percent of the chord to
wherever it leaves the pour (far wall or surface). Each reads a POINT field, and the
field is analytic: a jittered grid of spheres, each cell hashed for its bubble's place,
size and presence, and two such grids half a cell apart so the lattice never shows.
The cell is one bubble SPACING, a 22nd of a map tile at `_BubbleInnerScale` of the wall
scale, and the spheres take the map's own radii (3.2 to 11 px of 1024): the first cut
made the cell a whole tile with a sphere a third of it across, and centimetres of gas
rose up the glass. A
bubble keeps its radius clear of every face of its cell, so a sample surface cutting it
always draws a circle and nothing is ever clipped square. They rise at
`_BubbleInnerRise` times the wall rate (1.6, free bubbles are larger and faster than the
ones nursing on the glass), each column at its own pace, in their own columns from the
same stream mask (read at the column's centre, so presence is constant over a bubble
and the mask never cuts one), carried by the slosh with the same two-halves carry the
wall uses. Each sample is lit by what reaches its depth and seen through the beer in
front of it: `exp(-sigmaT * t)` along the ray from the transport's own coefficients, so
the deep ones fade into the pour and a dark beer shows only the ones just behind the
glass. They are applied before the wall population, which stays in front. Six mip-5
taps per fragment of the body pass, gated off wherever the fizz is, and the cloud fades
out with distance once a bubble is a speck.

The first version read the bubble map on the two upright sheets, `zy` and `xy`, and
took a bubble where BOTH had one. That is the intersection of two unrelated flat-topped
discs, which is a lens with two corners, a wedge or a sliver far more often than it is
a disc: the blocky chevrons and kites that rose from the base of every carbonated pour.

Staged on rig station 01 (opened, agitation held): the wall rings stay sharp with
their glints, and behind them larger, softer, pour-tinted discs sit at depth; turning
the view moves the two sets against each other.

Tuned up on 2026-09-15 across the fifteen carbonated liquids, because the interior
bubbles were hardly there at rest: an opened bottle's steady fizz is `_Carbonation *
_OpenFizz`, and at 0.5 x 0.5 the interior gain was a quarter of what the sliders
suggested. `_OpenFizz` is 0.8 now (0.6 on the stout), `_BubbleInner` 1.5,
`_BubbleInnerScale` 0.65 (bigger bubbles read at a distance), `_BubbleRim` 1.7,
`_BubbleCore` 0.14, `_BubbleGlint` 3.0, `_BubbleStrength` up a fifth. To go further:
`_BubbleInner` for the ones inside the pour, `_BubbleStrength` for the ones on the
glass, `_OpenFizz` for how much an opened bottle keeps giving off, and a longer
`_TransmitDistance` if a dark pour swallows them a few millimetres in.

## Bubbles: three planes, and two sizes that move at different speeds

**The rise is what made a third plane awkward.** Bubbles travel in Y, so the two
upright planes scroll in Y and the field moves. The third plane faces ALONG the rise:
bubbles CROSS it rather than slide across it, and scrolling it in Y means nothing
there. That is why this was biplanar, with `core *= 1 - tw.y` fading the field out
wherever the surface faced up, so the shoulder and the floor of the pour carried no
fizz at all.

`BubbleLayer` samples that third plane as a moving SLICE instead, cross-fading
between two decorrelated offsets so bubbles swell and fade as they pass through it.
With all three planes carrying the field the fade-out is gone, the up-facing parts
fizz, and there is no longer a blend angle where the two upright planes fight.

**The rim is taken per sheet, the mask is a presence, and the field stops at the
line.** Three things that all drew as "a fingerprint over the pour" close up, found
by switching the bubble terms off one at a time in the reporter's own view:

- `BubbleLayer` blended the sheets' COVERAGE and the rim came from `4c(1-c)` on the
  blend. On the diagonal between the two upright sheets a bubble on one sheet
  arrived as half coverage, and half coverage IS the rim to that term: every bubble
  in the seam was a ring across its whole disc, cut open by the other sheet's
  bubbles - D shapes and nested arcs that crept with the release cycle. The band is
  now `4c(1-c)` per sheet, blended, and the layers sum bands the same way
  (`BubbleLayer` returns coverage, band, dome).
- The stream mask scaled the coverage. A thinned disc is an edge to `4c(1-c)` too,
  so the mask's own contours were drawn across the wall as wood grain. It is a
  presence now (`pres`), applied to coverage and band alike, so a bubble outside its
  column fades whole instead of shrinking to a ring.
- Above the line the pile term ran away (`exp` of a negative depth), marked every
  bubble present, and their rims showed through the wet foot of the head. Depth is
  clamped at the line and the presence fades in over the first three millimetres of
  pour.
- The bubbles blend their sheets sharper than the curd does (the triplanar weights
  cubed): a sheet sixty degrees off its axis still carried a tenth of the field at
  the curd's sharpness, and its bubbles, stretched to lines, were the wavy vertical
  hairlines over the whole wall.
- The shade fills the inside of the shell (`saturate(cov - rim) * 0.5`) instead of
  drawing a second ring inside the first: two concentric edges on every bubble read
  as whorls.
- The sheet's normal is read from the map (`_BubbleRound`, 1 = a true sphere cap)
  instead of differenced from a height channel; see the pocket section for why
  neither bilinear nor a Hermite blend can be differenced at magnification.

**Small bubbles rise SLOWER, and that was backwards.** Drag scales with radius while
buoyancy scales with volume, so a fine bubble climbs at a fraction of a coarse one's
speed. The old second octave was finer AND faster (1.9x scale, 1.7x rise), which is
why the fizz read as one sheet sliding past rather than two populations moving
through each other. The fine layer is now `_BubbleFineScale` 2.4 smaller at
`_BubbleFineRise` 0.42 of the speed, mixed by `_BubbleFineMix`.

Cost went from five taps to nine: four per layer, two layers, plus the stream mask.
That is the price of the third plane and the second population, on a shader that is
already the heaviest thing in the prop.

## A thinning raft ruptures, it does not fade

A head does not thin evenly away to nothing. It DRAINS, and as the film thins holes
nucleate where it is thinnest, grow into each other, what is left goes to islands, and
the last of it is the ring against the glass where surface tension holds it. Half the
glasses in any bar photograph show a stage of that, not a uniformly faint lid.

The crown used to scale its whole cover by headMix = smoothstep(0, nominal/2, head),
which keeps a CONTINUOUS sheet all the way down to zero: a head going transparent
rather than one breaking up. Worse, it barely faded at all. FoamHeadUV returns
nominal * lumpiness, so head/nominal is roughly constant and headMix sat at 1 however
little foam was left - a half-drunk bottle kept a full lid on it.

Coverage is a THRESHOLD on the curd field now, with the threshold rising as the head
runs out, which gives holes that open and grow for free. The field is the tap the wall
ring was already taking, spread over 0..1 so the drain sweeps all of it rather than a
slice.

Driven by headFull, the UNCLAMPED height, not by head. The rim taper drives head itself
toward 0 at the edge of the disc, so rupturing on that would open the holes exactly
where a real head survives longest - which is the same trap the comment above headMix
had already warned about for the fade.

The wall ring gets a gentler curve off the same drain (nothing until 0.72, gone by 1),
so the rim outlives the middle the way it does in a glass, but does not outlive the
head: ungated it stands as a collar painted round a surface with no foam on it at all.

`_FoamBreak` is the head height the raft starts to come apart below, `_FoamBreakSoft`
how hard the hole edges are. A break height at roughly half the authored `_FoamHeight`
puts a full head intact, the first holes at about half of it, and bare liquid plus a
rim by a tenth.

## Grazing angles: the plane hit runs away and takes the texturing with it

`tP0` goes as `1/dn`, so as the view ray turns parallel to the liquid surface the
ray-plane intersection runs off toward the horizon. Everything keyed to `pS0o`
inherits that: screen-space derivatives explode, an implicit-mip fetch chases whatever
the derivative asks for and flickers between mips as the camera moves, and anything
that thresholds the result turns the flicker into hard bands streaking to the
vanishing point. Recognise it by the convergence: bands that fan out of a single point
down the length of a bottle lying on its side are a `1/dn` coordinate, not a texture.

The head break-up threshold walked straight into this, because a smoothstep is exactly
the thing that converts a wobbling mip into a visible edge. It now takes an EXPLICIT
mip that coarsens as the angle grazes, so it settles on the field's average instead of
chasing a derivative, and the threshold widens toward a plain ramp over the same range.
A raft whose holes you cannot resolve should read as its average coverage, not as a
stencil cut out of noise - which is what a correctly mipped threshold would give you
anyway.

The head's underside had the same shape of bug on the way up: the crossing goes as
`1/upDot`, so a nearly-parallel ray samples the foam a long way off with derivatives to
match. It is also looking through that entire length of pour, which is what the
transport says too, so it fades out as the ray grazes rather than trusting a coordinate
that has stopped meaning anything.

**Still open:** the crown's own `FoamVolume` call is keyed to the same `pS0o`, and
`FoamProjInit` takes `ddx(pOs)` off it, so its gradients blow up at grazing angles by
the same mechanism. It has not been bounded. If curd streaks survive down the length of
a bottle on its side, that is where to look next - and the fix wants explicit bounded
gradients in `FoamProjInit` rather than another fade, since the crown covers real screen
area at those angles and cannot simply be faded out.

## Three things a bottle on its side found

Everything below was invisible upright and obvious the moment the rig got a tilt row.
Worth keeping in mind generally: this shader has a lot of code that quietly assumes the
vessel is standing up.

**The crown's 2D coordinate was object XZ.** `qS = pS0o.xz` spans the pour's top only
while the bottle is upright. Lay it down and that top lies in a plane CONTAINING the
object Y axis, so `.xz` throws the long axis away: everything keyed to qS - the ripple
octaves, the wall ring's mottle, and the break-up threshold - goes constant down the
length of the bottle and prints as straight lines running to the vanishing point.
Recognise it by the lines being PARALLEL to the bottle: radial means atan2, parallel
means a collapsed axis. It now uses the FoamFrame frame, which spans the surface at any
orientation and is the same frame FoamVolume projects the curd in, so these are in step
with the curd instead of in a frame of their own. Upright that frame is object XZ up to
a mirror, so a bottle on a shelf is unchanged.

The ripples and the ring had this from the start; the break-up threshold only made it
visible, because a threshold turns a smooth one-dimensional variation into hard lines.

**The surface pass shaded the dry crown from below.** Crossing the plane on the way UP
means the eye is under the pour and what it meets is the head's DROWNED underside, not
its crown. Same surface, other face - so the mound normal now turns to face the eye and
the wetness goes to the wet end of FoamVolume. Shading it dry is what made the inside of
a bottle look like it had a white lid fitted, and it is the one place the wall's wet
term never reaches.

**The grazing damp was biting far too early.** `saturate(abs(dn) * 4)` starts softening
the mip and the threshold 14 degrees off the surface, which is most of the head seen
from inside a bottle: the curd washed flat in a way that visibly changed as the camera
turned. x10 confines it to the last few degrees, where the 1/dn blow-up is actually
severe. An angle-dependent fix has to be narrower than the angles the thing is normally
looked at from, or the fix reads as the bug.

**Still open:** on a bottle lying down the head's top is about four times the area it
has upright (the length of the bottle, not a disc across it) while `_FoamTexScale` is a
flat 90 tiles per metre, so roughly 22 tiles are in view at once instead of 5. It
minifies to around mip 5 at normal viewing distance and only the cluster blobs survive,
leaving the head flatter than it should be. Fixing it wants the scale to follow the
surface's extent rather than being a constant - see the texel density section.

## The one thing that never settled

Every envelope in this shader comes to rest: the slosh damps out, agitation decays,
fizz goes to nothing in a sealed bottle, the head drains. The surface ripple did not.
Its amplitude was `_RippleStrength * (0.25 + 0.75 * agit)`, and that 0.25 is a FLOOR -
so a sealed bottle nobody had touched still had two normal octaves scrolling across its
top for ever, on the one surface where stillness is most obvious. Still beer is a
mirror.

The residual belongs to CARBONATION rather than to a constant. A carbonated surface
really is micro-disturbed by bubbles arriving at it, and `Fizz()` already decays to
nothing for a sealed bottle and holds steady for an opened one, which is exactly the
behaviour wanted: `max(agit, fizz * _RippleFizz)`. Agitation still overrides it the
moment the bottle is moved.

Worth noticing as a class of bug rather than a one-off: anything multiplied by a
constant floor instead of by an envelope will sit there animating for ever, and it is
hard to see in a screenshot because a screenshot does not move. The tell is a still
scene that will not go still.

## The underside of the head is the same head

The raft ruptures on both faces - the break-up threshold never cared which way you were
looking - but the two faces did not READ as the same material, because two other things
in the crown branch were written as though the eye were always above the surface.

**The lighting.** Turning the mound normal over to face an eye below it, which is what
the first pass at the underside did, samples the relief probe pointing at the ground:
the whole underside came out grey-green instead of creamy. FoamVolume already turns its
MARCH round to enter through whichever face the ray arrived at, so flipping the normal
on top of that bought nothing and cost the light. A head is lit from ABOVE whichever
side of it you are standing on. What changes underneath is that it is drowned, not
which way the light arrives - so the wetness flips and the normal does not.

**What shows through the holes.** The branch refracted DOWN into the pour and ran the
transport, from either side. Seen from below that shades the far side of the surface as
more beer, so every hole the raft had opened read as a black hole punched in the head
rather than as daylight coming through it. Looking up from inside, the ray is LEAVING
the liquid: it refracts out with the reciprocal index against the far side of the
plane, and past the critical angle it does not leave at all - the underside of a liquid
surface is a mirror there, showing the pour, which is the effect anyone who has looked
up while underwater has seen. Both cases are now written.

Worth keeping: the ray direction relative to the surface normal decides three separate
things here - the wetness, the refraction, and what lies beyond - and getting one of
them right does not get the others right.

## The head is one sheet, so both its faces have to agree

The top of the head got all of its shape from the mound height field. The underside got
none of it, because nothing underneath ever asked how tall the head was overhead:
FoamVolume marched a CONSTANT `_FoamDepth` and accumulated a constant optical depth
whichever face the ray entered through. So the same sheet of foam read as two different
materials depending on which side you were standing on - a shaped, lumpy crust from
above and a flat featureless plate from below.

A sheet's opacity anywhere is how much of it there IS there. FoamVolume now takes the
local thickness as a multiple of the nominal head, and it scales both the march length
and the per-step extinction: the length so the march covers the real layer, and the
extinction because that is what actually decides opacity - the per-step value is
normalised by the step count, so lengthening the march alone moves the samples without
changing how much curd the ray passed through.

With that in, the layer is one object from either side. A thin patch transmits both
ways, a lump is dense both ways, and where the raft has opened a hole there is nothing
to march through at all, so the hole is a hole from above and below.

Two details:

- Thickness comes from the UNCLAMPED head, the same choice the break-up threshold
  makes. The rim taper drives the clamped height toward 0 at the edge of the disc, and
  thinning the layer on that would empty the foam out of exactly the ring where the
  wall term still wants it.
- The shading point is only raised to the head's TOP when looking down at it. From
  underneath, the first thing the ray meets is the head's BOTTOM face, which is the
  liquid plane itself; raising through the layer there shades the far side of the sheet
  and writes its depth, so the underside was being drawn as the top seen through the
  foam.

The wall keeps the authored march (thickness 1): its depth is the soak, not the head.

## head / nominal is scale free, and that hid a settled head

A bottle that had been sitting a while showed bare liquid from ABOVE and a full sheet
of foam from BELOW - one layer disagreeing with itself about whether it existed.

The top was right. In play the driver stamps an agitation epoch, `FoamLife()` decays to
`_FoamResidual` (0.07), and a 12 mm head settles to 0.84 mm. The break-up threshold then
reads `drain = 1 - 0.84/7 = 0.88` and dissolves the crown away, which is a beer going
flat and is exactly what should happen.

The underside never got that gate. It also measured its own thickness the wrong way:
`FoamHead` returns `nominal * lumpiness`, so `head / nominal` is SCALE FREE - it sits
around 1 whether there are twelve millimetres of foam overhead or less than one. A
layer measured against its own nominal can never thin out, however little of it is
left. Both faces now measure against `_FoamHeight`, the authored head, which tracks the
real thing: full when the bottle is fresh, a film once it has settled, thinner again
lying down. And the underside runs the same break-up threshold the crown does, off the
same field in the same surface frame, so the holes are the same holes.

Worth extracting, because it is the third time a version of it has bitten here: a
quantity divided by something that scales WITH it carries no magnitude. `head/nominal`,
`headMix`'s `smoothstep(0, nominal*0.5, head)` - both look like they measure how much
head there is and neither does. Only a comparison against a fixed authored constant
does.

## The beer line stays put: the plane drops by the liquid in the head, not the head

Shaking a bottle made the foam look as if it were sinking INTO the pour - a pale zone
reaching several centimetres below where the liquid had been. It was not the soak
(`_FoamWidth`, sub-millimetre) and not the wet tint (`_FoamWet` 0 only whitened it).
Bisecting with the head turned off showed the real thing: the liquid PLANE had moved.
The surface solve dropped it by the full nominal head to conserve volume, so a 4 cm
head sank the beer line by 4 cm and stood the foam in the gap.

Volume conservation is right; the exchange rate was wrong. Foam is mostly gas - a head
is about nine parts air to one part beer - so a 4 cm head took roughly 4 mm of pour out
of the pool, not 4 cm. `_FoamLiquidShare` (0.12) is that fraction, and the plane now
drops by `headNom * _FoamLiquidShare`. The beer line stays essentially where it is and
the head forms on top of it, which is what the reference photograph of any poured glass
shows. Set it to 1 to get the old behaviour back exactly.

Two things came in with it, both from the same reference:

- **Bubbles collect under the surface.** Every bubble in the column rises the height of
  the pour and then sits at the plane until it bursts through into the head, so the
  last centimetre under the waterline holds far more of them than the body of the pour.
  `_BubblePile` fills in the fine population there and lifts the stream mask, over
  `_BubblePileDepth` (12 mm).
- **The soak went to the line.** `_FoamWidth` 0.004 -> 0.0006 and `_FoamWidthAgit`
  0.02 -> 0.004 on the beer and Federweisser liquids. The drip variation still runs,
  over a much shorter depth. This is a look decision against the README's own earlier
  argument for a soaked lower edge, made on the reference; the knobs are still there.

## The head settles out

A head is not a constant. It is what survives of the last pour or shake, and it
drains and bursts away until the bare liquid surface is showing again.
`FoamLife` applies that as a closed-form decay off the SAME epoch the agitation
already uses, so it carries no state, needs nothing synced, and every client agrees
on it without being told anything.

| | |
|---|---|
| `_FoamSettle` | rate in 1/s. **0 means a head that never clears**, which is the old behaviour and still what scene dressing usually wants. 0.035 halves the head in 20 s and clears it in about two minutes; 0.2 clears in twenty seconds |
| `_FoamResidual` | the fraction that never goes, the skim and the ring round the wall, because a glass that has held beer does not come back to perfectly clear |

Two details worth keeping. The agitation term is the FRESH head a shake throws up, so
it rides on top of whatever is left of the standing one rather than decaying with it:
shake a settled bottle and the head comes back, then settles again. And an UNSTAMPED
bottle reads as fully headed rather than fully settled, because a bottle nobody has
touched has no epoch to decay from, and answering zero there would strip the head off
every bottle in every scene the moment this shipped.

Both shaders declare the two properties and the driver mirrors them onto the glass
with the other foam constants, since the glass solves the same waterline and the two
must not disagree about where the head ends.

## Lacing: the cling drains back to the foam line

Slosh throws curd up the wall and it drains back down. Two things make that read
right, and the first attempt got both of them backwards.

**The level moves, the texture does not.** `FoamClingTop` returns `head + _FoamCling *
agit * nz^2`, where `nz` is a streak field that is STATIC in object space. Only the
THRESHOLD moves, so the curd stays stuck to the glass and the level recedes past it.
The first version instead scrolled the sample coordinate downward with `_Time.y`,
which makes the whole pattern crawl down the bottle like a conveyor with the curd
visibly sliding over fixed glass. It is wrong in a way that is hard to unsee, and it
is gone; there is no time-scrolled term left in the foam at all.

**It settles ON the line, it does not run forever.** The cling height is proportional
to `agit`, the epoch-stamped agitation that already decays exponentially, so it needs
no state of its own and lands exactly at the head when the pour goes still. Verified:
with the scene camera held still, `_FoamCling` at 0, 0.03 and 0.08 render
pixel-identical at rest, because `AgitationNow` returns a hard 0 from an epoch of -1.
The near and far wall both clip against the same `FoamClingTop`, or they disagree
about where the foam ends and the band tears round the back.

`_FoamLumpy` came down from 0.5 to 0.26 at the same time. Half the nominal height as
swing put the head's top through a 3:1 range over a short lateral distance, and since
the clip boundary follows that height field, it turned the silhouette into a row of
spikes when seen from above.

## Foam stays on the glass when the pour moves away from it

Tilting a bottle made the head look as if it slid down the glass. The wall band of
foam was keyed to the live plane and nothing else: the pour swung, the plane swung with
it, and the foam's lower edge followed the liquid in lockstep. A real head does move
with the pour, it floats on it, but the foam that was standing on the wall has WETTED
the glass, and that stays behind: a residue above the new line that thins and breaks
into lace over a few seconds. Beer lacing is exactly this, one ring per level the glass
was drunk to.

**The line the foam was left on lags the real one.** The driver keeps an object-space
up that relaxes toward the bottle's current up over `_FoamClingLag` (1.5 s,
`_u_TrackFoamUp`, advanced on every move) and stamps it as `_FoamUpPrev` with the
moment as `_FoamUpEpoch`; `BottleSolveSurface` continues the same relaxation from the
stamp while the bottle rests, solves the fill plane along the lagged up with no slosh on
it (`planeRef`), and the vertex shader writes each point's signed height above it into
`anchor.w` next to the height above the live plane in `wpH.w`. Object space, because
"where on the glass" is the whole point: in world space the old waterline is simply
wherever the new one is. The first version keyed the residue to a FIXED rest line
that only moved when the bottle came to rest, which meant that in a hand, which
never rests, the foam stayed on every wall the pour had ever left, and a lace the
liquid had washed over came back when the liquid receded. With the lagged line the
residue trails the receding surface for a second or two and then is gone, and a wall
the liquid rises over is forgotten as the line catches up, so nothing comes back.

**The band is what the head has swept.** `FoamResidue` keeps a wall fragment that is
above the live cling line (`wpH.w > clingTop`) and below the top of the head that stood
on the old line (`anchor.w < head`). On the wall the pour swung away from, that is the
strip between the two lines plus a head's height; on the wall it swung towards, the old
line is under the new one and the band is empty, which is right, the live head covers
it. Both walls carry it: the body pass keeps such fragments instead of clipping them,
and the far wall branch of the surface pass does the same, so the residue is visible
through the empty part of the bottle from either side.

**It is a film, and it drains as lace, in place.** The residue never slides. While
the bottle keeps moving the driver restamps the epoch every tick, so it holds; once
the bottle rests the age counts from the last move and the band loses whole cells from
the thinnest up, the same raft field and the same rupture the head uses, read at mip 4
through the wall's own unwrap so the pattern is fixed to the glass. It is never a
head: what a pour leaves on glass is wet lace a few bubbles thick, so the film starts
at `_FoamResidueThick` (0.5 of a head's optical depth, which FoamVolume squares into
about a quarter) and thins to 0.4 of that, and it is open between the cells from the
start (`_FoamResidueLace` 0.35 of the field is gone at age 0) before the drain takes
the rest, all cells gone at `_FoamClingDrain` (4 s). The first version drew it at a
head's full depth over the whole swept wall, and a shaken or upended bottle wore a
solid slab of foam with a lumpy top edge for as long as it kept moving - the "big
clumps of foam while the liquid still wobbles". A fragment whose cell has popped is
clipped, so nothing of the pour is ever painted on bare glass.

**Nothing behind it.** A residue fragment sits on empty glass, so the body pass shades
it as `seen` with the STRAIGHT grab uv (no lensing through a pour that is not there),
no `LiquidRadiance`, no fizz (the bubble field is switched off for it), no fresnel
reflection, and the foam on it is wet through. On the far wall it is backed by the grab
straight through the bottle, or the cube in mirrors, not by `_ColorDeep`.

**Timing.** The band's extent follows the lagged line (`_FoamClingLag` 1.5 s) and its
lace breaks up on `_FoamClingDrain` (2 s) from the last move, so the two run out
together. Verified in play mode on Beer Bottle (1): tilted 55 degrees, the neck above
the new line is full of foam at once and down to the live head with a few lace bits
left at 2.5 s; stood back up, the liquid rises through that foam and the wall above the
line is clean at 2.5 s.

Verified in play mode on Beer Bottle (1) (rigidbody made kinematic, rotated by
`scene/set_transform`), captured with the liquid isolated: tilted 30 degrees, the neck
above the new line is full of foam at 0.5 s, half of it has gone at 2 s and it is the
live head alone from 4.3 s; back upright, the wedge on the side the pour dropped from is
there at 0.4 s and gone by 5 s. Staged statically on rig station 01 (material
`_FoamUpEpoch` 0, `_FoamClingDrain` 780 against a level time of 340 s, `_FoamUpPrev`
(0.707, 0.707, 0)) the half-drained band reads as torn lace patches above the head with
the far wall's lace showing through the gaps.

Known limit: where the residue reaches the shoulder taper the wall's cylindrical unwrap
compresses around the narrowing radius, so the raft streaks radially there. That is the
existing wall projection (the live head does it too when it sits on the shoulder), not
the residue.

Testing notes: in play mode the scene view does not repaint until the Scene window is
brought forward (`editor/window_open {"typeName":"scene"}`), so `editor/screenshot
view:"scene"` returns a stale frame before that; `isolate` + `frame` captures work
regardless. `editor/eval` is disabled in this project; `editor/invoke_static` with
`UnityEngine.Time.get_timeSinceLevelLoad` gives the level time the epochs are stamped
against.

## The surface frame flipped with every half cycle near upright

A bottle wobbling by three degrees had its head shaking as if it had been thrown: the
whole crown pattern jumped to a different arrangement every half cycle of the slosh,
while the surface itself was barely tilting. Not the slosh, and not the mound: the
FRAME the crown is sampled in.

`FoamFrame` builds the surface's tangent frame in object space from two candidates,
the bottle's axis projected into the surface and the bottle's X projected into it. The
axis' projection is what pins the pattern to a bottle lying down, and it vanishes as
the bottle comes upright, so the frame blended over to X across the last eleven
degrees. The trouble is the axis' projection points WHICHEVER way the bottle leans:
lean left and it is one direction, lean right and it is the opposite one. Near
upright a slosh leans both ways in turn, so the blend was between X and a vector that
reversed twice a cycle, passed near zero in between, and spun the frame. Every
sample in the crown (mound, raft, break-up, ripple) rotated with it.

Now X in the surface is the frame, and the axis only takes over where X has left the
surface, which is the bottle lying with X up. For any small lean X in the surface is
one direction, and for a lean about Z it is the axis' projection anyway (the two are
parallel there, and they are made to agree in sign before they blend, so the blend
never crosses zero either). Where the frame differs from before, on a bottle tilted
about X, it differs by a rotation of the pattern, which an isotropic raft does not
show and `FoamReach` scales evenly.

Verified on rig station 01 with a permanent 3 degree slosh staged: three captures of
the crown from above at different phases showed three different lump layouts before
and the same layout, tilting, after.

## The foam is sampled in the bottle's rest frame, never in the sloshing one

Follow-up to the frame flip above. Putting X first cured the spin near upright, but
any frame built on the SLOSHING normal turns wherever its construction blends between
two axes, and there is always somewhere: for the axis-first frame that was upright,
for the X-first frame it is a bottle lying with X up. A bottle shaken along its length
had its crown pattern turning sideways with each half cycle at exactly that
orientation, which reads as the wobble going the wrong way. The plane itself was
right: shaking a rig bottle along X tilted its surface along X and rocking it about X
tilted the surface along Z, seen from both sides, translation and rotation alike.

So the frame the foam is sampled in is now the REST up (`FoamUpStill`, world up in
object space, no slosh on it), everywhere the crown and the band read their pattern:
`FoamHead`, the mound normal's finite differences, the surface-frame coordinates the
break-up and the ripple use, and the planar branch of `FoamVolume`. It only changes
when the bottle itself is turned. The crown's SHADING normal is still built on the
live surface normal (`FoamMoundNormal` takes both), so the crown's lighting tilts
with the slosh while its pattern rides the tilting surface the way a raft does:
turning with it, never sliding on it or turning against it.

What is left of the seam is a slow, smooth turn of the pattern while a lying bottle
is rolled through X-up, spread over thirty degrees of roll; it cannot oscillate,
since nothing in it moves with the slosh any more.

## The foam is lit by the world's probes, and keyed from where its light comes from

The head and the wall band read as unlit next to a pour that glows with its own
transport. They were lit from the baked `_EnvCube` alone, so a bottle at sunset and
the same bottle indoors had the same foam, and the mound relief took its key from an
authored direction that had nothing to do with the sky the bottle stood under.

Two changes. The body and surface passes are tagged `ForwardBase` instead of
`Always`, which is what makes the renderer's light probe constants valid in them
(the world's directional light is baked, so `_LightColor0` is nothing here and the
probes are the whole of it; the pour still lights from the cube as before).
`FoamProbeLight` reads `ShadeSH9` along the bumped normal and blends into the foam's
light by `_FoamSceneLight` (0.7), so the foam takes the brightness and colour of
where it is. And the key the mound relief is shaded with comes from the probes'
first-order band, which points at the dominant baked light, blended with the
authored `_FoamKeyDir` by the same knob; the lumps are lit from the sun's side and
shaded on the other, and the wall band has a lit side and a shaded side under the
sunset that it did not have before.

## The foam top rides the slosh envelope, not the slosh

Wobble a bottle and lumps of head appeared and vanished at the wobble frequency. The
wall band was clipped against the live plane: `wpH.w` is the signed height above the
SLOSHING surface, and the band ran from that surface up to `clingTop` above it, so the
top of the foam swung up and down the glass with every half cycle. On the side the
liquid dipped, the residue lace was revealed for a quarter second and covered again;
on the side it rose, a slab of full head shot up over the lace and dropped back. Two
different kinds of foam alternating at 2.5 Hz reads as clumps flickering.

Foam is not the liquid. The head floats on the pour and the pour wobbles, but the foam
on the WALL is stuck there: it holds at its high-water mark and drains back with the
slosh, it does not follow each swing. So the band's top is now measured from the STILL
plane (`planeStill`, the fill plane with the slosh taken off, solved in
`BottleSolveSurface` next to the live one) plus the slosh ENVELOPE at that point.

The envelope is closed form, like the slosh itself. The plane's height at a horizontal
offset `d` from the axis swings as `E (dot(st.xy, d) cos + dot(B, d) sin)`; its
amplitude is `E sqrt(dot(st.xy, d)^2 + dot(B, d)^2)`, which decays with the slosh and
is never below the swing. `BottleSolveSurface` hands the two pre-decayed coefficient
pairs out as `sloshEnv`, the vertex shader evaluates the amplitude at the vertex,
clamped by `_MaxSlope` the way the slope is, and `still.xy` carries the still height
and the envelope to the fragment. The band is then `hStill < head + cling + env`, on
both walls. The head for the band is read in the still frame (`FoamUpStill`) so its
lumps do not slide with the wobble either. The liquid line itself, `wpH.w`, still
wobbles underneath; the band is thick where the liquid dipped away from it and thin
where it rose into it, which is what a head on a sloshing pour looks like from
outside. The crown disc stays on the live plane: it is the top of the floating mass,
and from outside it is behind the wall band anyway. The residue starts above the same
band top, so it no longer flickers with the wobble either.

Verified on rig station 01 with a permanent slosh (`_SloshEpoch` 0, `_SloshState`
(0.3, 0, 0, 0), `_SloshDamp` 1e-4, agitation 0.6 held): across three captures at
different phases the liquid line tilts one way, then the other, and the band's top
edge is the same line with the same lumps in every one. Before the change the whole
band tilted with the liquid.

## Drunk empty: the foam subsides, it does not vanish with the pour

The head is budgeted by the contents, `FoamBudget = fill * cavity * _FoamMaxShare`,
and with the budget on the real fill the last of the head was cut with the last of the
beer: drink a bottle empty and the foam went in the same tick the pour did, since at
`drinkRate` 0.5 the last four percent of fill is gone in a tenth of a second. Foam does
not do that. It stays behind and subsides on its own time, and it stops being made.

**The foam's own fill.** `FoamFill` is a fill that relaxes toward the real one over
`_FoamDissolve` (5 s), on the way down only. The driver keeps it (`_foamFill`,
`_u_TrackFoamFill`), advancing it with the same exponential before every fill change
- each pour tick, a scripted change, a catch-up correction - and stamps the value and
the moment (`_FoamFillPrev`, `_FoamFillEpoch`); the shader closes the gap from there,
so nothing is sent on a timer. Corking jumps the real fill up and the foam fill goes
with it, because the max never lets it sit below the contents. The budget now runs on
the foam fill, so during a drink the head is not shaved by a shrinking budget, and
once the bottle is empty it subsides as the foam fill decays: with the budget at
`_FoamMaxShare` of the contents, a 12 mm head starts shrinking a few seconds after
the last of the beer and is gone about fifteen seconds later, the head's own settling
running alongside.

**Two gates now.** `FoamFillGate` follows the foam fill: what is still there, the
residue and the puddle, fades with it. `FoamFreshGate` follows the REAL fill: the
cling above the line, the slosh envelope the band rides and the agitated head term in
`FoamNominal` are foam being MADE, and an empty bottle makes none however it is
shaken. That is the "but not build up anymore".

**Where it sits.** The still plane the band is measured from is the liquid line as
long as there is liquid, and stays on the cavity floor while there is foam and none
(`yFoam`, the fill plane before the empty target parks the LIQUID plane out of the
cavity). Once the foam is gone too it parks as well, keyed to the foam's own fill
(`FoamFill()` under 2 percent) so the drained bottle's ring can subside first. Left
on the floor for good, that plane cut a three millimetre sliver off the bottom of the
cavity, and the surface pass painted the far wall in it with the pour's deep colour:
a shaken empty bottle showed a little beer rolling about its lowest corner, and one
lying down wore a dark line along its bottom. Verified in play mode on the empty
Worn bottle lying on its side, isolated captures before and after. So
the leftover is a ring of head on the walls just above the floor and a film across
the floor, on the far wall too. Foam below the foam line and above the liquid - the
floor of a drained bottle, or the dip of a slosh - is as thick as the head is and
half wet, so the puddle subsides with the head instead of lying there as a full raft,
and reads as tan foam rather than as a dark pool of beer.

Verified in play mode on Beer Bottle (1) with `drinkOnlyWhenHeld` off for the test:
opened, poured at 110 degrees to empty in three and a half seconds (fill 0.75 to 0,
foam fill still 0.67 at the moment the beer ran out), stood upright, and captured
with the liquid isolated: a ring of head sits on the floor of the empty bottle at one
second and is visibly lower at ten. `_foamFill` on the driver does not move while the
bottle is idle, by design; the shader carries the decay from the stamp.

## Empty means empty: the fill gate

A bottle drunk to nothing still grew foam when it was shaken: a fleck of head at the
foot of an upright one, a scatter of lace along the floor of one lying down. The head
itself was never the problem. `FoamNominal` is capped by `FoamBudget`, and the budget
is the fill times the cavity, so it goes to nothing with the fill. Three things that
sit on top of the head were not budgeted, and each could reach back into the cavity
past the plane parked below it:

- the cling above the line, `_FoamCling * agit * nz^2`, three centimetres at full
  agitation against the one and a half a lying bottle's plane is parked below its
  floor;
- the slosh envelope the band rides, which on a bottle lying down is the swing of a
  plane most of a bottle-length from the axis;
- the residue, whose band is `hRef < head + 2 mm`, and with the head at nothing that
  is a two-millimetre strip of lace just above the rest line, which at fill 0 sits on
  the cavity floor.

`FoamFillGate` is `smoothstep(0, 0.04, _Fill)` and multiplies all three, so
everything foam that is not the budgeted head fades out over the last four percent
of fill and an empty bottle generates nothing whichever way it is shaken. Verified on
rig stations 01 (upright) and 08 (lying) with `_Fill` 0, a permanent slosh, agitation
held at 1 and the residue armed: the foot fleck and the floor lace were there before
and are gone after, on the same captures.

## Wall fields take the wall's unwrap, or a bottle on its side drains in bands

Shake a bottle lying on its side and the foam drained back down the glass in vertical
stripes: columns of curd of different heights, side by side, receding together. The
cling line (`FoamClingTop`), the drips along the waterline and the residue lace were
all sampled the way the crown is, through `FoamFrame(upOs)`: a planar projection along
gravity. That is isometric on the crown and on the wall of an upright bottle. On a
bottle lying down it is TANGENT to the two walls that face sideways, so along those
walls the field did not vary at all in the world-vertical direction and every fetch
up a given column returned the same value. A threshold on a field like that is a
comb, and the comb was the banding.

The wall is a cylinder about the bottle's own axis whichever way it lies, and
`FoamUVCyl` (arc, height) is isometric on all of it, which is why the curd texture
already reads through it. `FoamUVWall` now hands the wall fields the same unwrap, and
a cap the bottle's own XZ, the split `FoamCylFor` already makes for `FoamVolume`. The
fetches went to explicit mips at the same time (3 for the centimetre-scale cling and
drip streaks, 4 for the lace): an implicit fetch over `atan2` picks the coarsest mip at
the wrap seam and paints a smeared column there, which is the seam bug this README
has already met once. The residue lace no longer has any use for the old up at all,
so `FoamResidue` lost that output; the pattern is fixed to the glass by the unwrap.

`FoamHead` stays on the gravity frame on purpose. Its mound is the CROWN's height
field, the wall band's top has to meet the crown at the rim, and the crown is a plane
perpendicular to gravity, so that field has to be sampled in gravity's frame; it is
also mip 5 and 4, so what it does on a side wall is a broad swell along the bottle,
not stripes.

Verified on rig station 08 (lying, TEST Liquid Tilt with `_AgitationAmp` 1,
`_AgitationEpoch` 0, `_AgitationDecay` 1e-6 to hold the cling at full height): from
the side the cling band was a row of vertical teeth before and is a line of rounded
cells after; the 55 degree station went the same way; the up-facing wall was fine both
times, as the argument predicts.

## The moulded base

`_HeelRibs` / `_HeelDepth` put the knurled ring round the heel and `_SeamDepth` the
two parison seams the mould halves leave up the body. Both are analytic and perturb
along the circumferential tangent, so they need no extra texture and no UV work: they
are pure functions of the cylindrical u already being computed for the label.

The knurl needs its own antialiasing and this is not optional. A hundred ribs round a
bottle go sub-pixel as soon as you step back, and a sine sampled below Nyquist does
not politely fade out, it aliases into crawling moire. The amplitude is killed by how
many ribs fall in a pixel, measured from the uv gradients already computed here for
the mip selection. Knurling reads strongest at grazing angles and nearly vanishes
face-on, which is correct: it is a normal perturbation along the tangent, and that is
exactly how the real thing catches light.

## Lying down: the head has its own frame, and the tile has to be dense

Two unrelated faults both showed up as "the foam looks repeated" once the bottle was
laid on its side. They needed separate fixes and it is worth keeping them apart.

**The head was parameterised by object XZ.** `FoamHead` read `q.xz` and the mound
normal was hardcoded `float3(dx, 1, dz)`, both of which assume the head's up axis is
object +Y. That holds only while the bottle stands upright. Lay it down and the
liquid surface, which stays level with GRAVITY, becomes a plane CONTAINING object Y:
a height field read off `q.xz` then does not vary along the bottle at all, so the
curd is extruded into long streaks down its length, and the hardcoded up vector
forces the triplanar onto a plane nearly perpendicular to the real surface, which is
where the rest of the smearing came from. `FoamFrame` now builds the surface basis
from the liquid normal in object space. Its lateral axes are pinned to the bottle's
own long axis projected onto that surface, so spinning the bottle still carries the
foam rather than letting it swim; the projection vanishes as the bottle comes
upright, where the axis IS the normal, so it blends to a lateral axis over the last
few degrees instead of popping.

**The texture had three features in it.** With the streaking gone, what was left was
a genuine lattice, and no shader parameter touched it: `Liquid Bubbles.png` had a
dominant feature size of 170 px in a 512 px tile, about three blobs across the whole
texture. Three features cannot be tiled without the repeat being obvious. Chasing it
in the shader was wasted effort and is worth recording as such: decorrelating the
cluster and grain scales did nothing, and a domain warp only traded the lattice for
visible swirl, which is why `_FoamWarp` ships at 0. `LiquidBubblesGen.py` regenerates
the map with a lowest octave of 17 cycles, roughly 290 features per tile, periodic in
both axes so the tile stays seamless, and with the R channel's carbonation statistics
preserved so the rising-bubble streams are unchanged.

A measurement note, since it cost time: a radially averaged FFT magnitude is NOT a
usable test for this. It reported the same 3 cycles/tile for the new map as the old
one, because the low radial bins dominate the average whatever the lattice does. The
texture had in fact changed completely. Judge tiling by rendering it.

## Uniform texel density: each surface gets the unwrap that fits it

Triplanar was giving the foam visibly uneven bubble size. It projects a tilted
surface onto an axis plane, so density goes as 1/cos of the tilt. Measured across a
cylinder wall with `_BlendSharp` 4:

| tilt | 0 | 15 | 30 | **45** | 60 | 75 | 90 |
|---|---|---|---|---|---|---|---|
| stretch | 1.00 | 1.05 | 1.24 | **1.41** | 1.24 | 1.05 | 1.00 |

41 percent oversize at 45 degrees, and on a round bottle that pulses FOUR TIMES per
revolution. Both surfaces here are developable, so both can be unwrapped exactly and
none of that is necessary:

- **Vessel wall: cylindrical.** `(angle * radius, height)` is ARC LENGTH by height,
  which is isometric on a cylinder. Zero stretch, not less stretch.
- **Pour's top: planar**, on the gravity-aligned surface frame. Also exact.

Two taps instead of three, so it is cheaper as well.

The wrap needs care: `atan2` jumps at the back, and across that jump `ddx` reads a
whole turn instead of a pixel, picks the smallest mip and smears a seam up the bottle.
Gradients are taken from a half-turn-rotated copy wherever that is the continuous one,
and the COORDINATE is left alone, because swapping that too would jump the pattern
half a bottle at the changeover. Gradients are computed once in `FoamProjInit`, not
per march step.

**Do not blend the two projections.** Cylindrical is (arc, height), so on a surface
PERPENDICULAR to the axis the height is constant and the whole disc collapses to a
line in uv: the texture extrudes radially into a starburst. This was got wrong twice.
First the handover band was keyed to the foam ring width, which came out 0.032 against
a 0.029 radius and so reached the middle of the disc, turning the entire head into a
sunburst. Narrowing it to a rim band only shrank that to a fringe, because the
degeneracy is not a question of width. Each surface now takes its own unwrap outright.
The pattern changes direction where they meet, but they meet at a right angle, where
real curd breaks anyway, and what has to match across that edge is texel DENSITY,
which now does.

## Why the head read as a flat disc

Everything for depth was present and still it looked like a plate. Measuring which
term actually moved the pixels, on the disc's contrast, settled it:

| | disc std |
|---|---|
| baseline | 13.75 |
| `_FoamBump` 0 (no fine relief) | 7.71 |
| `_FoamLumpy` 0 (no mound) | **11.62** |

Taking the mound away barely changed anything. Every bit of contrast was
high-frequency speckle, and the eye does not read depth from speckle: it reads it from
LARGE gradients. Two causes, both mine.

**The mound was too fine to see.** Its scale was tied to the curd's, which put about
ten mounds across a 58 mm head, so it added more freckles to a surface already covered
in them. `_FoamMoundScale` now owns it outright, at 4 per unit, giving three or four
mounds you can actually see across, and the mix leans 0.82 to the low octave. Coarser
is not better, and this was measured too: at 1.5 and 2.5 there is less than one feature
across the head, so it degenerates into a uniform tilt and the contrast falls again.

**A head is a risen mass, not a plane with noise on it.** No amount of noise amplitude
fixes that, because noise is symmetric and always reads as roughness. `_FoamDome`
lifts the middle clear of the wall so the top has an actual SHAPE for light to run
across, and the difference for the normal is taken on 3D positions rather than on the
uv, so the dome's slope lands in the shading and not only in the silhouette.

Large-scale shading went 4.02 to 12.07, about three times the signal.

Raising `_FoamLumpy` is NOT the way to get there, which is worth recording because it
is the obvious lever. At 0.7 the head runs 0.3 to 1.7 times nominal, which is enough
to leave bald stretches of waterline between the lumps. It sits at 0.35; the dome and
the key carry the depth, because both are systematic and neither can punch holes in
the head.

## Tile breakup: the same map, twenty times round

The exact unwrap made the tiling measurable, and the number was bad: at
`_FoamTexScale` 110 the map wraps **19.9 times** around a 0.0288 m bore. Twenty
copies of the same seventeen blobs is findable however good the map is.

The fix was already paid for. `cylW` is 0 or 1 at every call site, never between, so
`FoamFetch` was blending two projections of which one was ALWAYS discarded. It now
picks the projection with a branch and spends the freed tap on a second sample of the
same map at an incommensurate scale (the golden ratio) and a rotation that is not a
multiple of a right angle. The combination repeats only at the least common multiple
of the two periods, which for that ratio is longer than any bottle.

Measured directly against the real texture, one trip around the bore, autocorrelation
at the tile period (a camera-free measurement, which mattered: every attempt to read
this off a render was defeated by the editor's scene view going stale or still easing):

| | breakup 0 | breakup 0.5 |
|---|---|---|
| scale 110 | 0.623 | 0.433 |
| **scale 90** | 0.759 | **0.327** |
| scale 80 | 0.732 | 0.485 |

Shipping 90 and 0.5: the repeat drops to well under half, and the bubbles come out at
0.65 mm, which is about right for beer foam. Past 0.5 the mix just swaps which octave
dominates, so the range stops there.

One trap worth keeping: mixing two octaves averages their variance away, so the curd
goes flat exactly as the breakup is dialled up and it looks as though the fix cost
contrast. `FoamDensityAt` restores the deviation about the field's own mean by
`rsqrt(w^2 + (1-w)^2)`, the factor the mix removes, and the measured contrast then
comes out slightly ABOVE the un-broken version rather than below it.

## Making the head look like a volume

The head used to be a skin: one triplanar sample painted onto the liquid surface and
the glass, at a flat tint. Three things were added, and it is worth recording which
one actually did the work, because the obvious candidate was the weakest.

**Lump relief is what sells it.** The curd was tinted but never LIT. Every bubble got
the same brightness whichever way it faced, and no amount of texture detail reads as
volume when it is uniformly lit. `FoamVolume` now takes the gradient of the density
field from two extra taps, perturbs the normal by it, and fetches the probe along
that perturbed normal through `SurfaceLight`. One cube fetch, and the lumps get a lit
side and a shaded side. `_FoamBump` at 0 versus 16 is the difference between a smooth
white blob and a bank of bubbles.

**Extinction gives the rim its softness.** Coverage is accumulated through the march
rather than assumed, so alpha comes out below 1 wherever the field is sparse. A thin
lip goes translucent and lets the pour through; a deep bank goes solid. The result is
composited premultiplied over whatever was behind it, which is why the edge of the
head now fades into the beer instead of ending at a hard line.

**Crevice shade comes free from the march.** Each slice is lit by whatever got past
the curd in front of it (`lerp(_FoamDepthDark, 1, T)`), so gaps between lumps fall
into shadow without an AO texture.

**And the top was still a lid.** Everything above shades the head's SIDES, where the
normal varies. Viewed straight down the neck it stayed a flat white plate with
sandpaper on it, for three compounding reasons, none of which the march touches.

- *The disc had no normal.* It shaded from `nW`, the liquid plane's flat up vector,
  identical for every pixel of the top. A plane is a plane however you texture it.
  It now shades from `FoamMoundNormal`, the gradient of the head height field, so the
  top is a lumpy mound.
- *The height field barely varied.* `nominal * (0.82 + 0.18 * nz)` is 9 percent at one
  fine frequency, which is a cylinder with a fuzzy lip. Two octaves and `_FoamLumpy`
  give it mounds you can pick out across the head, and an uneven silhouette with them.
- *There was nothing for a normal to modulate.* `SurfaceLight` fetches cube mip 6,
  blurred to very nearly a constant over direction, and `FoamTint` mixes flat white
  over whatever it returns. Tilting a normal against that changed almost nothing: a
  sweep of the mound step from 1 mm to 8 mm produced no visible difference at all
  until an explicit key light went in. `_FoamKey` is a wrapped N.L on a tunable
  direction, applied to the accumulated colour so the white floor cannot flatten it.
  It must come in LOW: a key from overhead shows nothing on a horizontal head,
  because every mound faces up equally.

Two traps in tuning it. The key has to be FLOORED rather than allowed to reach zero,
or it punches black holes in what is physically a bright scatterer. And `_FoamBump`
had to come down hard, from 16 to 3, once the key made it visible: the value that
looked right against a flat probe was wild noise once anything actually lit it.

**What did NOT work: parallax from the march.** The plan was that stepping into the
volume would slide near curd across far curd as the camera moves. Measured, it does
the opposite: with the camera moved 6 degrees, the foam changed by 3.28 grey levels
at `_FoamDepth` 0 and only 2.85 at 0.018. Front-to-back accumulation AVERAGES the
depths together, so marching blurs along the ray instead of separating layers. Real
parallax would need the front to occlude the back hard, which at that density is just
the surface sample again. The march is worth keeping for coverage and crevice shade;
it is not worth keeping for parallax, and `_FoamDepth` should be tuned by how chunky
the curd looks, not by how much depth you think it is buying.

Cost is 3 march steps plus 2 gradient taps, all triplanar, so 11 texture fetches, and
every call site is behind a coverage branch so pixels with no foam pay none of it.

## The foam had the base bug too, one shader over

The same degeneracy as the glass base, in FoamFetch this time. Its cylindrical branch
is u = atan2(q.z, q.x) and v = q.y, so on a CAP - a face lying flat against the bottle
axis - u sweeps a whole turn across the face while v does not change at all. The
analytic angle derivative in FoamProjInit goes with it: (x*dz - z*dx) / r2 runs away as
the radius approaches the axis, the mip collapses, and the curd fans out of the centre
in rays that converge to a point on the axis. That last detail is how to recognise it -
a starburst with a vanishing point is an atan2 projection, not a texture problem.

It only shows on a cap that has foam ON it, which is why it stayed hidden: the body
pass keys foam to the fragment height above the pour, and the cavity floor is nowhere
near the waterline until the bottle is nearly drunk or lying down. Drain one and look
in the end of it and there it is.

cylW was being passed as a literal 1.0 at the two wall call sites, so it described
which CALL SITE this was rather than which surface. It now comes from the geometry -
FoamCylFor, off the object-space normal against the bottle axis - and a cap takes the
planar branch, framed in object XZ by FoamUpFor. Object XZ, not the gravity frame the
crown uses, because that is the plane the cap itself lies in whichever way up the
bottle is held; upright the two coincide, so the floor of the pour and the top of it
agree where they meet.

cylW stays a hard 0/1 pick. FoamFetch branches on it, and blending the two projections
costs a tap that the breakup octave is already spending. The changeover lands on the
heel fillet, where a pour shallow enough to foam is drowned and low contrast anyway.
Known limit: a bottle on its side has its cap parallel to gravity, and the planar
frame there projects along the face rather than across it. Still better than a
starburst, and the cylindrical branch cannot serve that face at all.

## Carrying the bottle: the anchor is only as good as unity_ObjectToWorld

The detail fields are gravity-aligned but anchored to the bottle, which is what lets
them ride along when it is carried without swinging round when it is turned. The anchor
is `unity_ObjectToWorld._m03_m13_m23`, read in the vertex shader.

Unity takes that away under DYNAMIC BATCHING. Batched geometry is pre-transformed to
world space and handed the IDENTITY object matrix, so the anchor collapses to the
origin and the whole field becomes world-anchored: carry the bottle across the room and
the bubbles stream through it, because the field stayed where it was. The liquid cavity
is 233 vertices, comfortably under Unity's 300-vertex batching threshold, and the
materials shipped with instancing OFF - which is what lets the batcher take them.

GPU instancing is now enabled on all eight bottle materials. Unity will not dynamically
batch an instanced material, so the object matrix survives; and the shader was written
for instancing anyway - `_Fill`, `_Opened` and the epochs all go through
`UNITY_ACCESS_INSTANCED_PROP`, which was quietly falling back to the material value the
whole time. Anything else that anchors to the object needs the same guard.

## Two halves of one carry, one of them unscaled

The slosh carries the bubble field with the fluid: sideways by `_BubbleSlosh`, and up or
down by the local surface elevation. Only the sideways half had a knob. At `_MaxSlope`
the sideways displacement is 10 mm and the vertical one is `slope . xz` at the wall,
which on this bottle is 14 mm - half the cavity radius, four to seven bubble widths -
so the field pumped up and down through the glass on every swing. `_BubbleSloshLift`
scales it now, defaulting to 0.35, so the two halves can be tuned together.

## The cling was the last field still locked to the glass

The pour's bubbles have been gravity mapped since the start - a world-axis field
anchored to the bottle's origin, so it rides along when the bottle is carried and does
not swing round when it is turned. The pockets clinging to the GLASS never got that.
They were sampled through the object-space cylindrical unwrap, which turns 1:1 with the
bottle, so they were the one detail field in the system that rotated rigidly with it.

Some of that lock is right, because a bubble really is stuck to the wall. A full one is
not: it reads as a pattern painted on the outside and carried round, and it is most
distracting in exactly the moment you turn the bottle in order to look at it.

`_ClingSpin` blends between the two: 1 is stuck to the glass as before, 0 is gravity
mapped like the pour's own bubbles, and it defaults to 0.25 so the pockets drag a
little without being carried.

The blend is cheaper and cleaner than it looks. u measured from a fixed world direction
and u measured from the object's own X differ by the bottle's heading about gravity and
nothing else, because atan2 of a rotated vector is the angle plus the rotation. So this
is a constant angular offset per object: one projection, not two, no smearing at
intermediate values, and the uv gradients already computed for the mip stay exactly
right, since a constant has no derivative. Only the cling moves - the label, the wear
and the normal map are printed on the glass and stay with it.

## Foam rides with the bottle, bubbles ride with gravity

These are different spaces and the shader keeps them apart on purpose.

**Rising bubbles are gravity-aligned.** They are sampled at `q = worldPos - objectOrigin`,
a world-axis offset, so a bubble column keeps going straight up no matter how the
bottle is turned. Subtracting the origin is what stops the texture swimming when the
bottle is merely carried somewhere.

**Foam is not like that, and used to be treated as if it were.** Sampling the head
through the same world-axis `q` leaves the curd and the head's uneven top standing
still in world space while the glass rotates underneath them: turn the bottle and
the label turns, the foam does not, and the head reads as sliding across the pour.
Foam now goes through `FoamCoord` (object space) with `FoamNrmOS` bringing the
triplanar normal into the same space, because the three projection planes have to
match the coordinate or the blend seams at the rim. All seven foam call sites across
both passes had to move together: the body pass and the surface pass solve the same
head, and leaving one in world space puts a seam right round the waterline.

A second, separate view-dependence lived in the surface disc. It textured from `pS`,
the waterline hit pushed along the VIEW RAY by `head/dn` to reach the top of the
head, so the sample point carried a `rd.xz * head/dn` term and slid sideways as the
camera turned. With a 12 mm head that is 0.7 of the bottle's radius going from a 25
degree view down to 65, and past two radii at 10 degrees. It now textures from `pS0`,
which lies on a fixed plane. `pS` stays exactly where it was for the DEPTH write,
because that genuinely is where the head top sits in space.

Worth knowing when hunting this class of bug: the head's side wall, which is most of
what you see from outside, was never view-dependent, and it hides the disc in ordinary
side-on views. So the disc fix is hard to see from outside the bottle even though the
maths says the slide is large. The rotation fix is the one that shows.

## The crown cap

`Editor/BottleCapGen.cs` (menu **OTT Labs / Liquids / Rebuild Bottle Cap**) welds a
21-flute crown cap onto the glass mesh, auto-fitted to whatever lip the mesh
actually has, and tags those vertices in UV2. It is idempotent: it strips the cap it
added last time and rebuilds, so the numbers can be changed and it re-run.

The cap hides by a shape key evaluated in the VERTEX SHADER, not by a Unity blend
shape. Blend shapes only play back on a SkinnedMeshRenderer, and that transforms
vertices through the bind pose: after it, `v.vertex` and `unity_ObjectToWorld` are no
longer the object space that the cylindrical label projection and the entire liquid
surface solve are built on, and both would need the rest pose baked back out.
Collapsing the tagged vertices onto the origin instead (`v.vertex.xyz *= 1 - _CapOff
* v.uv2.x`) makes every cap triangle degenerate, which rasterises nothing, and keeps
the bottle a plain MeshRenderer carrying the same per-instance property block as the
rest of the state.

The skirt's flutes bulge OUTWARD only, and the skirt is closed underneath by an
inward flange. Modulating the flute radius symmetrically puts the valleys inside the
base radius, and the clearance left over the lip is then smaller than the two meshes'
facets differ by, so the neck pokes through. An open skirt is worse: a zero-thickness
tube is see-through at the rim, where you look straight along the wall. Both read as
a cap full of holes.

The crown shades as metal on the same terms as the foil, and for the same reason a
grey colour alone was never enough: no diffuse (a metal's colour IS its tinted
reflection), a high `_CapF0` so it mirrors at every angle rather than only at
grazing, and a reflection sharper than the foil's (`_CapBlur`) since a crown is
rolled smooth where foil is crinkled. Its crimp ridges and the concentric press rings on the crown are
ANALYTIC, not textured: the flute count (21) and the rings are known exactly from the
geometry that made them, so they need no map, cannot mis-tile, and cost nothing at
the pole where a uv map of a disc would degenerate. Azimuthal on the skirt, radial on
the top, blended by how far up the normal points.

`_CapOff` follows the opened flag, since taking the crown off IS opening the beer;
drive `_CapOff` on the glass renderer directly if you want it independent. The cap
shades as pressed steel (`_CapColor`, `_CapGloss`), opaque rather than transmitting.

The tag is read only while **Stopper in the Mesh** (`_HasCap`, since 2.0, default on)
is on: `v.uv2.x * _HasCap` is what the crown pass draws and what `_CapOff` collapses.
A glass mesh without the tag has to have it off, because its TEXCOORD1 then holds
something else (a lightmap unwrap, or what Unity supplies for a channel the mesh does
not have), which would draw as crown and fold the glass away on opening. See Your own
bottle.

The glass draws both walls, so the bottle and its cap are there from the inside too,
but as TWO SORTED PASSES rather than one `Cull Off` pass: `Cull Front` for the far
wall, then `Cull Back` over it. Culling off does draw both, but `ZWrite` is off and
nothing then sorts them, so the far label lands over the near one in whatever order
the triangles happen to arrive in and the print reads doubled and out of order. Back
to front is what an alpha-blended two-sided vessel needs.

Back faces arrive with their normal pointing away, which reads as pure grazing angle
and mirrors the sky at full strength, so `VFACE` flips them back toward the viewer in
both passes. Seeing the reverse of the far label faintly through the neck is not a
bug, it is what a real bottle does. On the grab path, though, none of the far pass
reaches the eye: the near pass composites the grab at alpha 1, and that grab was taken
before either glass pass. The reverse of the far label you do see, through the pour and
through the air above it, is drawn by the pour (see "The far wall's LABEL"
under Tuning).

## Glass and liquid are coupled

The glass is not a separate shell drawn around the liquid. It solves the SAME
surface, from the same state, out of `BottleLiquidCommon.cginc`:

- **The pour lights the glass.** The glow RAMPS IN below the surface
  (`smoothstep(0, _LiquidGlowFade, -h)`), it does not switch on at it. A hard edge
  here draws a second waterline a few pixels off the liquid's own: both solve the
  same world plane, but the glass wall sits nearer the eye than the pour does, so
  the same plane projects to two different screen lines and the glass reads as
  carrying its own thin translucent liquid on the outside. Ramping also keeps the
  glow off the empty neck, which a fade centred on the waterline creeps onto.
  The glow adds LIGHT and never touches `glassA`. Folding it into alpha makes the
  wall more opaque below the waterline, and an opacity step is what reads as a
  second translucent liquid sitting on the outside of the bottle with its own fill
  line; a brightness step just reads as glass catching the pour. If a fill line ever
  shows on the bottle, isolate the glass renderer with the liquid hidden: a line that
  survives that is on the glass, and no amount of tuning the liquid will move it.
  Original note: Light reaching the wall has crossed the liquid and
  arrives already carrying its colour, so the glass glows with it below the
  waterline and stays a neutral shell above. Brightest just under the surface, where
  the path from it is shortest, and at grazing angles, where you are looking through
  the most glass. It backlights the label too, FILTERED by the paper it is
  coming through (`* label.rgb`): light crossing a label is blocked by the ink,
  so adding it unfiltered washes the print out and buries the logo under a white
  band wherever there is pour behind it.
- **Carbonation clings to the inside of the wall** while there is fizz, and stops
  dead at the waterline. It is the speckle against the glass that says "poured"
  more than anything in the liquid itself does. Those bubbles sit behind the label,
  so they must not speckle through it: the glow backlights the paper, the cling does
  not.

Why a shared include rather than a copy of the maths in each: the waterline they
light up has to be the one the liquid actually draws, and a second copy drifts. The
slosh is also evaluated per frame from an epoch rather than stamped per tick, so the
driver cannot simply hand the glass a finished plane without the glass juddering at
the stamp rate while the liquid stays smooth. Both shaders therefore solve it, from
one file.

That means both materials carry the surface properties. `BottleLiquidDriver` copies
the static ones off the liquid material onto the glass renderer at init
(`_u_SyncGlassConstants`) and stamps the moving ones to both, so they cannot be left
disagreeing by a stale value on one material. Assign `glassRenderer` on the driver
to turn the coupling on. A driverless shelf bottle has to have them matched by hand
on the glass material, which is why they are exposed there at all.

- The glass fresnel is Schlick with an F0, not a bare `pow`. Glass reflects about
  4% face-on and only approaches a mirror near grazing; a low exponent with no F0
  spreads that mirror across the whole surface and the bottle reads as milky rather
  than as glass, uniformly and with no relation to the waterline. If the bottle
  looks hazed over, check `_FresnelPower` (5 is physical) and `_GlassF0` before
  reaching for the wear or glow knobs, which are both local effects and cannot
  produce an even film.

## Foil neck wrap

`_FoilBand` is a band in V (0.80 to 0.962 by default, between the paper neck band
and the crown) shaded as METAL rather than as label, which means three specific things and not
just a grey colour: it has NO diffuse term, because a metal's colour IS its tinted
reflection; its F0 is high (`_FoilF0`, 0.88) so it mirrors at every angle rather
than only at grazing the way a dielectric does; and its reflection is sharp
(`_FoilBlur`) rather than the blurred ambient the labels take. It therefore picks up
the environment's colour, so silver foil in a sunset scene reads warm, which is
correct rather than a bug. Rolled foil is never flat, so it takes a real wrinkle NORMAL (`_FoilNormal`, from
the generator) applied in the shell's tangent frame. A scalar tilt along one axis,
which is what this had first, can only rake the reflection sideways; a two-axis
normal makes it catch and break the way creased foil does. The creases are generated
by making noise at a low ROW count and stretching it, which elongates them vertically
without the smearing a directional blur would give. Its tiling stays INTEGER (23
around): u runs 0..1 around the bottle, so a fractional tiling would not meet itself
at the back and would draw a seam down the foil. Any detail added to this projection
is bound by that. No mesh or
texture change, since the cylindrical projection already gives a clean V.

## The glass has its own refractive index

`_GlassIOR` (1.52, against the pour's ~1.31) drives BOTH halves of what an index
means, from one number that cannot be set to disagree with itself:

- **How much it mirrors.** Schlick's F0 is derived, `((n-1)/(n+1))^2`, rather than
  dialled separately. 1.52 against air gives 0.043.
- **How hard it bends.** The view ray is refracted by `1/_GlassIOR` and the grab is
  sampled where that ray LEAVES the vessel, projected back to the screen, using the
  `VesselExit` solve now shared in the include. This is the same treatment the pour
  gets, which is why the two indices read as different materials rather than as the
  same effect at two strengths. Nudging the sample along the normal in screen space
  cannot lens at all.

The bending only shows with `_GrabRefraction` on; the fresnel half is always live.
The grab is captured BEFORE this shader's own passes, so compositing it at alpha 1
replaces everything drawn in between, including the far wall and the underside of the
cap. That is why the crown used to show sky inside it.

Blending instead of compositing is NOT the answer, and it was tried: it leaves the
refracted image at whatever alpha the glass happens to have, about a quarter, and a
quarter-strength refraction is no refraction at all. The two requirements only stop
fighting once the cap stops depending on the glass passes: it has its own opaque
`Crown` pass, `Cull Off` with `ZWrite On` so its near face beats its far face on
depth rather than on draw order, and the glass passes `clip` cap fragments out.

Pass order is `Crown`, `GrabPass`, `GlassFar`, `GlassNear`, and the crown being
FIRST is the whole trick. Put it last and it draws over everything, because the glass
passes have `ZWrite Off` and so nothing of theirs ever occludes it. Merely moving it
ahead of the glass is not enough either: the near wall composites the grab at alpha 1,
and a grab taken before the crown does not contain it, so the cap is erased again.
Drawn before the GRAB, the crown is IN the grab, so the glass shows it through the
tint and even refracts it, while its depth write keeps the far wall behind it hidden.
Refraction composites at alpha 1 and the crown survives; both, rather than a trade.

The ray crosses the WALL, not the bore, and that distinction is the whole difference
between glass and a paperweight. Two earlier solves both got it wrong. `VesselExit`
fires from inside the LIQUID cavity, and the glass wall sits outside that, so reusing
it sends the ray out of the wrong cylinder, or misses entirely and falls through to
the fallback distance, which throws the sample anywhere on screen. Replacing it with
a chord across the shell fixed the wrong-cylinder half but modelled a SOLID GLASS
ROD: a lens whose displacement scales with the bottle's diameter and, because the
chord is longest at grazing incidence, peaks exactly where you see the most of it.
Looking down at the bottle is almost all grazing surface, so the sample ran far off
the silhouette onto the backdrop and ate the bottle's own edges: the shoulder read as
pinched and the fill band came apart. Measured with a camera orbit at 0/40/70/85
degrees against `_RefractStrength` and `_SeeThroughRefract` toggled independently,
the pinch tracked the GLASS term alone; the pour contributed almost nothing.

A bottle is a thin shell. The ray crosses a slab of `_GlassThickness`, refracts back
at the inner face and resumes its original heading, displaced sideways by the slab
offset alone: `t / cos(theta)` along the refracted direction, which goes with the 4 mm
wall instead of the 60 mm bore. Enabling it costs no extra screen copy, because the
GrabPass was already executing whether or not anything sampled it. It is unnamed for
the same reason the liquid's is.

**The offset fades toward the silhouette.** A grazing ray really is displaced by the
whole wall, inward, and inward at the outline is sideways on the screen: the glass
along the outline showed the head from four millimetres inside, so the band read
wider than the neck it sat in with its sides bowed out where the wall turned
edge-on, and from below the crown's rim was dragged off the band it belongs to. A
real bottle refracts a second time at the curved inner face there, which a
screen-space grab cannot follow. So the slab offset is taken in full where the wall
faces the eye and let go by the time it is edge-on, `smoothstep(0, 0.7, cos)` of the
incidence, and the wall at the outline shows what is straight behind it.

**Bent by the profile's normal, not the mesh's and not the map's.** The normal map
is scuffs, seams and the label step and belongs to the reflection; fed into the
offset it rippled the image of the head along both sides of the neck, a wobble of a
few pixels per scratch that grew with the incidence angle until the band's outline
waved. The mesh normal has a hard crease where the shoulder cone meets the neck,
and the offset jumped with it, a notch in the band's outline at every crease. The
refraction normal now comes from `VesselRadius`, the same cone and cylinders, with
the slope averaged over twelve millimetres, which is a rounded shoulder, which is
what a bottle has. The base and the lip are not part of the profile and keep the
mesh normal; the cling pockets still add their own lens on the inner face.

Tint accumulates with PATH LENGTH through the wall (`_GlassTint.a / cos`), not at a
flat rate: the shell has no modelled thickness, but the ray still crosses more of it
the further from head-on you are. Without that the grab path loses the deep edges the
blended path had and the bottle reads as clear rather than as tinted glass.

## Glass textures

The label, mould seams and grime are projected **cylindrically from object space**
(angle around the bottle axis for U, height between `_ProjectY` for V), not through
the mesh UVs. A bottle's labels wrap and its seams run vertical, so that is the
natural frame, and a procedurally generated bottle has no unwrap worth trusting;
same reasoning as `OTT Labs/Triplanar Rock`. It also means the set fits any bottle
with a similar profile, and `_LabelRotate` aims the print without turning the mesh.

`atan2` wraps at the back, and across that wrap `ddx`/`ddy` read a whole turn rather
than a pixel, which picks the smallest mip and smears the seam into a band. The
gradients are therefore taken from a half-turn-rotated copy of the coordinate
wherever that one is the continuous one, and fed to `tex2Dgrad`.

`BottleTextureGen.py` (PIL + numpy, in the world project's `Liquids Tools/Generators/`
since 2.0) authors all three in those proportions and is the file to edit for a
different label:

| Map | Carries |
|---|---|
| `Bottle Label.png` | RGBA. Alpha is coverage, so 0 is bare glass and 1 is opaque paper; RGB is the print. RGB stays paper-coloured even at alpha 0, or Unity's mips drag dark fringes into the label edges |
| `Bottle Glass Normal.png` | Mould seams up the sides, heel and neck rings, the step where the paper sits, and slow glass waviness |
| `Bottle Glass Wear.png` | Grime and handling scuffs, heaviest at the heel. Cuts reflection and tints the glass; it frosts but must not opaque it, or the pour behind stops being visible |

Everything wraps in X, so the generator blurs and differences with wrap-around: a
seam in any of them draws a hard line down the back of the glass. `ImageDraw`
REPLACES alpha rather than compositing it, so lighter print has to come from the
colour, never from a fill alpha below 255, which would punch see-through holes in
the label exactly where the faint print is.

The artwork is original (a house "Moonwater Isle Lager"), not traced from any real
brand. Since 2.0 that brand and the island's others are the world project's own;
the package prints generic labels, one per drink, in the same paper and ink (see
Prefabs).

## Wear changes how SMOOTH the glass is, not just how bright it is

Grime, a smudge and a scratch all did the same one thing: they dimmed the mirror and
hazed what came through. The reflection stayed mirror-SHARP, so a thumbprint gave you
clean glass at lower contrast - the horizon and the sun still resolving through the
grease. That is not what any of those three do.

All of them destroy the correlation between incoming and outgoing directions, which is
what roughness IS: grime is a film of scattering particles, a smudge is smeared grease
with its own microrelief, a scratch is a trench. So they read further up the cube's mip
chain, which is a roughness prefilter already and costs nothing extra. `_WearRough` is
how many mips a fully worn patch climbs, `_WearRoughMix` weights the three channels,
because they do not scatter equally - grime is the worst of them and a scratch is a
narrow groove that still mirrors along its own length.

## The smudges were pills, because the patch was drawing instead of masking

The smudge field is noise dragged along one axis - a wipe is directional, and that is
the whole difference between a smudge and a stain. But the patches that placed those
wipes were composited as `patch * (0.42 + 0.58 * f)`, and that floor means the ELLIPSE
comes through wherever the dragged noise is weak. What the map actually showed was a
scatter of soft pills with the wipe faintly inside them.

The patch bounds the wipe now, it does not draw it: `patch * streak`, with the dragged
noise pushed to streaks first, since a patch of soft cloud with a soft edge is the same
blob by another route. The only thing with an edge is the wipe; the patch just says
where a hand went. Same for the greasy film over the grip band, which had a floor of
its own and laid a solid belt round the bottle.

## Dirt: smudges, scuffs and a beaten label

`Bottle Glass Wear.png` is now three masks in one fetch, not a greyscale:

| channel | is | does |
|---|---|---|
| R | grime | kills the mirror, darkens the tint (as before) |
| G | smudges | scatters TRANSMISSION |
| B | scratches | glint, plus a little frosting |

**A smudge scatters, it does not darken.** It is applied to the transmitted image
rather than to the tint, mixing what is behind the bottle toward the ambient the
surface already sees. The glass stays as bright as the clean glass beside it and only
the thing BEHIND it goes vague. Do it the other way, as a grey overlay, and a mark
reads as a decal stuck on the outside.

**Smudges are directional, and that is the whole point.** The first version drew
elliptical pads with concentric ridges, which is a textbook fingerprint and reads as
MOULD the moment it is scattered over a bottle: round, blotchy, ringed. What marks
glass is a wipe, so the mask is now noise dragged along one axis (`smear`) and masked
into soft patches, with no closed rings anywhere.

**Scratches are grooves in the NORMAL MAP, not a painted mask.** `scratch_field` is
shared by `build_normal` (which subtracts it from the height) and `build_wear` (which
keeps it as the B channel), so the two cannot disagree about where a scratch is. The
groove gives the correct lighting response for free; the mask only adds the
brightness, because a fresh scuff is a mirror at the bottom of a trench and flares
past what any normal perturbation on a 4 percent fresnel would give. Kept faint: at
any depth that reads clearly in a still, the bottle looks keyed rather than used.

### The label damage generator

`label_damage` composes four fields in the order the real thing fails, driven by one
`damage` amount per brand (Moonwater 0.65, Whalegate 0.4, so the two bottles are not
the same bottle twice).

**Damage is placed, not sprinkled.** `contact_weight` decides where: hardest along the
label's own edges and in two bands at the widest part of the body, where bottles rub
each other in a crate, biased to one side because one side faces out. Scattering wear
uniformly at random is the single thing that makes procedural damage look applied
rather than earned, and the first version of this did exactly that.

**Ink lifts as whole flakes, so the field needs cells.** `cellular` is a tileable
Worley pass whose cell ids decide which flakes have come away, giving hard-edged
irregular patches. Thresholded blurred noise instead gives speckle, and speckle on a
label reads as dirt or mould, not as print coming off. Ink loss is also gated by how
INKED the pixel already is, so bare paper never sprouts freckles.

**Ink goes before paper.** Scrapes and flakes lighten the print toward the paper
first; coverage is only lost where a BLURRED copy of the abrasion is high. Key the
alpha to the sharp field and every hairline perforates along its whole length, leaving
the label slashed with clean straight holes.

**Tears eat inward from the edge** by a noisy amount along u, rather than a smooth
ellipse chipped out of a corner. Creases are a highlight with its shadow beside it.
The stain is a tide line: water wicks, dries, and leaves the RING darkest, which is
what makes it read as water rather than as a grey blob.

## Wine: the same system with the fizz taken out

`Wine Glass` / `Wine Liquid` and the `" Wine"` brand in the texture generator. Nothing
new in either shader - a wine bottle is the beer one with the carbonation turned off and
a different closure, and all of that is already knobs.

- **No head worth the name.** `_FoamHeight` 0.0015 against the beer's 0.012, and
  `_FoamBreak` 0.004, so the trace of a head a hard shake throws up ruptures almost at
  once instead of standing. `_FoamHeightAgit` 0.004 leaves the shake visible for a
  second; setting these to zero outright kills the pour ring too, which a glass of wine
  does still have.
- **Carbonation 0.05.** That takes the wall pockets, the rising bubbles and the fizz
  path down to almost nothing without switching off the code that draws them, so a
  disturbed bottle still shows a little.
- **Deep red, short path.** `_TransmitDistance` 0.012 against the beer's 0.03, so a full
  width goes nearly black and only the thin edges carry the colour, which is what
  separates red wine from a dark ale.
- **No crown cap.** `_CapOff` 1 collapses the cap geometry, and `_FoilBand` runs
  0.772 - 0.995 instead of 0.80 - 0.962, so the foil reads as a capsule down the neck
  rather than a band under a crown.
- The label is taller and narrower and sits lower (`body` 0.09 - 0.52, a new per-brand
  band), with no neck band because the capsule covers that, and `damage` 0.22: a bottle
  that has been lying in a cellar has not been handled like a crate of beer.

## The label block never measured its own band

Everything under the emblem - arc, emblem, title, rule, sub - is placed at fixed pixel
offsets from the TOP of the label, and the foot is placed from the BOTTOM. That is fine
for exactly one band height, the beer one they were spaced against, and on anything
shorter the two ends walk into each other and print on top of one another. Nothing in
the generator measured, so it happened silently: Federweisser's first band was 358 px
against the beer's 389, which put the foot 8 px ABOVE the sub.

The offsets now scale by `kv = min(1, band / 389)`. Capped at 1, so every label at or
above the reference height is byte-identical and only a shorter one compresses - the
beer, wine, white, rose and otter labels all regenerate unchanged, which is the check
worth running after touching this file.

Federweisser also got the taller band the other wines use and a shorter `sub`, because
compressing a block is a last resort and the content fitting is the real fix.

## The cork

A cork is an opaque diffuse cylinder plugging the bore, so where it is, the glass stops
transmitting and backs onto it instead. That makes it a band in v exactly like the foil
is, and it costs one fetch and no geometry - there is nothing to see round the back of
a plug that fills the neck. `_CorkBand` (v start, v end) defaults to (0, 0), which masks
to nothing, so every bottle that does not ask for a cork is untouched.

The three still wines run the cork 0.842 - 0.940 with the capsule above it at
0.930 - 0.998, which leaves a couple of centimetres of cork visible through the glass
under the foil, and the ullage below it: `_Fill` 0.8 puts the pour's surface at v 0.799,
so there is an air gap between wine and cork the way there should be. Grain comes from
the wear map's grime channel at an anisotropic scale - finer across the plug than along
it, which is how granulated bark reads - and it takes the probe along its own normal and
turns away at the silhouette like any cylinder, with none of the glass's mirror; that is
added back over the top.

**`_CapOff` does not work, and the crown cap is still on these bottles.** It is supposed
to collapse the cap vertices onto the object origin by the uv2 tag `BottleCapGen` welds
in, and the material value makes no difference at all - a beer bottle renders identically
at 0 and at 1. The cap pass clearly still reads that tag, since it draws a cap at all, so
the tag is present and something between the property and the vertex scale is not
connected. Worth chasing: the drinking script drives `_CapOff` to pop the cap, so this is
not only a wine problem.

Until then the wine caps are SHADED as capsules rather than removed - `_CapColor` to the
foil's own colour and `_CapRidge` down to 0.06 - so the top reads as foil over a cork
instead of a copper crown. It is a workaround for a bug, not the design.

## White, rose, and the one that is still fermenting

`Wine White`, `Wine Rose` and `Wine Feder`, each a glass/liquid pair off the red, with
their own brand in the generator. The two still wines are the red with the absorption
opened up - `_TransmitDistance` 0.11 for the white and 0.075 for the rose against the
red's 0.012, which is the knob that decides whether a full width goes black or stays
pale, and `_ScatterDensity` down with it. Foam settings are the red's throughout.

**Federweisser is the interesting one, because it is not a finished wine.** It is must
that is still fermenting, so it does the OPPOSITE of the other three on nearly every
axis, and the system already had every knob for it:

| | still wines | Federweisser |
|---|---|---|
| `_Carbonation` | 0.05 | 0.8 - it is still making gas |
| `_Turbidity` | 0.015 | 0.35 - cloudy is the whole point of it |
| `_ScatterDensity` | 1.0 - 1.4 | 9 - you cannot see through it |
| `_Sediment` | 0.01 | 0.12 |
| `_FoamHeight` | 0.0015 | 0.006, with `_FoamHeightAgit` 0.02 |
| closure | foil capsule, `_CapOff` 1 | the crown cap, `_CapOff` 0 |

That last row is not decoration. Federweisser ships under a VENTED cap precisely because
it is still producing CO2 and a sealed capsule would burst - so it keeps the cap the
beer bottles have and takes a neck band instead of a capsule, and it is the only one of
the four with cling pockets on the glass, because it is the only one with gas to make
them.

Its label is the rustic one of the set: shorter, a neck band, `damage` 0.45 against the
0.2 the cellared wines get.

**All four are still the beer bottle's mesh.** The silhouette is a longneck, not a Bordeaux or
a Burgundy, and there is no cork - the capsule simply covers where the crown was. A real
wine profile wants a new lathe and `BottleCapGen` giving it a cork instead of a cap.

## Bottle variants

The brand bottles this section and the next ones describe live under `Brands/` since
2.0.1 (see What is not in the package); the generic set of Prefabs is what a new bottle
starts from. The mechanics have not changed: the generic entries
(`GENERIC` in the generator) inherit each brand's paper, ink and label geometry and
only print something else.

`BottleTextureGen.py` is brand-driven: `BRANDS` holds one entry per variant and
`apply_brand` rebinds the module-level paper/ink/accent, so the drawing code needs no
brand argument threaded through it. Each entry emits its own `Bottle Label<suffix>.png`
and `Bottle Glass Normal<suffix>.png` (the normal is derived from the label's alpha,
so it has to be regenerated per brand or the paper edge relief sits where the other
label's tears were). The foil and the grime map are brand-independent and written once.

| | Moonwater | Whalegate | Worn | Isle Red, worn |
|---|---|---|---|---|
| Glass material | `Beer Glass` | `Beer Glass Pale` | `Beer Glass Worn` | `Wine Glass Worn` |
| Liquid material | `Beer Liquid` | `Beer Liquid Pale` | `Beer Liquid Worn` | `Wine Liquid Worn` |
| Look | amber, near-opaque | pale straw, see-through | amber, label destroyed | red, label destroyed, capsule battered |
| `damage` / `tear` | 0.65 / 0 | 0.4 / 0 | 0.92 / 0.78 | 0.92 / 0.78 |
| Neck label | yes | yes | **none** | none (capsule) |

The worn red (`suffix " Wine Worn"`, the last `BRANDS` entry) is the Worn beer's
abrasion and tear on the wine's label geometry, with the paper gone to the colour of
old tea and the ink faded. Its glass takes the Worn beer's wear deltas
(`_WearStrength` 1, `_SmudgeStrength` 1.6, `_ScratchGlint` 0.3) plus a crinkled
capsule (`_FoilCrinkle` 0.8); the pour is the red wine's, unchanged. On the shelf it
is `Isle Red Wine Worn`, opened, a third full; the rig has a `Wine Worn` row and
`Testing/Rig/Wine Worn.prefab`. The generator takes suffixes on the command line
(`BottleTextureGen.py "Wine Worn"`) to write one brand's two maps without touching
the others or the shared foil and grime maps.

`neck` set to None is what removes the neck band: it drops out of the paper bands, out
of the torn-edge pass and out of the artwork, so the bottle reads as one that never
carried one rather than one whose neck label was peeled.

`tear` is a different mechanism from `damage`, not just more of it. Past a point a
label does not wear away, it comes OFF: soaked paper lifts in SHEETS, so whole regions
go at once and what survives is a few ragged islands. Abrasion alone cannot get there,
and pushing `damage` high enough to strip that much leaves lace rather than fragments.
The threshold field carries a small fine octave so the tear runs along a ragged fibre
line instead of cutting smooth blobs, and the amplitude on that octave is deliberately
tiny: at 0.16 it rivalled the big field near the threshold and the label dissolved into
confetti, so it sits at 0.045. The Worn bottle keeps 34 percent of its paper in chunks
averaging 25 px, which reads as torn; the confetti version measured 5 px runs.

The Worn bottle shares `Beer Liquid` rather than getting a copy. Per-instance state
lives in the driver's MaterialPropertyBlock, so sharing a material costs nothing and
keeps one place to tune the pour.

See-through is an ABSORPTION change, not an opacity slider: there is no such slider,
by design. `_TransmitColor` is the colour left after `_TransmitDistance` of travel, so
raising the distance from 18 mm to 55 mm and lifting the colour is what thins the
pour, and `_ScatterDensity` down from 4 to 2 stops it milking out. `_Sediment` and
`_Turbidity` go to near zero because a pale ale is filtered. The glass itself was
already untinted (`_GlassTint` alpha 0); only `_WearStrength` came down, since the
grime map was doing most of the darkening on the pale bottle.

New variants need no new prefab: duplicate the bottle object, point the two renderers
at the new materials, and the driver's `liquidRenderer` / `glassRenderer` / `drinkAudio`
remap to the copy's own children automatically.

### The popular drinks

Seven more, added 2026-09-15, every one of them worn (`_WearStrength` 1,
`_SmudgeStrength` 1.6, `_ScratchGlint` 0.3 on the glass, the label abraded and torn).
They are the last seven `BRANDS` entries, in this order, so the older brands keep their
draws from the shared generator. Materials are `<Key> Glass Worn` / `<Key> Liquid Worn`;
the shelf bottle and the prefab carry the drink's name.

| Key | Bottle | Base pair | Pour | Fizz and head | `damage` / `tear` |
|---|---|---|---|---|---|
| `Stout` | Isle Stout | Beer Glass Worn / Beer Liquid Worn | near black, 6 mm transmit, dense scatter | 0.35 carbonation, 16 mm tan head that settles slowly (nitro) | 0.88 / 0.60 |
| `Cider` | Isle Cider | Beer Glass Worn / Beer Liquid Pale | amber gold, see-through | 0.6, 4 mm white head | 0.82 / 0.50 |
| `Cola` | Isle Cola | Beer Glass Worn / Beer Liquid Worn | caramel, 10 mm transmit, no sediment | 0.9, 5 mm tan head that collapses (`_FoamSettle` 0.09) | 0.90 / 0.70 |
| `Lemon` | Lemon Soda | Beer Glass Worn / Beer Liquid Pale | cloudy pale yellow (`_ScatterDensity` 8, `_Turbidity` 0.3) | 0.8, 3 mm white head that collapses | 0.80 / 0.45 |
| `Brut` | Isle Brut | Wine Glass Worn / Wine White Liquid | pale straw, 110 mm transmit | 0.95, 5 mm head, cork and gold capsule | 0.70 / 0.40 |
| `Malt` | Otter Malt | Wine Glass Worn / Wine White Liquid | amber spirit, 60 mm transmit, no sediment | still: 0 carbonation, no bubbles, a half millimetre of head | 0.85 / 0.55 |
| `Glow` | Glow Tonic | Beer Glass Worn / Beer Liquid Pale | teal, and it EMITS (see Glowing liquids) | 0.7, 6 mm head lit by the pour | 0.86 / 0.60 |

The Cola and the Glow print light on dark paper. The damage pass does not care: its
"inked" mask is anything darker than the paper's own luminance, so on a red or a navy
label the whole band counts as inked and the rub replaces print with paper, which is
exactly what a rubbed white-on-red label does. The label geometry follows the base
bottle: beer longneck with a neck band for the sodas and the stout, the wine's taller
body band and no neck band for the Brut and the Malt.

On the shelf they stand in a second row parallel to the two worn bottles, twelve
centimetres further in and twelve apart, going away from the wall; the rig has a row
per drink (rows 9 to 15). The earlier world bottles that are not worn are inactive in
the scene and were left that way.

## Bottle shapes: the vessel is a profile, not a longneck

Everything above assumed one bottle: the 0.24 m longneck, whose cavity the shaders
described with four numbers (`_BoundsY` and the shoulder's `_NeckStartY` / `_NeckY` /
`_NeckRadius`) and a two-segment `VesselRadius`. That function is asked everywhere
the liquid needs to know where the glass is: the surface disc's validity test, the
foam's clamp against the narrowing neck (`VesselTopFor`), the meniscus at the wall,
the label seen through the pour, the refracted chord's exit (`VesselExit`), and the
glass's own refraction normal. So a new bottle shape is a new `VesselRadius`, and
the six shapes added 2026-09-15 replace the maths with a texture.

`_ProfileTex` is a 512 x 1 half-float texture written by `BottleShapeGen`: over
v = (y - base) / height, R is the cavity radius as a fraction of `_BoundsY.z` and B
the cross-section's superellipse exponent / 16; over u = r / `_BoundsY.z`, G is the
highest point at which the cavity is still that wide, which is `VesselTopFor` inverted
offline, since a profile with three bulbs has no closed-form inverse. `_ProfileOn` 1
makes `VesselProfile(y)` read it; 0 keeps the old analytic shoulder, so every earlier
bottle renders exactly as before. Both materials carry the texture and the flag, and
the driver copies them to the glass with the other surface constants.

The cross-section can be square. `VesselShape(xz, n)` is how much further out than the
half width the wall sits in a direction: 1 on a round section, up to 2^(1/n) at the
corners of a superellipse of exponent n, and n comes from the profile PER HEIGHT, so a
square body rounds off into a round neck over the shoulder (Quilted goes 8 to 2 across
14 mm). Every radius test goes through `VesselRadiusAt(p)` or `VesselRho(p)` (distance
out as a fraction of the wall's), `VesselExit` solves the round equivalent in the
exit's own direction, and the glass keeps its MESH normal for refraction wherever the
section is not round, because the analytic profile normal knows nothing about flat
faces. The cylindrical projection still runs on the angle, so a moulded pattern on a
square bottle is a little denser at the corners; at these sizes it reads as moulded
glass, not as a stretch.

`BottleShapeGen` (`OTT Labs > Liquids > Rebuild Bottle Shapes`, or
`BottleShapeGen.BuildAll()` / `Build("Gourd")` through `editor/invoke_static`) makes,
per shape, from one radius function of height plus a few crease heights:

- `Meshes/<Shape> Glass.asset`: the outer surface lathed at 1.5 mm ring spacing (64
  segments, 96 for a square one), a flat base, a flared lip with a recessed window
  that closes the mouth, and a CORK: a plug down the bore and a head standing 14 mm
  proud of the lip, tagged in UV2 exactly like the crown cap, so `_CapOff` collapses
  it and an opened bottle has visibly lost its stopper. `_CapIsCork` 1 shades the
  tagged geometry as cork in the crown pass (matt bark, the neck band's recipe, with
  the grain planar on the top disc where the angle degenerates) instead of as steel.
- `Meshes/<Shape> Liquid.asset`: the same profile inset by the 2.5 mm wall, closed
  at the 4 mm floor and at the mouth, so the pour can run to the lip on its side.
- `Textures/Profile <Shape>.asset`: the profile texture above.
- The numbers to put on both materials, returned as one JSON line: `_BoundsY`
  (floor, lip, largest cavity radius), `_ProjectY` (0, top of the stopper), and the
  capsule collider's radius and height.

The six shapes, after the vintage bottles in the reference the user gave (all corked,
150 to 166 mm tall with the stopper, pale green glass unless said otherwise, no paper,
the decoration moulded into the normal map by `BottleTextureGen.py --shape all`):

| Key | Bottle | Profile | Section | Moulded pattern | Pour |
|---|---|---|---|---|---|
| `Gourd` | Moonwell Gourd | three spheres stacked, 31 / 25 / 19 mm, waists softened by a smooth max | round | none | Glow Tonic (glass `_LiquidGlow` 0.8, bloom) |
| `Spire` | Whalegate Spire | a 30 mm pedestal and a cone from 27 mm to the 9 mm neck over 110 mm | round | a band of scales, a band of small dots | Isle Brut |
| `Hobnail` | Isle Hobnail | an ellipsoid 29 x 62 mm standing on its wider end | round | staggered hobnail domes, 30 round, 13 rows | Isle Cider |
| `Quilted` | Otter Quilted | 21 mm half-width body, shoulder to the neck over 14 mm | superellipse 8, to 2 over the shoulder | diamond quilting with a plain recessed panel on the front | Otter Malt, smoky clear glass |
| `Onion` | Moonwater Onion | a tapered body, a quarter-ellipse shoulder, a 17 mm ball on the neck | round | 24 flutes on the body, hobnail on the ball | Isle Red (worn) |
| `Turban` | Salt House Turban | a flattened dome 31 x 22 mm, a 16 mm drum, a ridged 13 mm band, a long neck | round | 22 gadroons on the dome, 5 rings on the band | Isle Cola, cobalt glass |

The materials are `<Key> Glass` (from Wine Glass Worn: cork colour, moderate wear,
no foil, no heel knurl, `_CapOff` 0 so the stopper shows on the shelf) and
`<Key> Liquid` (a copy of the paired drink with the profile, the bounds and heads
scaled down for a bottle two thirds the size; the shapes ship SEALED, so a shake
fizzes them and Use pops the cork). Prefabs are `Prefabs/<Bottle>.prefab`, the shelf
has them in a third row behind the drinks, and the rig has rows 16 to 21.

Pattern maps come from `SHAPES` in the generator: `flutes` (n round), `rings`, `dots`
and `scales` (nu round, rows, staggered), `quilt` (nu, nv, an optional recessed
`panel`), each over a v band with eased edges, every count a whole number round the
bottle so the relief meets itself at the seam. Add a shape by adding its radius
function to `BottleShapeGen.Shapes()`, its patterns to `SHAPES`, building both, and
duplicating a material pair with the returned numbers.

Two things the profile does not change: fill is still a HEIGHT fraction of the
cavity upright on the package's bottles (a gourd at fill 0.5 is half way up, not half
full by volume; tilted, the plane keeps that volume, see "The level climbed the neck"
below; a bottle of your own can count by volume, see Your own bottle), and
`VesselExit` still solves a chord against the local radius, so the transport through
a waist is a little short, which on a 2.5 mm wall no one will see.

### A section can be flat, too

The profile's fourth channel is the section's ASPECT, the z half width over the x
one: the section is |x/R|^n + |z/(kR)|^n = 1, and `VesselShape(xz, n, k)` returns
how far out the wall is in a direction relative to R, so a hip flask is a superellipse
of exponent 5 and aspect 0.42 that goes to 2 and 1 across its shoulder. The cavity's
aspect is not the glass's: the wall is inset in z as well as in x, so the generator
hands the shaders `(k r - wall) / (r - wall)`. The glass takes the mesh normal for
refraction below aspect 0.98 the way it does above exponent 2, and the cylindrical
projection puts u 0.5 on +x, which on a flask is the narrow edge: its material turns
the print onto the flat face with `_LabelRotate` -90, and the driver carries that to
the pour with the label.

### A low tier, because a lathe has no sense of proportion

A fixed 1.5 mm ladder of 64 to 96 segment rings is what the profile says, not what the
bottle needs: it spends 160 rings on the Scotch's straight body, which one band would
have drawn, and 12 772 vertices on a decanter that is 33 mm wide. Every shape therefore
also builds `Meshes/<Shape> Glass Low.asset` and `Meshes/<Shape> Liquid Low.asset`,
same profile, same creases, same UV2 cork tag, 8 to 19 times fewer vertices:

| Key | Glass | Liquid | Key | Glass | Liquid |
|---|---|---|---|---|---|
| `Gourd` | 7300 -> 1132 | 6530 -> 842 | `Decanter` | 12772 -> 964 | 11714 -> 642 |
| `Spire` | 7428 -> 580 | 6658 -> 314 | `Scotch` | 12484 -> 928 | 11778 -> 618 |
| `Hobnail` | 6660 -> 604 | 5954 -> 338 | `Flask` | 9796 -> 1028 | 8546 -> 610 |
| `Quilted` | 10468 -> 868 | 9122 -> 482 | `Dumpy` | 8452 -> 784 | 7682 -> 496 |
| `Onion` | 7108 -> 892 | 6210 -> 578 | `Turban` | 7812 -> 844 | 7106 -> 554 |

Two things change, and both are error driven rather than fixed:

- Rings go where the profile BENDS. The generator takes the longest run whose straight
  band still tracks the real surface to within `LowTol`, a quarter of a millimetre,
  measured on the section at the axis, the diagonal and the side so a shoulder that
  squares off or flattens is sampled as closely as one that only narrows. A cylindrical
  body collapses to one band and the saving is spent on the shoulder. Crease heights
  are landed on, never stepped over, so every hard edge survives.
- Section samples go where the section TURNS. Sampling a superellipse of exponent 8 at
  32 even angles cuts its corners off and the bottle reads as an octagon, so the low
  tier picks its angles by arc length plus half the turning, which pulls samples into
  the corners of the Quilted and the Decanter and into the ends of the Flask's oval.
  One table serves every ring of a shape, so rings whose section changes with height
  still meet quad for quad. A round shape samples evenly, as before.

The segment count per shape is `lowSeg`: 24 by default, 26 to 28 for the two big round
spirits and 32 for the three that are not round. It is set against the ring tolerance,
so the chord error round the section lands at the same quarter millimetre.

The low meshes are a SKIN of the same profile, not a shape of their own. They share the
shape's `Profile <Shape>.asset` and every material number, because the full tier is what
computes them and the low tier is forbidden to move `_BoundsY.z`: the shaders keep
solving against the true analytic radius, and the polygon is inscribed inside it, so the
pour can only ever clip short of the wall rather than through it. Glass and cavity use
the same angle table and the same segment count, so the pour cannot poke out between two
vertices either. Colliders are capsules and do not care.

Both sides ship them as prefabs. `BottleLowPrefabGen` (`OTT Labs > Liquids > Rebuild Low
Poly Prefabs`) walks `Prefabs/` and `Avatar/Prefabs/`, and for every bottle whose meshes
have a low tier it saves a prefab VARIANT with the two mesh references swapped and
nothing else touched: ten world pickups `Prefabs/<Bottle> Low.prefab` and ten avatar
props `Avatar/Prefabs/OTT Bottle - <Bottle> Low.prefab`. A variant rather than a copy, so
the materials, the collider, the driver, the sync child and the whole VRCFury rig keep
coming from the bottle they were authored on and a fix to the original reaches the cheap
one for free. The nine beer-shaped bottles have no low tier and get no variant.

`OTT Labs > Liquids > Verify Low Poly Prefabs` walks each variant against its original
component for component and field for field, and reports any reference the original holds
and the variant does not. Prefab variants of prefabs carrying UdonSharp or VRCFury
components are exactly where serialized references go missing quietly, so the check is
not academic: run it after regenerating.

Regenerating the AVATAR half needs VRCFury loadable in whatever project you run it in, or
its components cannot be instantiated. The generator refuses rather than saving a stripped
prefab, and the verifier says "not checkable here" rather than reporting every field as
lost, so a world project without VRCFury simply does the world half. Two things to know
before installing VRCFury into a world project to get the other half: it moves `Assets/XR`
into a generated `Packages/com.vrcfury.temp` and turns on Enter Play Mode Options in
`EditorSettings`, both of which want putting back afterwards; and the two package copies
are only interchangeable below `Avatar/` if their GUIDs agree, which for an install made
from a release zip they may not, so a variant built against one copy's base prefabs cannot
simply be dropped into the other.

A `LODGroup` is still nobody's default here. Swapping the prefab is the whole decision
for a bottle that is only ever seen across a room, and two renderers plus two GrabPasses
per LOD level is not a trade the shelf needs.

## Whisky: still spirits, and the bottles they come in

Whisky does not foam. A shaken spirit beads for a second and is clear again; it has
no head, nothing soaks below its waterline, nothing clings to the glass above it and
no bubbles rise through it. So every whisky liquid carries the same set, and so do
the two malts that were on the shelf before (`Malt Liquid Worn`, `Quilted Liquid`,
which had kept half a millimetre of head): `_FoamHeight` 0, `_FoamHeightAgit` 0,
`_FoamWidth` 0.0002 (the soak's smoothstep has a floor, but 0.2 mm is nothing and
keeps clear of it), `_FoamWidthAgit` 0, `_FoamCling` 0, `_FoamResidual` 0,
`_Carbonation` 0, `_OpenFizz` 0, `_BubbleStrength` 0, `_Sediment` 0, `_Turbidity` 0.
What is left is the pour, its meniscus and its ripple, which is what a glass of
whisky has. The colours are long transmit distances and low scatter, because a
spirit is clear: light crosses the whole bottle and comes out coloured, it does not
milk.

Zero was not enough on its own. The wall band above the live line was drawn a full
head THICK whatever the head was (the thickness only ever varied below the still
level), and the dip of a slosh had been set to the band's full thickness to cure the
horizon, so a shaken whisky threw up foam wherever the slosh reached. Both now scale
by what the material can foam at all, `saturate((_FoamHeight + _FoamHeightAgit) /
0.5 mm)`: 1 for every drink that has a head, 0 for a still spirit, and every existing
bottle is untouched. Where it is 0 the same wall gets a FILM instead: the glass the
slosh reached stays wet and drains back in streaks, the legs of a swirled whisky.
Transparent, so the pour behind it shows through tinted a shade, a sheen where the
film faces the light, streaked by the bubble noise read through the wall unwrap
stretched along the bottle. It drains on its own clock: `_LegsDrain`
off the last agitation stamp, with the wet mark receding toward the line as it goes,
because the slosh envelope it sits under is kept up by every twitch of the hand and
was far too slow a clock for it. The residue lace was the last foam standing: its
thickness came from the residue constants alone, so a shaken whisky laced its wall
with foam it never had; it takes the same gate now.

The last "foam" on a whisky was not foam and not the liquid: it was the GLASS. The
four whisky glasses had been given a near-white `_GlassTint`, and that colour is what
the grime and the fresnel composite over everything inside: `glass = tint + refl *
fres` at an alpha of `_GlassTint.a + fres + wear * 0.12 + smudge * 0.35 + scratch *
0.3`, so a white tint turns every smudge and every grazing angle into a milky veil,
and a dark pour seen at a grazing angle from below became a light grey haze with the
surface's meniscus as its rim. Hiding the glass renderer showed the liquid black, as
it should be. Clear glass keeps the tint MID GREY, the way the beer glasses do
(`#6A6A6A` at alpha 0): the veil is then a faint grime, and the brightness of glass
comes from its reflections, not from its tint. Coloured glass (the shapes, at alpha
0.06 to 0.12) is a deliberate veil in the glass's colour.

The surface disc used to be backed by a flat `_ColorDeep`, which on a beer nobody sees
(a 15 cm column transmits nothing) and on a clear spirit is an opaque pool floating in
a see-through pour. It takes the walls' backdrop now: from above, the refracted ray is
run to the far wall with `VesselExit`, that exit is projected into the grab and the
sample handed to `LiquidRadiance` as the backdrop, so the pour's depth still tints it;
from below, the ray refracted out through the surface is run through the air pocket
to the glass and the grab sampled there, the room beyond rather than the baked probe.
Mirrors and `_SeeThrough` 0 keep the cube. `_LegsDrain` defaults to 4 per second and the
non-beers carry 6; it is the "Legs Drain Rate" slider on each liquid's material.

A clear spirit is CLEAR: the whiskies had inherited the malt's scatter density and side
light, and in-scatter at that strength against a bright sky reads as oil. They run at
`_ScatterDensity` 0.25, `_SideLight` 0.4, transmit distances of 50 to 120 mm, and the
surface at `_SurfaceGloss` 0.45 with `_ReflectStrength` 0.12, because the disc's
mirror term reflects the baked probe, and at a grazing angle a full-strength probe
of a sunset sky is a sheet of orange over the pour. `VesselExit` is bisected on the
section's own implicit form now (ten steps, the profile read at the ray's height, a
2% tolerance for a start point a hair outside the wall), which the flask needed: the
cylinder-of-the-local-radius solve ran its chord through the thin side out to twice
the flask's thickness. One thing no material can fix: the grab holds what was drawn
before queue 2501, so a bottle held against a transparent-queue surface (the sea)
shows the sky through the pour, not the sea. Against anything opaque it is right.

And the last dark thing on a clear flask: the far wall ABOVE the liquid line. That
strip of the far glass belongs to the foam band, and behind whatever the band leaves
uncovered the surface pass painted `_ColorDeep`, which a beer never shows through its
head and a still spirit shows as an opaque bar along its surface. The far wall takes
the see-through backdrop there now, unconditionally, the way the residue already did.

The film's streaks run down GRAVITY, whichever way the bottle is held: they are read
in a wall frame of the horizontal tangent and the still up, not the bottle's own
unwrap, which ran the legs sideways along a bottle on its side. And the wet mark is
the whole band top, the slosh envelope plus the splash the agitation throws up
(`_FoamCling`, 30 mm on the still spirits, ragged by the wall noise), so a shake
straight along the axis, which sloshes nothing, wets the wall too. Knobs: `_LegsDrain`
(how fast it goes), `_FoamCling` (how far up a shake splashes), `_LegsTint` (how much
of the pour's colour the film carries, 0.12) and `_LegsSheen` (its grazing reflection,
0.15), and in the film block of the body pass the streak scale (`_FoamTexScale * 0.6`)
and threshold (0.34). The film is thin on purpose: a few hundredths of a millimetre of
spirit on the glass, so it barely tints what is behind it and reads mostly as a sheen.

**The band above the line was shaded as a full column of pour.** The wall between the
live line and the band top is drawn by the body pass, and its transport took the chord
from the wall point for the whole vessel: right for a point under the liquid, but a
point above it is in AIR, and the ray is in the liquid only from where it crosses the
plane going down. Every ray that ran level or slightly upward, which is most of them
on a bottle lying on its side seen from beside it, therefore painted the air gap as
liquid up to the curd-shaped band top: liquid-coloured blobs standing above the line
of a shaken whisky, coming and going with each swing. `LiquidRadiance` now starts the
chord at the plane crossing for a point above the pour and takes no chord at all when
the ray never comes down to it, so the band shows the room, or the pour behind the gap,
with the film over it.

Four whiskies on four shapes of their own, all worn, corked, real sizes, with a FRONT
label rather than a band (the paper stops at the sides, `paper_u`, and the artwork
narrows to the face it sits on, `front_half`, which scales the arc and the emblem
with it; the small lines shrink to the frame like the title does):

| Shape | Bottle | Profile | Label | Pour |
|---|---|---|---|---|
| `Decanter` | Wallfoot Bourbon | 66 mm square body with a heavy base, superellipse 8 rounding to 2 over a 22 mm shoulder, a wide 13 mm neck; cut-glass quilting under the paper | on the front face, u 0.39 to 0.61, artwork half width 100 px | deep amber red, 50 mm transmit |
| `Scotch` | Moonhorn Peat | the tall round bottle: 74 mm body, quarter-ellipse shoulders over 40 mm, 13.5 mm neck, 279 mm with the cork | front, u 0.33 to 0.67 | pale gold, 80 mm transmit |
| `Dumpy` | Salt House Rye | a squat round bottle, 84 mm body, a rounded shoulder | front, u 0.32 to 0.68, black paper with cream print | dark mahogany, 35 mm transmit |
| `Flask` | Whalegate Flask | a hip flask, 96 x 40 mm, exponent 5 and aspect 0.42 into a round 10 mm neck | on the flat face (`_LabelRotate` -90), u 0.35 to 0.65, half width 120 px | light amber, 60 mm transmit |

Brands on a shape name it (`shape` in `BRANDS`): the band is then given in the
shape's own v, and `build_normal` bakes the shape's moulded pattern under the paper
(masked by the label's coverage) instead of the longneck's heel and neck rings. The
materials are `<Suffix> Glass` / `<Suffix> Liquid` (Bourbon, Peat, Rye, Blend),
the prefabs carry the bottle names, the shelf has the four in a row in FRONT of the
worn bottles with the labels to the open side, and the rig has rows 22 to 25.

## Glowing liquids

A pour can emit. `_GlowColor` (HDR) times `_Glow` is the emission per unit length,
and `LiquidRadiance` adds it along the chord the same way it adds the in-scatter:
`GlowLight() * (1 - exp(-sigmaT * C))`, so a thin lip of it glows faintly and a deep
column saturates like the absorption does. There is no separate emission pass and no
extra cost when `_Glow` is 0 (one multiply-add per sample).

Three more places see it, or the glow would look painted on:

- `SurfaceLight` (what the foam and the meniscus are lit by) adds half the glow, so
  the head sitting on a glowing pour is lit from below by it.
- The eye-inside-the-liquid colour and the far-wall colour add it, so looking through
  the neck of a glowing bottle does not show a dark hole.
- The GLASS has its own glow band under the waterline (`_LiquidGlow`,
  `_LiquidGlowColor`, `_LiquidGlowFalloff`), which is how the wall of the bottle picks
  up the pour's colour. The driver hands the glass `_ScatterColor` for that as before,
  but when the liquid's `_Glow` is above zero it hands `_GlowColor` instead, so the wall
  glows in the same colour as the pour, and a `_LabelBacklight` lights the paper from
  behind.

`Glow Tonic` is the worked example: `_GlowColor` (0.3, 1.5, 1.25) at `_Glow` 1.2,
`_Bloom` on both materials (`_BloomIntensity` 1.5) so the HDR bloom picks it up, glass
`_LiquidGlow` 1.5 and `_LabelBacklight` 0.5. Turn `_Bloom` off and the same values
clamp to LDR and still read as a lit drink, just without the halo.

## Prefabs

Since 2.0 the package ships twenty-four bottles, and every one of them three ways:

| Prefab | Label | Glass |
|---|---|---|
| `<Drink>` | its generic label, clean | the bottle's own wear |
| `<Drink> Unlabeled` | none: bare glass, and on the lathed shapes the moulded relief | the same |
| `<Drink> Worn` | the same label abraded, stained and torn to pieces | heavier wear, a crinkled capsule where there is one |

The drinks: `Lager`, `White Ale`, `Amber Ale`, `Stout`, `Cider`, `Cola`, `Lemon Soda` and
`Glow Tonic` on the crown-capped longneck; `Red Wine`, `White Wine`, `Rose`,
`Federweisser`, `Brut` and `Malt Whisky` on the corked one; `Bourbon`, `Peated Malt`,
`Blended Whisky` and `Rye` on the four whisky shapes; and the six vintage shapes as
`Gourd`, `Spire`, `Hobnail`, `Quilted`, `Onion` and `Turban`, each with the pour it
always had (a glow tonic, a brut, a cider, a malt, a red, a cola) and, new in 2.0, a
small front label on the plainest stretch of its profile. Every lathed bottle has a
`<Prefab> Low` variant beside each of its three (see A low tier); the longnecks are
cheap already. That is 72 prefabs plus 30 Low variants, and the same again under
`Avatar/` (see Avatars).

The labels carry no brand, place or crest: a drink name, a style line, strength and
volume, and an emblem of the drink itself (hops, grapes, a cask, an apple, bubbles, a
lemon, a sparkle), printed in the paper and ink each bottle's island original was
tuned with, so the bottles look as they did with something else written on them.

Each prefab is the complete pickup: root with CapsuleCollider, Rigidbody, VRC Pickup,
VRC ObjectSync and the driver (`_syncMethod` Continuous, which the network events
need), the `Beer Bottle Glass` and `Beer Bottle Liquid` renderers on the variant's
materials, the `Liquid Sync` child (Manual) and the drink audio. Drop one into a scene
and it works. They ship SEALED (`startOpened` off, `fillFraction` at the drink's own
level: 0.75 for the beers, 0.8 for the wines, 0.5 for the flask...): Use pops the cap or
pulls the cork, a shake fizzes it. Set `fillFraction` and `startOpened` on the driver
for anything else. The materials sample the reflection probe the bottle stands in
(`_EnvProbe` on, see Avatars), so they need no cubemap; for a baked cubemap of your
own, assign it as `_EnvCube` on both materials of a pair and turn `_EnvProbe` off.

Three of each bottle's assets are MASTERS, the rest are made from them. The master
is the clean-labelled one: `Prefabs/<Drink>.prefab`, `Materials/<Drink> Glass.mat`
and `Materials/<Drink> Liquid.mat`. Edit those in Unity as you like (the pour, the
glass tint, the collider); `Liquids Tools/Generators/BottleSetGen.py` then rewrites
everything derived from them in place, with the GUIDs they had: the `Unlabeled` and
`Worn` materials (label and normal swapped, wear set), the `Unlabeled` and `Worn`
prefabs (materials swapped), every `Low` variant, and the whole avatar set. Do not
edit a derived asset by hand; it will not survive the next run. The labels themselves
come from `BottleTextureGen.py` (the `GENERIC` table: name, emblem, the five lines of
print, the band and front-label geometry per bottle, the clean and the worn damage),
which `BottleSetGen.py` runs first unless told `--no-textures`.

The older `Testing/Rig/*.prefab` assets in the world project still carry Manual sync
on their roots from before the driver moved to `NoVariableSync`; instances of those
need `_syncMethod` set to Continuous, the `Prefabs/` ones do not.

## Your own label: the PSD template

`Textures/Bottle Label Template.psd` is the empty label. It is a plain layered 8-bit
PSD (written by `BottleTextureGen.py --template`, no Photoshop involved), so
Photoshop, GIMP, Krita, Affinity and Paint.NET all open it with its layers, and Unity
imports it as a texture directly: there is no export step. Layers, top to bottom:

| Layer | As shipped | What it is |
|---|---|---|
| `Guides (show while painting, hide before saving)` | hidden | The beer body and neck bands, the wine body band, the front-facing third, the mould seams, the heel and neck rings, and the u/v legend |
| `Sample - Lager label (hidden)` | hidden | The package's clean Lager label, to trace or to replace |
| `Paper - beer bands (paint here)` | visible | Empty paper on the beer's two bands |
| `Paper - wine band (hidden)` | hidden | Empty paper on the wine's taller, lower band |

The unwrap is the shader's cylindrical projection, not the mesh's UVs: u runs once
round the bottle with the seam at the back (it wraps, so anything crossing the left
edge continues on the right), v runs from the base (0) to the lip (1); on a lathed
shape v spans the full height including the stopper, and its labels are front labels
between u 0.35 and 0.65. Alpha is paper coverage, so 0 is bare glass: erase the paper
where there is none, and keep the print fully opaque (a translucent brush punches a
hole in the label, see `ink()`).

Turn the guides on, paint on the paper (or a shape of your own), turn the guides off,
and save the PSD into your project. Unity reads the flattened image, which is whatever
is visible when you save: the file as shipped flattens to the empty beer paper alone,
so dropped in untouched it is already a blank label. Then duplicate a material pair,
assign your file as `_LabelTex` on both the glass and the liquid, and drop a prefab
on the new pair (or set the two materials on an existing instance's renderers). Import
settings that matter: sRGB on, alpha is transparency on, wrap V clamp, aniso 16, the
same as the labels beside it. The normal map is optional: without one of your own the
glass keeps the paper edge of the label it had; for a normal that follows YOUR paper,
and for the ageing pass, the generator's `--from` takes any RGBA image on this unwrap
(`python BottleTextureGen.py --from "My Label.png" --suffix " Mine" --damage 0.85 --tear 0.6`
writes `Bottle Label Mine.png` and `Bottle Glass Normal Mine.png`; both damages 0 for
a clean label), which then goes on as `_BumpMap` on the glass, imported as a normal
map with wrap V clamp.

## The package repo

The `Liquids` folder is its own git repository and a VPM package,
`de.ott-labs.ott-bottleshader` (OTT-Labs/OTT-Bottleshader on git.ott-labs.de), pulled
into this world as a submodule at `Assets/OTT Labs/Liquids` like the other OTT Labs
packages. It declares no VPM dependency (since 1.1.0; see Avatars for how the UdonSharp
driver gets by without one). The generators, and the fonts they print with, live in
the world project (`Liquids Tools/Generators/`, Pillow and numpy; `--brands` writes
into the package's `Brands/`): the package holds only what a consumer gets. Release
like the siblings: bump `version` in
`package.json`, commit, tag `vX.Y.Z`, push the tag; the Forgejo workflow builds the zip,
creates the release and uploads to the `ott-labs` bucket, and the OTT Labs listing picks
it up on its hourly sync.

## Avatars

Since 1.1.0 the package installs in an avatar project: it declares no VPM dependency any
more, and the three UdonSharp scripts in `Udon/` are wrapped in `#if UDONSHARP`, a
scripting define the Worlds SDK adds to the project and the Avatars SDK does not, so
they compile to nothing there and the shaders, meshes, textures and materials are all
usable. Since 1.6.1 they compile into their own assembly, `OttLabs.BottleShader.Udon`, whose
asmdef carries the same `UDONSHARP` define constraint, so an avatar project skips it
entirely. The `Udon/*.asset` program assets and the world prefabs show missing scripts in
an avatar project, which is harmless. Two shader features exist for it:

- `_EnvProbe` (both shaders): on, the shaders sample `unity_SpecCube0`, the reflection
  probe the renderer is lit by, decoded with that probe's HDR settings, instead of
  `_EnvCube`. An avatar has no cubemap of the world it will stand in, and a world's own
  probe is what its bottles should be seeing anyway; the world materials keep `_EnvCube`
  (the baked probe) because the probe blend a moving pickup gets is not always the room
  it is in. One `UNITY_BRANCH` on a material float, one sample either way.
- `VRCFallback = Hidden` in both SubShaders' tags: with the shader blocked by a viewer's
  safety settings, VRChat draws nothing rather than the Standard fallback it would pick
  from the RenderType, which for these materials is a white blob. Worlds ignore the tag.

Nothing on an avatar can stamp an epoch, so the script-driven state runs in a **direct
mode** there: `_AgitationEpoch` 0 and `_AgitationDecay` 0 make `AgitationNow()` hand back
`_AgitationAmp` unchanged (the epoch test passes from the first frame, the decay is
`exp(0)`), `_FizzSettle` 0 does the same for `Fizz()`, and `_FoamSettle` 0 switches the
head's settling envelope off (nothing would ever restamp it). An animator then drives
`_AgitationAmp` directly (a PhysBone accelerometer for shaking, a clip for the pop on
opening), `_Fill` from a
radial that a contact receiver on the lip (the avatar's own Head sender) drains through
parameter drivers, which is the drinking, `_Opened` and `_CapOff` from a toggle. The slosh has no
such mode: its state is an oscillator advanced from its epoch, and nothing on an avatar
produces the two-axis slope that would feed a direct one (a PhysBone gives an angle, not a
direction), so an avatar bottle's surface follows gravity instantly. The VRCFury
prefabs that do all this ship in `Avatar/` (since 1.2.0): one per bottle and label
state, with a `Mouth` contact receiver that drinks it, documented in `Avatar/README.md`. In a world project they
show missing VRCFury scripts, which is harmless; nothing there references them.

## Your own bottle

The package's bottles are lathed by tooling that stays in the world project, so a
bottle of your own (modelled in Blender, bought, traced from a photo) gets its profile
texture baked from its mesh instead: `OTT Labs > Bottle Shader > Profile from Mesh`
(since 2.0) does that and sets the pair of materials up for it. Select the bottle,
open the window, Take from Selection, Check, then Bake and Apply.

What the meshes have to be:

- **Two renderers in one object space.** The glass (its outer surface, a `Bottle
  Glass` material) and the cavity (the liquid's volume, a `Bottle Liquid` material),
  two MeshRenderers with the same position, rotation and scale, usually two children
  of the bottle root at identity. Both shaders solve the liquid surface in their own
  object space from the same numbers.
- **The axis is the object's +Y, and the cavity is centred on it.** The shaders take
  the Y axis as the cavity's centre line in everything (the bounding cylinder, the
  profile, every wall test). A cavity off the axis, by 1.6 mm in the neck of one
  user's beer bottle, comes closer to the glass on one side than the profile says,
  and where it touches the glass the two surfaces fight for depth and the glass shows
  a pattern. The tool reports the largest offset and the closest the cavity comes to
  the glass at any height and in any direction.
- **The cavity sits inside the glass by the wall**, closed at the floor and at the
  mouth, normals outward (see Setup for why the inset is the wall you see).
- **Real size in metres, scale 1.** Object units are read as metres for the cavity
  (the profile, `_BoundsY`, `_GlassThickness`, the foam's relief and the ripples),
  and the head, the foam's soak, the meniscus and the bubbles are sized in world
  metres. A bottle modelled at another size and scaled into place gets foam and
  bubbles sized for a real one on a vessel of another size, and a value tuned on the
  package's 0.24 m bottles does not carry over to it. Model it at the size it is shown
  at and keep its transforms (an avatar's armature included) at scale 1; the tool
  warns about any other scale and about sizes no hand holds.
- **A stopper is tagged, or `_HasCap` is off.** A crown cap or cork that comes off is
  part of the glass mesh, tagged uv2.x = 1 (TEXCOORD1) on its vertices and 0 on all
  others (see The crown cap). A mesh with no such tag needs **Stopper in the Mesh**
  (`_HasCap`) off, or what its TEXCOORD1 holds draws as crown and folds the glass away
  when the bottle opens. The tool sets it from the mesh: on for a clean 0/1 tag, off
  for no second UV channel or one that holds anything else.

What Bake and Apply does:

1. Slices the cavity 2048 times up Y and measures every slice: its area, its centroid
   and its half widths along X and Z, fitted as the section the shaders know: round,
   or a superellipse up to exponent 16 (square) and down to aspect 0.05 (a flat flask,
   wide side along X).
2. Bakes `_ProfileTex` from that, the profile row and the fill plane's volume table
   (see "The level climbed the neck"), 512 x 65 half float, into an asset beside the
   mesh. Never into the package, which an update replaces.
3. Writes `_BoundsY` (floor, top, widest radius), `_ProfileTex` and `_ProfileOn` 1 to
   both materials, and on the glass `_HasCap` from the mesh, `_ProjectY` to the glass
   mesh's base and top (the height the label, normal and wear maps are projected
   over), and, unless told not to, clears what is laid out for the package's bottles:
   the Glass Normal and Wear maps (the normal carries the package label's paper edge,
   which on another bottle reads as a dark vertical stripe) and the foil, knurl and
   cork bands (`_FoilBand`, `_HeelBand`, `_CorkBand`, v ranges of the package bottle's
   height). Since 2.0 the shader defaults of the foil and knurl bands are 0,0 as well,
   so a new material starts without them.

It will not touch the package's own materials: duplicate the pair first. Check reports
and changes nothing. From a script or the MCP:
`OTTLabs.Liquids.Editor.BottleProfileFromMesh.BakeAndApplyAt("Bottle/Liquid", "Bottle/Glass", "Assets/My Bottle Profile.asset", true, true, true)`
(liquid path, glass path, asset, fill by volume, label projection, clear the package's maps).

**Fill by volume.** The package's bottles count `_Fill` up the cavity's height
upright: a gourd at 0.5 is half way up, not half full. Their prefabs, avatar radials
and every scene built on them rely on that, so it stays. Profile from Mesh bakes a
VOLUME table instead unless told otherwise: `_Fill` is then the share of the drink,
0.5 is half of it, and a sip off the fill (the avatar's drink layer, a drinking
script) takes the same amount wherever the level stands, so the level runs down a
narrow neck quickly and slows in the body as it does in a real bottle. Tilted, the
table holds the volume either way. The choice lives in the texture both materials
share, so glass and liquid cannot disagree about it, and the shaders read both kinds
alike. A `_Fill` carried over from a package material keeps its number, which under
the volume rule stands lower in a narrow neck than it did.

Reported working on Unity 6 (6000.0.67f1) as well as on 2022.3.22f1.

## Setup

1. Author the liquid mesh: a watertight copy of the container's interior cavity,
   inset 1-2% from the glass wall. That inset IS the apparent wall thickness: the
   glass is a single surface, so the gap between the two silhouettes is the only
   wall there is, and a 12% inset on a 31 mm bottle reads as a 4 mm slab of glass.
   `BottleCapGen.SetLiquidRadius(r)` refits an existing cavity to a target radius
   (idempotent, Y untouched) and reports the `_BoundsY.z` and `_NeckRadius` to set
   on BOTH materials afterwards. Pivot ON the cavity axis, local +Y = container
   up, outward normals, uniform scale. Convex-ish cavities only (bottles, glasses,
   flasks; no mug handles).
2. Run `OTT Labs > Bottle Shader > Profile from Mesh` on the pair (see Your own
   bottle): it measures the cavity and writes `_BoundsY`, the profile and the fill
   plane's volume table to both materials. By hand instead: set `_BoundsY` on the
   liquid material to the cavity's object-space bounding
   cylinder: (y bottom, y top, radius). For a shouldered/necked bottle also set
   `_NeckStartY` (object Y where the shoulder taper begins), `_NeckY` (where the
   straight neck starts) and `_NeckRadius`, or the surface disc will draw wider
   than the neck. Model the liquid cavity shoulder as the matching linear cone.
   Assign an environment cubemap.
3. Hierarchy: pickup root (VRC_Pickup + Rigidbody + VRC ObjectSync) with the glass
   mesh and the liquid mesh as children. Put `BottleLiquidDriver` on the pickup
   root (OnPickup/OnDrop only fire there) and assign the liquid MeshRenderer.
   Add an empty child (`Liquid Sync`) with `BottleLiquidSync` on it, point its
   `driver` at the root's driver and the driver's `stateSync` at it. That child is
   the manually synced fill/opened state late joiners land on; it cannot sit on the
   root, because the SDK refuses to upload a manually synced behaviour on the same
   object as VRC ObjectSync. Without it the bottle still works, but a late joiner
   sees the authored state until the next change.
4. Several bottles can share one material; the driver writes per-renderer
   MaterialPropertyBlocks and the script-driven properties are declared instanced.

## Driving it from gameplay (drinking scripts)

The driver exposes the gameplay state; the slosh stays automatic.

| Member | Use |
|---|---|
| `_u_SetFillFraction(float)` | Set the level, 0 empty to 1 full |
| `_u_Drink(float)` | Take a sip: lower the level by that much, clamped at empty |
| `_u_SetOpened(bool)` | Open or close it. Opening pops a burst of fizz (`openFizzKick`) and keeps the bottle outgassing until closed |
| `Fill`, `Opened`, `Pouring` | Read the current state |

It also drinks itself, with no script at all. **Use (click) while holding pops the
crown cap; use it again and the bottle is corked and full.** Corking hands back a
fresh bottle rather than resealing a half-drunk one (`refillOnCork`, refilling to
whatever fill the prefab was authored with), which is what lets a world prop be
reused without anyone having to reset it. The pickup's `UseText` follows the cap, so
the prompt reads `Open` on a sealed bottle and `Cork` on an open one; both strings
are serialized fields.

**An opened bottle tilted past `drinkTiltDegrees` (55) pours.** The rate ramps from
nothing at the pour angle to `drinkRate` once it is well past horizontal, so a sip is
a tip rather than a switch, and pouring stirs `drinkFizz` into the agitation so the
head reacts instead of the level just sliding down. `drinkOnlyWhenHeld` is on by
default: an open bottle knocked over on a table emptying itself is physically right
but reads as a bug, so the drain wants a holder. Turn it off for a bottle that really
should empty lying down.

### The glug

`drinkAudio` is a looping glug that plays while the bottle pours, at a volume that
tracks the tip angle, so a careful sip is quieter than upending it. The clip is
`Audio/Bottle Drink Loop.wav`, a 1.62 s seamless loop cut from a CC0 BigSoundBank
recording of a beer being poured; `Audio/BottleAudioGen.py` re-downloads the source
and reproduces the edit, and `Audio/LICENSES.md` records the provenance. Only the
pour glugs are used: past about 3 s the source flattens into the head settling, which
loops as a hiss rather than as drinking.

**It is 3D, and the driver refuses to take the prefab's word for it.** `spatialBlend`
is forced to 1 at init, because an AudioSource left at the Unity default of 0 is
heard by the entire instance at full volume wherever the bottle actually is, and that
failure is invisible in the editor where you are standing next to it anyway. The
scene object carries a `VRCSpatialAudioSource` alongside it (`Far` 8 m, not the 40 m
default: a bottle should not carry across the island), which is what VRChat actually
spatialises with. Without one VRChat adds a default at runtime, so the component is
there to pin the falloff rather than to enable the effect.

The pour is decided on every client, and drained on every client. The decision that
it is pouring at all drives the glug and the fizz, and every client can make it from
state it already has (opened and fill are synced, the transform is synced by
`VRCObjectSync`); it has to, because gating it on ownership would play the glug on
the drinker's client alone while nobody else in the room hears a thing. Every client
also drains its own copy of the level, so it slides smoothly for everybody. The
owner's copy is the one that counts: it re-asserts itself through the synced state
every `pourSyncInterval` (0.5 s) and once more when the pour ends, and the others
snap to it by whatever tiny amount their own drain drifted. That is what makes a
manually synced value able to carry a continuous drain at all; left to the owner
alone, the other clients would step down in half-second jumps between packets.
It is driven from the existing ~12 Hz sample loop rather than a new one, and from
*outside* the moved/settled split in that loop, because a bottle held dead still at an
angle is exactly the case that pours and that branch is the one that goes dormant.
And it re-wakes the oscillator each tick it drains, because a pour is motion.

Opening, corking and any scripted fill change go out as a **NetworkCalling** event
(`ReceiveBottleState`), and the `[UdonSynced]` variables on the `BottleLiquidSync`
child are left as the late-joiner catch-up they are. That split is not stylistic. The
pop is a burst of agitation STAMPED at the moment of opening, and a client that only
sees the opened flag flip in a sync packet has no moment to stamp it at, so the bottle
used to pop for the drinker and silently change state for everybody else. Every
client now runs the same `_u_ApplyState`, so every client pops. The catch-up path
(`_u_ApplyCatchUp`, called from the child's `OnDeserialization`) deliberately does NOT
stamp it: it is the path a late joiner lands on, and a bottle opened minutes ago must
not pop again when the packet arrives.

The relay is validated. `ReceiveBottleState` is a public name on purpose - the `_`
prefix, not the access modifier, is what keeps a method off the network surface - so
it checks `NetworkCalling.CallingPlayer` against who is entitled to change this
bottle: the owner, or the player holding the pickup. Both are accepted because
ownership and hold state propagate on their own schedules and either can still be in
flight when the event lands; a caller who is neither is holding a different bottle,
or none. `maxEventsPerSecond: 5` caps the spam, which also means a drinking script
calling `_u_Drink` every frame will be throttled - the built-in pour does not go
through it, it drains `fillFraction` on every client and lets the owner's periodic
push through the synced state correct the others, precisely because a continuous
drain is not an event.

`OnPickupUseDown` is a real Udon entrypoint, verified against
`CompilerUdonInterface.IsUdonEventName` rather than assumed from the existence of the
`UdonSharpBehaviour` virtual: plenty of those virtuals are dead (`OnVideoPlay` is one)
and nothing warns you. Corking sends ONE event carrying both the closed flag and the
refilled level, because corking IS the refill: sent separately, a remote client sees a
corked empty bottle for a packet and then watches it fill itself.

**Sync is Manual, on a child.** The driver itself syncs no variables
(`BehaviourSyncMode.NoVariableSync`, which keeps `SendCustomNetworkEvent` working
where `None` would not): it has to be on the pickup root for `OnPickup`/`OnDrop` to
fire, `VRCObjectSync` is on that root, and the SDK's upload check refuses "Object Sync
cannot share an object with a manually synchronized Udon Behaviour". So the two
synced variables live in `BottleLiquidSync` on a `Liquid Sync` child, which is its own
network object: `_u_Push` takes ownership of the child, writes, and calls
`RequestSerialization` once, and its `OnDeserialization` hands the values to the
driver's `_u_ApplyCatchUp`. Nothing is sent on a timer any more; a packet goes out on
open, cork, a scripted fill change, twice a second while pouring, and once when the
pour ends. The root's UdonBehaviour reads Continuous in the inspector because that is
what UdonSharp assigns a variable-free behaviour next to ObjectSync, and it carries no
payload. That is also what keeps the relay legal: a network event, with or without
parameters, only needs the receiving behaviour's sync mode to be something other
than `None` (the client refuses to send to a `None` behaviour, which has no network
id), and the parameters ride on the event, not on synced variables. So
`NoVariableSync` is enough for `[NetworkCallable]` with parameters; nothing here has
to fall back to the legacy string events, and `Manual` is only ever needed where
`[UdonSynced]` variables live, which is the child. Verified against SDK 3.10.4's
`ClientSimNetworkCalling.cs` (which mirrors the client's checks) and the SDK docs;
with the driver on `NoVariableSync` the UdonSharp compile carries no sync warnings
and the world validation passes. A setter takes ownership of the root before writing, so whoever drinks is who
the relay accepts state from. Set `syncState` false if your own script already
handles the networking and you just want the local visual hook - that also silences
the relay and the push.

Gotcha when wiring by tool: an UdonBehaviour added through `AddUdonSharpComponent`
starts with `_syncMethod` Unknown, which the runtime resolves to Continuous from the
legacy `Reliable` flag, and UdonSharp only corrects it on its own editor pass. Set the
child's `_syncMethod` to Manual explicitly (the scene has it) or the catch-up silently
runs as continuous sync. Verified in play mode through the pickup's use event: opening
pushed `_opened` true and the fill to the child, corking pushed `_opened` false with
the refilled level, no errors.

## Tuning

- `_SloshOmega`/`_SloshDamp` live on the material and are read by the driver at
  init, so the two can never disagree. Physical first slosh mode for water is
  `omega^2 = g * (1.841 / R) * tanh(1.841 * h / R)`, ~18-23 rad/s for a 3-4 cm
  bottle; 12-16 reads better in VR.
- Kick gains (`kickAccel`, `kickTilt`) are signed and hand-tuned; flip signs if the
  slosh visibly leads instead of lags. Deadzones reject ObjectSync jitter on remote
  clients.
- `agitationThreshold` and `kickThreshold` set how much movement counts as movement
  at all. Both are soft knees, not gates: the threshold is subtracted and the
  remainder kept, so a real shake is barely damped while a nudge, or the constant
  wobble of simply carrying the bottle, lands on nothing. Raise them if the liquid
  looks twitchy in the hand, lower them if it feels dead. A hard gate instead of a
  knee would pop the moment a movement crossed it.
- Colour is authored as coefficients, not as a gradient. `_TransmitColor` is the
  colour left after `_TransmitDistance` metres, so shorten the distance or darken
  the colour to deepen the pour; `_ScatterColor` x `_ScatterDensity` sets how much
  light comes back out, and their ratio (the single-scattering albedo) is what
  decides whether a thin edge reads amber or blood-red. Raise `_ScatterStrength`
  and `_SideLight` together if the liquid is legible but too dark behind a tinted
  glass.
- The head's top is raised along the VIEW RAY, so it lands at a different xz, not
  just a different height. Anything asking "does the top still fit inside the vessel"
  has to test the raised hit itself (`onTop`); comparing the radius at the liquid
  plane against the radius above it compares two different points and tapers the
  head where nothing was wrong. Where the raised hit does not fit, the ray came in
  too shallow to see the top through the side of the glass, so no depth is raised
  and the fragment's own is kept.
- Anything derived from the head height for SHADING (`headMix`) must come from the
  head before any geometric clamping. Mixing on a clamped head unpaints the foam
  exactly where the clamp bites, which outlines the whole disc in liquid colour.
- If the fizz does not read, check `_BubbleScale` before `_BubbleStrength`: too fine
  a scale makes every bubble sub-pixel, which looks exactly like no bubbles at all.
- `_BubbleInner` (0.7) is how much of the fizz rises inside the pour rather than on
  the glass; it is subtle by design, since it is seen through the beer. Raise it for
  a pale, clear lager, drop it to 0 for a stout, where it cannot be seen anyway and
  the nine taps are wasted.
- If the head does not read, it is almost always brightness rather than geometry:
  raise `_FoamGain` or drop `_FoamLightInfluence` toward 0. Set `_FoamHeight` to 0
  for a still liquid (spirits, oil) and the whole head path degenerates back to the
  bare waterline.
- `_FoamDissolve` (5 s) is the time constant the foam a drained bottle keeps subsides
  on; the driver reads it at init. Longer for a stout, shorter for a lager.
- `_FoamMarchAcross` (0.3 cells) caps how far the FoamVolume march may travel ACROSS
  the surface: a grazing ray lies almost along the head, so its samples land on
  different rafts and their union covers the gaps between. The extinction is per
  step, so the cap costs dense foam nothing. The bubble and ripple textures import
  with 16x anisotropic filtering for the same grazing views.
- `_FoamClingLag` (1.5 s) is how long the line the residue is keyed to trails the real
  one, and `_FoamClingDrain` (2 s) how long the lace takes to break up after a move;
  the driver reads both at init like the slosh constants.
  Shorter for a thin wine head, longer for a stout. `_FoamResidueThick` (0.5) and
  `_FoamResidueLace` (0.35) are how much film a fresh residue is and how open it
  starts; if a shaken bottle reads as wearing slabs of foam, lower the first or raise
  the second. `_FoamUpPrev`/`_FoamUpEpoch` are script-driven (the rest line and when
  the pour last moved); set them on a material by hand only to stage the residue for
  a look, and put them back to (0,1,0) / -1.
- The underwater path is guarded by vessel SIZE, not just by the cavity test. That
  test is a cylinder, and the eye enters a 3 cm one simply by holding the bottle up
  to your face: the surface pass then paints the whole pour `_ColorDeep` and the
  bottle blinks dark as it moves. Only something you could get your head inside can
  be looked at from within. A dark flicker tied to how CLOSE the bottle is, rather
  than to the frame, is this and not the GrabPass.
- The far wall's LABEL is painted by the pour, not by the glass, above the line as
  well as through it. The label is opaque paper, but the glass draws its far pass
  after the pour has written depth, so it is ZTested away wherever the pour covers
  it, and on the grab path the near pass REPLACES the grab at alpha 1, a grab taken
  before either glass pass, so nothing the far pass draws ever reaches the eye; the
  pour's own grab was taken before any of the glass. Left alone, the beer showed
  whatever stood BEHIND the bottle straight through the print, and the empty part of
  the bottle showed no label at all: seen from the back, the print was there through
  the pour and gone above the line. `FarLabel` therefore samples `_LabelTex` at the
  point where the ray LEAVES the cavity, on the same cylindrical projection the glass
  uses, and puts the back of the paper there: in the body pass at the exit of the
  refracted chord, as the backdrop the transport then absorbs; in the surface pass on
  the far wall, under the head's far side and its residue, and on the BARE far wall
  above the band, which used to be clipped whole and is now kept wherever the paper
  covers (the rest still clips, so the room there stays the glass near pass's own,
  newer grab); at the exit of the ray refracted down through the disc; and at the
  exit of the ray refracted up out of the surface from below. It is dim
  (`_LabelBack`, what the sheet transmits) and it carries the print, because a thin
  sheet transmits through the ink too. The mirroring comes for free: the exit is on
  the far side, so the projection hands back that side's u. Three details are not
  optional. The mip is EXPLICIT (`_LabelBackBlur`) because the exit point jumps
  between neighbouring pixels wherever the chord does and `atan2` wraps at the back,
  so gradients here pick the smallest mip and smear the seam - and a little blur is
  wanted anyway for print seen through a couple of centimetres of beer. The `side`
  mask keeps it off exits on the floor or the mouth, where there is no label. And
  `_LabelTex` / `_LabelRotate` / `_ProjectY` are mirrored
  onto the pour from the GLASS material by the driver at init, so the two can never
  disagree about which print it is or where it is wrapped; the values on the liquid
  material are only there for the edit-mode preview.
- A bubble clinging to the wall is a POCKET OF GAS, and it refracts as one. The ray
  crossing it steps glass -> gas -> beer rather than glass -> beer, which is a much
  bigger index step (`_BubbleEta`), and the pocket is a spherical cap, so it works as
  a DIVERGING lens: what is behind a bubble is displaced further than what is behind
  the wall beside it, and past the critical angle the bubble goes mirror instead. The
  exit direction is blended toward the gas one by coverage (`_BubbleLens`), so it
  costs one `refract` and no second vessel solve. Offsetting the grab by the bubble's
  own normal, which is all `_BubbleRefract` does, only slides the backdrop about - it
  never changes the MEDIUM, and that is why the rings kept reading as decals printed
  on the glass however they were tinted.
- The lens FADES with magnification (`lensRes`, texels of the bubble field per
  pixel, fully on from about half a texel per pixel). Displacing the grab across a
  bubble's edge spreads whatever lies behind it, and behind it is an 8-bit grab of
  a smooth wall: its 1/255 steps, invisible at their own spacing, came out as
  nested contour lines curling round every bubble once a texel spanned pixels, and
  they crept with the rise. Found by toggling: the pattern needed both
  `_SeeThroughRefract` and `_BubbleLens`, and the relief did nothing to it (the gas
  bend is off the geometric normal, not the dome). A bubble a hand's width
  from the eye lenses nothing worth seeing; the glint already gives up on the same
  yardstick.

- Screen-space refraction follows the real refracted ray to where it LEAVES the pour
  and projects that back to the screen. Nudging the sample along the normal in screen
  space cannot lens, and a cylinder of liquid inverts what is behind it, so a nudge
  reads as a smear that looks wrong the moment the bottle is turned. The chord comes
  from the same analytic vessel solve the transport uses. `_SeeThroughRefract` blends
  0 straight through to 1 fully lensed.
- The liquid sits at queue 2501, not the 2490 it used to. Unity draws the SKYBOX
  after the opaque queue, so a GrabPass below 2500 captures the frame before the sky
  exists and is handed the camera's clear colour. The pour then goes BLACK wherever
  it is held against sky rather than against geometry, which reads as an intermittent
  dark flicker and looks like a grab reliability problem when it is really a queue
  problem. Above 2500 the grab has the sky in it. Still `ZWrite On` and unblended, so
  it keeps sorting like opaque geometry; only the queue's sort direction changes,
  which costs a depth-writing prop nothing. Any GrabPass that needs the sky has to be
  above 2500.
- The GrabPass behind `_SeeThrough` is UNNAMED, and that is the whole reason it is
  usable. A NAMED grab is copied only once per frame, by whichever object draws
  first, and every other camera that frame samples that single copy: with a mirror,
  or the editor's scene and game views both live, the pour samples a grab taken for
  a different view and blinks black. Unnamed costs a copy per camera rather than per
  frame, which is the right trade for one prop and correct in every view. Set
  `_SeeThrough` to 0 to fall back to the cubemap and pay nothing, at the cost of the
  pour no longer showing what is actually behind it.
- With `_SeeThrough` on, the body pass is still OPAQUE while being see-through. It
  composites a GrabPass (`_OTTLiquidGrab`, taken at the liquid's
  own queue so it holds the scene BEHIND the bottle) in as the backdrop, instead of
  the cubemap. Alpha-blending the liquid would have been the obvious route and it
  costs everything: the depth writes are what make this thing sort against mirrors,
  particles, avatars and dipped props by construction. Compositing keeps all of it.
- There is no separate opacity knob and there should not be. How much of the
  backdrop survives is `T = exp(-sigmaT * C)`, which the transport already computes
  from the real chord and the per-channel absorption, so a thin edge goes clear, a
  full width does not, and it stays consistent with the colour. To see through more,
  lighten `_TransmitColor` or lengthen `_TransmitDistance`.
- A GrabPass offset goes on AFTER the perspective divide. Adding it to `grabPos.xy`
  before dividing divides the offset by `w` as well, so it grows without bound as the
  bottle nears the eye, runs off the edge of the grab and wraps: the whole screen
  tiles inside the pour, and it changes with distance and angle. `saturate` on the
  final uv keeps the sample on screen at grazing angles too.
- Medium coefficients are sampled at the shaded point, not at the chord midpoint.
  The midpoint slides along the ray as the view turns, so the murk swims and reads
  as a pattern belonging to the camera rather than to the liquid.
- Two screen copies a frame now: `_OTTLiquidGrab` at 2490 and the glass's
  `_OTTBottleGrab` at 3010 (which includes the liquid, and is what glass refraction
  wants). Mirrors fall back to the cubemap on both, since grab ordering there is not
  something to rely on.

## Demo: Beer Bottle

A working example lives in the Cyrus Construct scene as "Beer Bottle" near the
spawn (8.0, -2.67, -80.0): procedural 0.24 m longneck (Meshes/), generated ripple
normal + bubble maps (Textures/), Beer Liquid + Beer Glass materials (Materials/)
using the world's baked reflection probe as `_EnvCube`, CapsuleCollider +
Rigidbody + VRCPickup + VRCObjectSync + BottleLiquidDriver (fill 0.75). Its
cavity numbers: `_BoundsY` (0.005, 0.228, 0.0272), `_NeckStartY` 0.126, `_NeckY`
0.196, `_NeckRadius` 0.0095.

## The test rig

`Testing/Bottle Test Rig.prefab` is five bottles in a row that hold the states this
shader is hard to catch in: everything here is gated on something (fizz, fill, head
height) and a sealed bottle at 0.75 shows almost none of it. Drop the prefab anywhere,
shoot it, delete it. The bottles are stripped of Rigidbody, VRCPickup, VRCObjectSync
and the driver, so they are pure visual props - they stay exactly where they are put
and nothing animates them.

| Station | Fill | Head | For |
|---|---|---|---|
| 01 Head Full | 0.55 | 0.012 | an intact raft |
| 02 Head Holes | 0.55 | 0.004 | the raft rupturing |
| 03 Head Gone | 0.55 | 0.0008 | bare surface, rim surviving |
| 04 Fizz | 0.55 | 0.006 | carbonation at 1: cling pockets and in-pour bubbles |
| 05 Dregs | 0.08 | 0.006 | waterline down on the cavity floor, the cap-projection case |

All five carry `Testing/No Label.png` as their `_LabelTex` - cream RGB at alpha 0, so
the whole body is bare glass and the pour is visible end to end instead of being hidden
behind the paper. All are `_Opened` 1, because the interesting effects are fizz-gated.

The materials are copied from the Otter pair rather than the base one, so they carry
every property the shader has grown; re-copy them after adding another.

## The foam rig: every variant in every state, driven, in play mode

The static test rig above stages MATERIAL states; it cannot show what the driver does.
`Bottle Foam Rig` (scene root, next to it in the sky at z -69) is the driven one: one
prefab per world bottle (`Testing/Rig/<variant>.prefab`, made from the scene objects
with their driver and `Liquid Sync` child intact), eight rows 1.2 m apart, Beer, Pale,
Worn, Otter, Red Wine, White Wine, Rose Wine, Feder, and six stations per row 0.3 m
apart. `BottleFoamRig` on the root collects every driver under it at the local join,
waits `startDelay` (2 s) for them to initialise, and stages each station by its name:

| Station | What happens |
|---|---|
| `1 Open` | opened, left standing: the fresh head |
| `2 Shake` | opened, wiggled for `shakeSeconds` (1.5 s, 4 cm, with a lean wobble): slosh, agitation, cling, residue |
| `3 Tilt` | opened, laid over to `tiltAngle` (55): head on a tilted pour, residue on the wall it left |
| `4 Lying` | opened, 90 degrees: the long head, the wall band along the bottle |
| `5 Empty` | opened, poured at `pourAngle` (110) for `pourSeconds` (5), stood up: the drink, then the leftover foam subsiding; its driver has `drinkOnlyWhenHeld` off |
| `6 Sealed` | shaken but never opened: what a sealed bottle does |

The rig has to be ACTIVE when play starts, because the bottles under it initialise on
the join like every other bottle; deactivate or delete it before an upload, since
forty-eight VRCObjectSyncs are not something to ship. Every station is kinematic so
nothing falls. `_u_Run` restages it (a running rig ignores the call), `_u_Stop` ends the
staging loop.

**Looking at it.** The scene view works in play mode once the Scene window has been
brought forward (`editor/window_open {"typeName":"scene"}`); the ortho-then-perspective
`scene_view/set` recipe then frames a row from the -Z side at pitch 16 to 25, size 0.3,
in two halves (pivot x 14.1 for stations 1-3, 15.0 for 4-6). Rows are 1.2 m apart
precisely so that the row in front of the camera is behind it: at 0.35 m it filled the
foreground. `editor/screenshot` with `isolate` on a station's `Beer Bottle Liquid` and
`frame: true` gives the liquid alone from +Z, which is the quickest way to see where
foam actually sits; disable a station's `Beer Bottle Glass` renderer in play mode to
get the same through the scene view from any angle. The player joins a few seconds
after `play_start` returns, so captures before about eight seconds show unstaged
bottles.

**What the first run found.** Two things, neither in the shaders' foam logic:

- The three wines still carried the old soak, `_FoamWidth` 0.004 and `_FoamWidthAgit`
  0.02, so a wine that had been handled wore two centimetres of curd under its line,
  which on a bottle lying down is a band the length of the pour. That was the "white
  ale showing foam below the liquid level": the Isle White. They are 0.0004 / 0.002
  now, the beers' proportion on a smaller head.
- The glass wall's slab refraction could copy the crown onto the wall just under the
  line at grazing angles, because a few millimetres of sideways sample is enough when
  the wall sits right in front of the head. The first fix switched a sample that
  would cross the waterline to the straight one, and that drew a strip of its own;
  see the next section for what replaced it.

Everything else compared as expected across the eight variants: the head sits on the
surface only, tilted and lying heads are films on the wall side and crowns on top, the
shaken stations drain their cling and residue, the empty ones keep a ring of head on
the floor that subsides, and the sealed ones fizz without a head.

## The glass draws no line of its own, and no longer guards one either

**The gap.** After the straight-sample switch every head wore a dark strip along its
foot, a millimetre of darker pour between the foam's edge and the beer with a black
notch where the strip met the silhouette. It was easy to miss on the labelled bottles,
the label is drawn over that part of the wall; the Worn bottle, which has none, shows
it plainly, and the glass renderer switched off makes it vanish, as does
`_RefractStrength` 0 or a wall a fifth of a millimetre thick.

**Why.** The switch is a jump of the whole slab offset along a line. Looking down at
the near wall, a pixel's bent sample comes from the inner wall millimetres away from
where its straight sample does, so across the band where the offset would cross the
image jumped by the difference: the top millimetre of the pour was never drawn and
the darker rim under it was drawn twice.

**Three guards, all worse than the disease.** Each ramped the offset to nothing at
the line so that no sample could cross it, and each was continuous, and each drew
something of its own, because the offset has a sideways part and ramping it over a
few millimetres SHEARS whatever is there. A taper keyed to the outer wall's plane
crossing put the shear into the pour just under the line (the outer wall's crossing
sits a couple of millimetres off the drawn line on the screen) and the pour warped.
A guard in the grab's own space against the drawn line, projected, was exact at the
front but the projection runs up the sides of the neck where the plane's ellipse
turns vertical, so at the outline it clamped sideways against a line the grab does
not show there: a step, then a wobble, in the band's outline. A guard on content
height, the plane height of the inner wall each sample lands on, needed no line and
no direction and still sheared the foam just above the line into a chevron strip,
plain at full resolution in the reporter's own view.

**What it is now.** Nothing. The thing the guards were for, a white ale lying down
wearing a band of foam under its level at grazing angles, came from the SIZE and the
swing of the offset: the floored `1/cos` let it reach centimetres and vary fast, and
that copied the crown's raft down the wall. With the offset fading toward the
silhouette and bent by the profile's normal it is a few millimetres at most and
smooth, and a smooth offset shifts the line, the head and the pour together, which
is what glass does. Verified in the reporter's own scene view, not moved, at full
resolution on the Worn bottle (no strip, no shear, one continuous outline), and on
the lying Isle White through temporary cameras from 14 and 30 degrees above its
flank and along its length (no foam under the level).

## Stereo: the foam is marched from the centre eye

Reported from VR as "the foam has some sort of parallax effect", meaning a shimmer
at a depth of its own that the eyes cannot settle on. `FoamVolume` steps into the
curd along the view ray, and per eye that is two rays through the same field: each
eye accumulates a different mix of the deeper samples, and a texture that is not the
same texture in both eyes does not fuse. `MarchDir` therefore takes the march
direction from the ray out of the CENTRE eye whenever `USING_STEREO_MATRICES` is
defined, so both eyes read the same curd at the same point of the surface; the
parallax the march was added for survives as motion parallax, which is the kind a
head really has. The glass does the same for its slab offset: two eyes bending two
rays displaced the head behind the wall by two different offsets, and a difference
in offset is a difference in disparity. Both are no-ops on a flat screen, and the
desktop captures before and after are pixel-identical.

What was tried first and made it worse: a real ray/height-field intersection for the
crown (seven head samples from a whole head above the pour down to the plane), with
the texture, the relief and the depth keyed to the hit. The hit differs per eye and
drags the texture with it, which is exactly the rivalry the flat-hit keying avoids.
Reverted; the crown's image stays on the waterline hit and only its depth is raised.
Not yet verified in VR at the time of writing.

## The dip of a slosh is the head's own side, not a puddle

Reported as "a foam horizon always visible where the liquid would be if it were
still", found by flipping a bottle and shaking it along its axis. The wall band is
measured from the STILL plane on purpose (its top rides the slosh envelope, so it does
not flicker at the wobble frequency), and the wall between the still level and a
pour that has swung away from it was drawn as the "puddle" case: the head's
thickness, but a constant half wetness, the value the floor ring of a drained bottle
wants. Above the still level the band is wetted on a ramp from the live line, so
the still level itself drew a hard edge between dry foam above and wet foam below,
across the whole dip side of the wall: a horizon at the rest level that never moved
while the pour swung under it.

The two cases are split on `FoamFreshGate` (the real fill). With liquid in the
bottle, the dip is the head's own side: as deep as the band above it and wetted on
the same ramp from the LIVE line, so the foam runs continuously from the envelope
top down to wherever the pour is, and the still level draws nothing. With the
bottle empty, the floor ring keeps its subsiding thickness and its half wetness.
Both walls, near and far.

Not captured in play mode: pickups under ObjectSync ignore transform changes there,
so the flipped-and-shaken staging could not be photographed; the change is live
and the reporter's own test is the verification.

## The wall bubbles have their own map, because a phase must belong to a bubble

The pattern that survived everything above: nested, evenly spaced contour lines in
V and U shapes, a few millimetres across, drawn over the pour and creeping slowly.
Rim, shade, glint, core, the fine layer, the lens, the relief, the interior march,
the glass: switching each off in the reporter's view changed nothing. Switching the
wall bubbles off removed it, and moving `_BubbleScale` from 7 to 5 dissolved it into
one soft bubble, which said it was tied to WHERE the field lands, not to how it is
shaded.

It was the release cycle. Its phase was `stream * 7.3`, and `stream` is a smooth
field of the wall (mip 5 of the curd), so the phase wrapped along that field's
iso-lines, seven times across every blob of it. Along each wrap the coarse sheet
snapped its lift back and faded out: a contour of missing, displaced bubbles, and
the whole set of contours crept across the wall at `_BubbleRelease`. "Per-site
phase" was the intention; a phase that varies continuously over the wall is not per
site, it is per contour.

So the wall bubbles read `Liquid Wall Bubbles.png` (`_WallBubbleTex`): the same discs
as the shared map, R coverage, B and A the sphere normal, and G a random release
phase per bubble, constant over its disc. Imported `Uncompressed`, like the shared map:
a per-bubble constant is the last thing a block compressor keeps (see "The bubble map
cannot be block compressed"). `BubbleLayer` hands the phase back with the
fetch, the fade cycle runs on it, and no two points of one bubble can disagree. The
lift is gone with it (`_BubbleLift`, `_BubbleHold`): a lift shared along a contour was
the snap that drew the lines, and a bubble that holds, fades and is replaced reads as
a release without it. Assigned on every liquid material, the six TEST ones included;
the shared map keeps the curd for the foam and the coverage and normal for the glass
pockets and the interior march.

## The output is dithered: the "wood grain" was 8-bit banding

Reported as a wood-grain or fingerprint pattern over the whole liquid that crept
slowly, and chased through the wall bubbles first, where four real drawing faults
were found and fixed (the seam rings, the mask contours, the rims above the line,
the stretched sheets: see the wall bubble section). What remained did not respond
to any bubble term, and a high-pass filter of the frame (subtract a 6 px blur,
amplify ten times) finally showed it for what it is: nested iso-lines of the pour's
own smooth shading, present with the grab switched OFF as well. An 8-bit target
draws a smooth gradient as 1/255 steps, and the pour is a large smooth gradient,
so the steps land as contour lines a few pixels apart; anything that magnifies a
patch of the frame (the see-through cylinder, a pocket's lens) spreads them further
and curls them round the bubbles, and they creep because the shading drifts with
the slosh and the rise. It shows in the Scene view, which has no post-processing;
in the world a post-process dither would hide it, but the shader should not rely on
one being present.

`Dither8` adds one display step of interleaved gradient noise, keyed to the pixel,
to the output of both pour passes and the glass's wall pass. Measured on the wall
region of the reporter's view, band-limited so the grain itself is excluded:

    contour energy, before      0.65   (0.61 with the grab off)
    contour energy, dithered    0.31

Two things tried on the way and dropped: fading the pocket lens where the field is
magnified (kept, it is right in itself and took the energy from 0.75 to 0.65), and
jittering the grab fetch by a fraction of a pixel, which measured as no change at
all because a magnified plateau is many pixels wide.

## Aiming a camera at it

`scene_view/set` silently fails to place a PERSPECTIVE camera - it lands somewhere off
in the sky and `editor/screenshot` returns a picture of the horizon. Orthographic works.
So set the view in two calls:

    scene_view/set  {pivot, rotation, size, orthographic: true}
    scene_view/set  {orthographic: false}

The pivot, rotation and size survive the flip, and the second shot is a correct
perspective view of what the first framed. That matters because some artifacts only
exist in perspective: anything keyed to a `1/dn` coordinate streaks toward a vanishing
point, and an orthographic camera has no vanishing point to streak to.

`editor/screenshot` with `isolate` and `frame: true` builds its own camera on the
subtree bounds and ignores the scene view, which is quick for a whole-bottle shot but
gives no control over the angle - use the two-call recipe for anything else. Keep the
rig away from the ClientSim debug menu in play mode: those panels are not renderers, so
`isolate` does not hide them and they will sit straight across the shot.

## In-world verification (ClientSim cannot prove these)

- [ ] Two-client test: remote slosh strength (interpolated transforms soften kicks;
      tune gains up if remotes look dead)
- [ ] VRChat mirror: liquid renders correctly (world-space math should guarantee
      it); glass falls back to cubemap refraction in mirrors by design
- [ ] Surface disc fuses in stereo at reading distance (SV_Depth path)
- [ ] Bottle at 90 degrees and fully inverted: fill level plausible at every
      fill fraction
- [ ] Held bottle pressed to the face: underwater repaint (needs the center eye
      inside the cavity), near-plane clip acceptable
- [ ] Photo camera + handheld camera render sanely (ortho ray path)
- [ ] Late joiner lands on the current fill and opened state of a bottle somebody
      drank from (the `Liquid Sync` child's manual sync)
- [ ] Two clients watching one pour: the remote level slides, and the corrections
      at `pourSyncInterval` and at the end of the pour are not visible as jumps
- [ ] Upload check passes with no "Object Sync cannot share an object" alert

## The level climbed the neck: the plane closes a volume now

Reported on the avatar Turban, 2026-09-24: "the fill level is not consistent when
rotated, sometimes". It was, exactly, and the world's bottles had it too. The fill
plane was placed by the support extent of the cavity's BOUNDING CYLINDER along world
up: `_Fill` of the way from that cylinder's lowest point to its highest, whatever the
tilt (see How it works). That is the volume-conserving answer for a cylinder, and
for nothing else, because it takes the bottle's widest radius everywhere. With the
surface standing in a neck a quarter as wide as the body, a tilt swung the plane by
a body radius: on the Turban at fill 0.7 the level crossed the axis 106 mm up when
upright, 126 mm at a 60 degree lean and 149 mm (the lip) at 75. Held in a hand, the
bottle filled and emptied itself with every turn of the wrist. Upright it was always
right, which is why it read as "sometimes". Inverted was wrong the other way: the
same rule put the liquid at the base end of a bottle standing on its head.

The plane is solved by VOLUME now. `BottleShapeGen` integrates the cavity's real
profile offline: the section area up the cavity (a superellipse's, so a square body
counts as one), each section weighted by how much of it a tilted plane's trace
leaves below, taken on the disc of the same area, which is exact wherever the
section is constant across the trace (any centrally symmetric section covers both
sides of the trace alike), and off only a little in a shoulder. For every tilt from
upright to inverted (64 rows) and every fill (512 columns) it inverts that volume
against the upright one and bakes the plane's height over the cavity centre, along
the up it is tilted against, as `(d / ext + 1) / 2` with `ext` the same support
extent the shader already computes, into the rows above the profile row of
`_ProfileTex`. `PlaneOffsetFor` in the include reads one bilinear tap of it, signed
`cosTilt` from the object matrix's up column, and both the fill plane and the lagged
foam line (`planeRef`) go through it. Row 0 is read at its own texel centre now
(`PROFILE_ROW_V`) rather than at v 0.5, which on a one-row texture was the same
place. A texture without the rows, or the shader's default white, keeps the
cylinder rule (`PlaneOffsetFor` checks the texel size), so an old profile asset
renders as before; upright the table is the identity by construction, so nothing
on a shelf moved.

The longneck never had a profile texture (its `VesselProfile` is the analytic
two-segment shoulder, `_ProfileOn` 0, and stays so): `Profile Longneck.asset` now
exists for the table alone, baked from the numbers its materials carry, and every
longneck material references it. Its own error was smaller, a body that IS a
cylinder up to the shoulder, but a bottle filled past the shoulder still gained a
neck's worth of beer when leaned.

The rows cost one 512 x 65 half-float texture per shape and one tap per vertex; the
slosh still tilts the plane about its axis point, first order as before. Checked
with `Liquids Tools/Testing/Bottle Spin Rig.prefab` (every bottle turning through a
revolution in play mode) and with twelve bottles screenshotted at thirty-degree
steps before and after: the Turban's neck level holds from upright to 60 degrees,
and an inverted Hobnail or Gourd has its pour at the cork with the air in the wide
end.
