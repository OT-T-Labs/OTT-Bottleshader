# OTT Bottle Shader on avatars - the bottles as VRCFury props

One prefab per bottle of the package, wired for a VRChat avatar with VRCFury. Drop one
onto the avatar, upload, and it is in the right hand with a menu to show it, open it,
fill it and put it down, a shake sensor that foams the pour when the bottle is swung,
and a lip that drinks when you tip it to your mouth. PC avatars, built-in RP.

## Requirements

- This package, 1.2.0 or later, installed through VCC from the OTT Labs listing
  (<https://ott-labs.pages.ott-labs.de/vpm/index.json>). It has no VPM dependency: the
  UdonSharp driver compiles only where the Worlds SDK defines `UDONSHARP`, so an avatar
  project gets the shaders, meshes, materials and these prefabs and nothing that needs
  Udon (see the Avatars section of the package README).
- [VRCFury](https://vrcfury.com/), any current version. It is not a VPM dependency on
  purpose: VCC does not know its listing by default, and the world side of the package
  must install without it.
- VRChat Avatars SDK 3.x, Unity 2022.3. **PC only**: the shaders are D3D11 built-in RP
  with two GrabPasses; a Quest upload gets nothing from them, so delete the prefab from
  the avatar before a Quest build.

## What you get

`Avatar/Prefabs/OTT Bottle - <name>.prefab`, one per world pickup prefab of the package:
since 2.0 that is the twenty-four bottles (eight crown-capped longnecks, six corked
ones, the four whiskies and the six vintage shapes) each three ways, `<Drink>` with its
clean generic label, `<Drink> Unlabeled` and `<Drink> Worn` (see Prefabs in the package
README), 72 in all. Each is:

```
OTT Bottle - Lager                 VRCFury: Armature Link, Toggle x4, Full Controller
└ Grip                             the offset that puts it in the hand (see Placement)
  ├ Glass                          MeshRenderer, <name> Glass Avatar material
  ├ Liquid                         MeshRenderer, <name> Liquid Avatar material
  ├ Shake Sensor                   VRC PhysBone, parameter OTTBottleShake
  │ └ Shake Sensor End
  └ Mouth                          VRC Contact Receiver on the lip, parameter OTTBottleDrink
```

Thirty of them also have an `OTT Bottle - <name> Low` beside them: the same prop, the
same rig, the same menu, on the low poly meshes. They are prefab VARIANTS of the full
ones, so everything above is inherited and only the two mesh references differ; if you
are wearing a bottle rather than looking at one on a shelf, wear that one. Glass and
pour together, the full Bourbon is 48 192 triangles, which spends VRChat's whole 32 000
for an Excellent PC rating on one bottle and half of Good; the Low variant is 2944. Only
the ten lathed shapes have one: the longneck bottles are 1612 triangles already. See A
low tier in the package README.

The menu it adds:

| Item | Kind | What it does |
|---|---|---|
| `Bottle` | toggle, saved | Shows the bottle in the right hand. Off by default. |
| `Bottle/Open` | toggle, saved | Pops the crown cap, or pulls the cork on the corked bottles (`_CapOff` on the glass, `_Opened` on both materials), and the pour fizzes and throws a head for three seconds. Off again puts the cap back and the fizz dies. |
| `Bottle/Fill` | radial, saved | The level: 0 is empty, 1 is full to the brim, head included. Each prefab starts at its world bottle's own fill (0.75 for the beer, 0.5 for the flask, and so on), so the same radial value is the same level as in a world. |
| `Bottle/Drop` | toggle | VRCFury World Drop: the bottle stays where it is in the world when you let go of the toggle; off again snaps it back to the hand. |

And two things with no menu item: swing the bottle and the pour foams up and fizzes,
settling as you hold still (the shake sensor, below); and **tip the open bottle to your
mouth and you drink it**. The `Mouth` receiver on the lip listens for the avatar's own
default `Head` contact sender, and while it is touched, the bottle is open and there is
anything left, a drink layer sips `Bottle/Fill` down about 0.12 per second, fizzing the
pour a little as it goes, and sets it to exactly empty on the last drop. Refill from the
radial, or cork and refill the way the world's bottles do: it is the same parameter.

Four synced parameters: three bools and one 8-bit float, 11 bits of the avatar's
parameter memory. The shake and drink parameters are local and cost none. `Bottle/Open`
and `Bottle/Fill` are the global names `OTTBottleOpen` and `OTTBottleFill` (the drink
layer has to drive the same parameter the radial reads), so two bottle prefabs on one
avatar open and drain together; the `Bottle` and `Bottle/Drop` toggles stay per prefab.

## How it works without a script

In a world the shader is driven by an UdonSharp behaviour that samples the bottle's
transform, advances a damped oscillator for the slosh, stamps agitation when it moves,
and syncs the fill and opened state. An avatar has none of that: material floats can be
animated, PhysBones and contacts can write animator parameters, and that is all. The
shader was built with a "zero-Udon mode" for shelf bottles, and the avatar materials
start from it:

| World driver | Avatar |
|---|---|
| Fill plane solved per frame from `unity_ObjectToWorld` (no script) | The same. Tilt the bottle and the level stays level, correct through full inversion. |
| Slosh: oscillator state stamped at 12 Hz, advanced in the shader | None. The surface follows gravity instantly, without lag or wobble. There is no source of a two-axis slope on an avatar (a PhysBone gives an angle, not a direction), so it is not faked either. |
| Agitation: amplitude and epoch stamped on every move, decays in-shader | **Direct mode**: the material has `_AgitationEpoch` 0 and `_AgitationDecay` 0, so `AgitationNow()` is simply `_AgitationAmp`, and `_FizzSettle` and `_FoamSettle` are 0 so nothing else decays on a clock the animator cannot stamp. The animator writes `_AgitationAmp` directly. |
| Shake = the driver's velocity and lean kicks | The **shake sensor**: a two-bone PhysBone chain inside the bottle with no gravity, so it only deflects under acceleration. Its `_Angle` parameter drives a 1D blend tree (`Avatar/Animations/Bottle Shake.controller`, added by the Full Controller) that maps 0..0.3 to `_AgitationAmp` 0..1 on both renderers. |
| Opening: `openFizzKick` stamped as agitation | The Open toggle has a transition-in state playing `Avatar/Animations/Bottle Open Pop.anim`: `_AgitationAmp` 0.9 easing to 0 over three seconds while the cap is already off. Its layer sits above the shake layer, so the pop wins while it plays and hands the property back afterwards. |
| Fill and opened state synced by the driver | VRChat syncs the menu parameters. Everyone sees the same level and cap. |
| Drinking: an opened bottle tilted past the pour angle drains at `drinkRate` | **The mouth receiver**: a sphere of 6 cm on the lip (`Mouth`, `allowSelf`, tag `Head`, Constant). The drink layer in the controller loops two `Sip` states 0.1 s apart, each with a VRC Avatar Parameter Driver that adds -0.012 to `OTTBottleFill` (local only; the sync carries it to everyone), while `OTTBottleDrink` is above 0.5, `OTTBottleOpen` is on and the fill is above 0.012; a `Last Drop` state sets it to 0. The world's tilt test is not needed: the lip only reaches the head when the bottle is tipped to it. |
| Environment cube = the world's baked probe asset | `_EnvProbe` 1: the shaders sample `unity_SpecCube0`, the reflection probe the avatar is standing in. No cubemap to assign. |
| `_Fill` 0.75 in the material | `_Fill` 0 in the avatar materials, because a VRCFury radial runs from the material's rest value to the action's value. So the bottle looks empty in the editor scene; the built avatar rests at the radial's default, the world material's fill. |

Materials are copies of the world ones (`Avatar/Materials/<name> Avatar.mat`) with only those
rest values changed; colours, labels and wear are the world's. The GrabPass cost is the
shader's and does not depend on the `_SeeThrough` / `_GrabRefraction` toggles (a GrabPass
runs whether or not the pass samples it), so those are left on.

With the shader blocked by someone's safety settings the bottle is hidden rather than
drawn as a white blob (`VRCFallback = Hidden` on both shaders).

## Placement

The Armature Link puts the prefab root on the **Right Hand** bone with position and
rotation aligned, so the root sits exactly on the bone and the `Grip` child carries the
offset, in the bone's frame: the bottle's up axis runs along the hand's +Z (the thumb
direction on a Unity humanoid), the body is one bottle radius plus a little glass off the
palm (+X), 2 cm into the fingers (+Y), and the hand closes 40 % of the way up the bottle.
On the D.Otter that is a fist around the body with the neck ahead of the thumb. For a
hand that is rigged differently, move and rotate `Grip`; for the left hand change the
link's bone and mirror the X offset. The prop keeps world scale 1 whatever the arm's
scale is.

## Tuning the shake

- `Shake Sensor` PhysBone: Pull 0.25 (how fast it returns), Spring 0.85 (how long it
  rings), Gravity 0 (it must not sag when the bottle is merely tilted), Max Angle 60,
  collision, grabbing and posing off. It is an accelerometer, not a physics toy.
- The blend tree in `Bottle Shake.controller` reaches full agitation at `_Angle` 0.3.
  If the pour foams from a walk, raise that threshold; if a hard shake barely fizzes,
  lower it. The controller is shared by every prefab.
- The pop clip is `Bottle Open Pop.anim`: keys on `Grip/Glass` and `Grip/Liquid`,
  `material._AgitationAmp`, 0.9 at 0.2 s down to 0 at 3 s.

## Tuning the drink

- Rate: the `-0.012` in the two `Sip` drivers and the 0.1 s transitions between them,
  in `Avatar/Animations/Bottle Shake.controller`, layer `OTT Bottle Drink`. A full bottle goes
  in about eight seconds.
- Reach: the `Mouth` receiver's radius (6 cm) against the size of the avatar's default
  Head collider. Too easy a drink means the head sphere is big; shrink the receiver or
  move `Mouth` further up the neck.
- The pour fizzes at `_AgitationAmp` 0.3 while sipping (`Bottle Drink Fizz.anim`).
- Others cannot drink from your bottle (`allowOthers` off on the receiver). Turn it on
  if you want to hand it round; the drain still runs on your client only and syncs out.

## Not done, and what it would take

- **Slosh**: the shader has no direct-slope mode, and nothing on an avatar produces a
  slope to feed one.
- **Glug audio**: avatar audio sources are muted by default for most people; left out.

## Regenerating

`Avatar/Materials/` and `Avatar/Prefabs/` are DERIVED: `gen_bottle_avatar.py`, in the
world project's `Liquids Tools/Generators/` since 2.0, writes them from the package's
own `Prefabs/` and `Materials/` with stable GUIDs and file ids, so rerunning it after a
change to a world material is an in-place update of its avatar twin, and the `Low`
variants come out of the same run. `BottleSetGen.py` beside it runs it last, after the
world side's own derived assets (see Prefabs in the package README), so the whole set
is one command. The four clips and the controller in `Avatar/Animations/` were created
once in Unity and are referenced by GUID. Do not edit a prefab or material here by
hand: edit the world master it comes from, and regenerate.
