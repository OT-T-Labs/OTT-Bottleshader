"""Generate the OTT Bottle Shader Avatar package (Materials/ and Prefabs/; the Animations/
assets are made once in Unity, see README): avatar materials (copies of the world
materials, rest state closed / empty / direct-agitation mode, reflection-probe env) and
one VRCFury prefab per bottle. Paths are absolute; rerunning regenerates in place with
the same GUIDs and file ids."""
import re, os, glob, hashlib

# PKG is the package's Avatar/ folder (this file lives in Avatar/Tools/), LIQ the shader
# package root above it. Set OTT_BOTTLE_SHADER to read the world prefabs and materials
# from another checkout of the package instead.
PKG  = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
LIQ  = os.environ.get("OTT_BOTTLE_SHADER", os.path.dirname(PKG))

VRCFURY_SCRIPT = "{fileID: 11500000, guid: d9e94e501a2d4c95bff3d5601013d923, type: 3}"
PHYSBONE_SCRIPT = "{fileID: 1661641543, guid: 2a2c05204084d904aa4945ccff20d8e5, type: 3}"
RECEIVER_SCRIPT = "{fileID: -1450912254, guid: 80f1b8067b0760e4bb45023bc2e9de66, type: 3}"
UNITY_VERSION = "2022.3.22f1"
VRCFURY_VERSION = "1.1340.3"

def guid_of(meta):
    return re.search(r"guid: ([0-9a-f]{32})", open(meta, encoding="utf-8").read()).group(1)

def stable_guid(seed):
    return hashlib.md5(("ott-bottle-avatar:" + seed).encode()).hexdigest()

def fid(seed):
    return int.from_bytes(hashlib.sha1(("fid:" + seed).encode()).digest()[:8], "big") & 0x7fffffffffffffff

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

def write_meta(asset_path, guid, importer):
    write(asset_path + ".meta", "fileFormatVersion: 2\nguid: %s\n%s" % (guid, importer))

NATIVE_META = "NativeFormatImporter:\n  externalObjects: {}\n  mainObjectFileID: %d\n  userData: \n  assetBundleName: \n  assetBundleVariant: \n"
FOLDER_META = "folderAsset: yes\nDefaultImporter:\n  externalObjects: {}\n  userData: \n  assetBundleName: \n  assetBundleVariant: \n"

# ---------------------------------------------------------------- inputs
gm = {}
for meta in glob.glob(LIQ + "/**/*.meta", recursive=True):
    gm[guid_of(meta)] = os.path.relpath(meta[:-5], LIQ).replace("\\", "/")
rgm = {v: k for k, v in gm.items()}

anim_guid = {}
for a in ["Bottle Open Pop.anim", "Bottle Shake 0.anim", "Bottle Shake 1.anim", "Bottle Shake.controller"]:
    anim_guid[a] = guid_of(PKG + "/Animations/" + a + ".meta")

def mesh_bounds(mesh_rel):
    t = open(LIQ + "/" + mesh_rel, encoding="utf-8").read()
    m = re.search(r"m_LocalAABB:\s*\n\s*m_Center: \{x: ([-\d.e]+), y: ([-\d.e]+), z: ([-\d.e]+)\}\s*\n\s*m_Extent: \{x: ([-\d.e]+), y: ([-\d.e]+), z: ([-\d.e]+)\}", t)
    c = [float(m.group(i)) for i in (1, 2, 3)]; e = [float(m.group(i)) for i in (4, 5, 6)]
    return c, e

# The brands that only exist as test-rig bottles (no world pickup prefab of their own),
# named the way the world prefabs are: the label's title. Rig prefabs whose material
# pair a world prefab already uses are skipped.
RIG_NAMES = {
    "Beer": "Isle Lager",
    "Pale": "Whalegate White Ale",
    "Otter": "Otter Beer",
    "Red Wine": "Isle Red Wine",
    "Rose Wine": "Isle Rose",
    "White Wine": "Isle White",
    "Feder": "Federweisser",
}

bottles = []
seen_pairs = set()
for p in sorted(glob.glob(LIQ + "/Prefabs/*.prefab")) + sorted(glob.glob(LIQ + "/Testing/Rig/*.prefab")):
    t = open(p, encoding="utf-8").read()
    name = os.path.splitext(os.path.basename(p))[0]
    is_rig = "/Testing/" in p.replace("\\", "/")
    objs = {}
    for block in t.split("--- !u!")[1:]:
        m_go = re.search(r"m_GameObject: \{fileID: (\d+)\}", block)
        if not m_go:
            continue
        go = m_go.group(1)
        m = re.search(r"m_Mesh: \{fileID: \d+, guid: ([0-9a-f]+)", block)
        if m:
            objs.setdefault(go, {})["mesh"] = gm[m.group(1)]
        m = re.search(r"m_Materials:\s*\n\s*- \{fileID: \d+, guid: ([0-9a-f]+)", block)
        if m:
            objs.setdefault(go, {})["mat"] = gm[m.group(1)]
    glass = [o for o in objs.values() if "mat" in o and "Glass" in o["mat"]][0]
    liquid = [o for o in objs.values() if "mat" in o and "Liquid" in o["mat"]][0]
    pair = (glass["mat"], liquid["mat"])
    if pair in seen_pairs:
        continue
    seen_pairs.add(pair)
    if is_rig:
        if name not in RIG_NAMES:
            continue
        name = RIG_NAMES[name]
    bottles.append(dict(name=name, glass=glass, liquid=liquid))

# ---------------------------------------------------------------- materials
AVATAR_FLOATS = {
    "_EnvProbe": "1",        # the world's reflection probe; an avatar has no cube to assign
    "_Fill": "0",            # the VRCFury Fill radial runs 0 = rest value .. 1 = full
    "_Opened": "0", "_CapOff": "0",   # closed at rest; the Open toggle sets both
    "_AgitationAmp": "0",    # driven by the shake sensor and the open pop
    "_AgitationEpoch": "0",  # direct mode: epoch 0 + decay 0 = the amp IS the agitation
    "_AgitationDecay": "0",
    "_FizzSettle": "0",      # fizz follows the amp, there is no clock to settle on
    "_FoamSettle": "0",      # the standing head never settles (nothing restamps the epoch)
}
mat_guid = {}
world_fill = {}
def make_material(src_rel):
    src = open(LIQ + "/" + src_rel, encoding="utf-8").read()
    m = re.search(r"^    - _Fill: ([-0-9.e]+)", src, re.M)
    world_fill[src_rel] = float(m.group(1)) if m else 0.7
    base = os.path.splitext(os.path.basename(src_rel))[0]
    new_name = base + " Avatar"
    src = src.replace("m_Name: " + base + "\n", "m_Name: " + new_name + "\n")
    for k, v in AVATAR_FLOATS.items():
        if re.search(r"^    - %s: " % re.escape(k), src, re.M):
            src = re.sub(r"^(    - %s: )[-\d.e]+" % re.escape(k), r"\g<1>" + v, src, flags=re.M)
        else:
            src = src.replace("    m_Floats:\n", "    m_Floats:\n    - %s: %s\n" % (k, v), 1)
    src = re.sub(r"(    - _EnvCube:\s*\n\s*m_Texture: )\{fileID: \d+, guid: [0-9a-f]+, type: 3\}", r"\1{fileID: 0}", src)
    guid = stable_guid("mat:" + new_name)
    rel = "Materials/" + new_name + ".mat"
    write(PKG + "/" + rel, src)
    write_meta(PKG + "/" + rel, guid, NATIVE_META % 2100000)
    mat_guid[src_rel] = guid
    return guid

# ---------------------------------------------------------------- prefab pieces
def vrcfury_component(cid, go_id, rid, ref_block):
    return f"""--- !u!114 &{cid}
MonoBehaviour:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  m_GameObject: {{fileID: {go_id}}}
  m_Enabled: 1
  m_EditorHideFlags: 0
  m_Script: {VRCFURY_SCRIPT}
  m_Name:
  m_EditorClassIdentifier:
  version: 3
  unityVersion: {UNITY_VERSION}
  vrcfuryVersion: {VRCFURY_VERSION}
  somethingIsBroken: 0
  config:
    features: []
  content:
    rid: {rid}
  references:
    version: 2
    RefIds:
{ref_block}"""

def action_common(version):
    return f"""        version: {version}
        desktopActive: 0
        androidActive: 0
        localOnly: 0
        remoteOnly: 0
"""

def ref(rid, cls, body):
    return f"""    - rid: {rid}
      type: {{class: {cls}, ns: VF.Model.StateAction, asm: VRCFury}}
      data:
{body}"""

def mat_prop_action(rid, renderer_go, prop, value):
    return ref(rid, "MaterialPropertyAction", action_common(2) + f"""        renderer: {{fileID: 0}}
        renderer2: {{fileID: {renderer_go}}}
        affectAllMeshes: 0
        propertyName: {prop}
        propertyType: 0
        value: {value}
        valueVector: {{x: 0, y: 0, z: 0, w: 0}}
        valueColor: {{r: 1, g: 1, b: 1, a: 1}}
""")

def object_toggle_action(rid, go, mode=0):
    return ref(rid, "ObjectToggleAction", action_common(1) + f"""        obj: {{fileID: {go}}}
        mode: {mode}
""")

def world_drop_action(rid, go):
    return ref(rid, "WorldDropAction", action_common(0) + f"""        obj: {{fileID: {go}}}
""")

def clip_action(rid, guid):
    return ref(rid, "AnimationClipAction", action_common(0) + f"""        clip:
          version: 1
          fileID: 0
          guid:
          id: {guid}:7400000
          objRef: {{fileID: 7400000, guid: {guid}, type: 2}}
""")

def state_yaml(lst):
    return ("\n          actions:\n" + "\n".join("          - rid: %d" % r for r in lst)) if lst else "\n          actions: []"

def toggle_feature(rid, name, actions, *, saved=1, slider=0, default_on=0, default_slider=0.0,
                   has_transition=0, in_actions=(), in_time=0.0, hold=0, global_param=""):
    return f"""    - rid: {rid}
      type: {{class: Toggle, ns: VF.Model.Feature, asm: VRCFury}}
      data:
        version: 3
        name: {name}
        state:{state_yaml(actions)}
        saved: {saved}
        slider: {slider}
        sliderInactiveAtZero: 0
        securityEnabled: 0
        defaultOn: {default_on}
        includeInRest: 0
        exclusiveOffState: 0
        enableExclusiveTag: 0
        exclusiveTag:
        resetPhysbones: []
        hasExitTime: 0
        enableIcon: 0
        icon:
          version: 1
          fileID: 0
          guid:
          id:
          objRef: {{fileID: 0}}
        enableDriveGlobalParam: 0
        driveGlobalParam:
        separateLocal: 0
        localState:
          actions: []
        hasTransition: {has_transition}
        transitionStateIn:{state_yaml(in_actions)}
        transitionStateOut:
          actions: []
        transitionTimeIn: {in_time}
        transitionTimeOut: 0
        localTransitionStateIn:
          actions: []
        localTransitionStateOut:
          actions: []
        localTransitionTimeIn: 0
        localTransitionTimeOut: 0
        simpleOutTransition: 0
        defaultSliderValue: {default_slider}
        useGlobalParam: {1 if global_param else 0}
        globalParam: {global_param}
        holdButton: {hold}
        invertRestLogic: 0
        expandIntoTransition: 1
"""

def armature_link_feature(rid, prop_go):
    return f"""    - rid: {rid}
      type: {{class: ArmatureLink, ns: VF.Model.Feature, asm: VRCFury}}
      data:
        version: 7
        propBone: {{fileID: {prop_go}}}
        linkTo:
        - useBone: 1
          bone: 18
          useObj: 0
          obj: {{fileID: 0}}
          offset:
        removeBoneSuffix:
        removeParentConstraints: 1
        forceMergedName:
        forceOneWorldScale: 0
        recursive: 0
        alignPosition: 1
        alignRotation: 1
        alignScale: 0
        autoScaleFactor: 0
        scalingFactorPowersOf10Only: 1
        skinRewriteScalingFactor: 1
        useOptimizedUpload: 0
        useBoneMerging: 0
        keepBoneOffsets: 0
        physbonesOnAvatarBones: 0
        boneOnAvatar: 0
        bonePathOnAvatar:
        fallbackBones: []
        keepBoneOffsets2: 0
        linkMode: 4
"""

def full_controller_feature(rid, ctrl_guid):
    empty_wrapper = """          version: 1
          fileID: 0
          guid:
          id:
          objRef: {fileID: 0}"""
    return f"""    - rid: {rid}
      type: {{class: FullController, ns: VF.Model.Feature, asm: VRCFury}}
      data:
        version: 4
        controllers:
        - controller:
            version: 1
            fileID: 0
            guid:
            id: {ctrl_guid}:9100000
            objRef: {{fileID: 9100000, guid: {ctrl_guid}, type: 2}}
          type: 5
        menus: []
        prms: []
        smoothedPrms: []
        globalParams:
        - OTTBottleOpen
        - OTTBottleFill
        allNonsyncedAreGlobal: 0
        ignoreSaved: 0
        toggleParam:
        rootObjOverride: {{fileID: 0}}
        rootBindingsApplyToAvatar: 0
        rewriteBindings: []
        allowMissingAssets: 0
        injectSpsDepthParam:
        injectSpsVelocityParam:
        controller:
{empty_wrapper}
        menu:
{empty_wrapper}
        parameters:
{empty_wrapper}
        submenu:
        removePrefixes: []
        addPrefix:
        useSecurityForToggle: 0
"""

def game_object(gid, name, components, active=1):
    comps = "\n".join("  - component: {fileID: %d}" % c for c in components)
    return f"""--- !u!1 &{gid}
GameObject:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  serializedVersion: 6
  m_Component:
{comps}
  m_Layer: 0
  m_Name: {name}
  m_TagString: Untagged
  m_Icon: {{fileID: 0}}
  m_NavMeshLayer: 0
  m_StaticEditorFlags: 0
  m_IsActive: {active}
"""

def transform(tid, gid, father, children, pos=(0, 0, 0), rot=(0, 0, 0, 1), euler=(0, 0, 0)):
    ch = ("\n" + "\n".join("  - {fileID: %d}" % c for c in children)) if children else " []"
    return f"""--- !u!4 &{tid}
Transform:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  m_GameObject: {{fileID: {gid}}}
  serializedVersion: 2
  m_LocalRotation: {{x: {rot[0]}, y: {rot[1]}, z: {rot[2]}, w: {rot[3]}}}
  m_LocalPosition: {{x: {pos[0]}, y: {pos[1]}, z: {pos[2]}}}
  m_LocalScale: {{x: 1, y: 1, z: 1}}
  m_ConstrainProportionsScale: 0
  m_Children:{ch}
  m_Father: {{fileID: {father}}}
  m_LocalEulerAnglesHint: {{x: {euler[0]}, y: {euler[1]}, z: {euler[2]}}}
"""

def mesh_filter(cid, gid, mesh_guid):
    return f"""--- !u!33 &{cid}
MeshFilter:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  m_GameObject: {{fileID: {gid}}}
  m_Mesh: {{fileID: 4300000, guid: {mesh_guid}, type: 2}}
"""

def mesh_renderer(cid, gid, mat):
    return f"""--- !u!23 &{cid}
MeshRenderer:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  m_GameObject: {{fileID: {gid}}}
  m_Enabled: 1
  m_CastShadows: 1
  m_ReceiveShadows: 1
  m_DynamicOccludee: 1
  m_StaticShadowCaster: 0
  m_MotionVectors: 1
  m_LightProbeUsage: 1
  m_ReflectionProbeUsage: 1
  m_RayTracingMode: 2
  m_RayTraceProcedural: 0
  m_RenderingLayerMask: 1
  m_RendererPriority: 0
  m_Materials:
  - {{fileID: 2100000, guid: {mat}, type: 2}}
  m_StaticBatchInfo:
    firstSubMesh: 0
    subMeshCount: 0
  m_StaticBatchRoot: {{fileID: 0}}
  m_ProbeAnchor: {{fileID: 0}}
  m_LightProbeVolumeOverride: {{fileID: 0}}
  m_ScaleInLightmap: 1
  m_ReceiveGI: 1
  m_PreserveUVs: 0
  m_IgnoreNormalsForChartDetection: 0
  m_ImportantGI: 0
  m_StitchLightmapSeams: 1
  m_SelectedEditorRenderState: 3
  m_MinimumChartSize: 4
  m_AutoUVMaxDistance: 0.5
  m_AutoUVMaxAngle: 89
  m_LightmapParameters: {{fileID: 0}}
  m_SortingLayerID: 0
  m_SortingLayer: 0
  m_SortingOrder: 0
  m_AdditionalVertexStreams: {{fileID: 0}}
"""

CURVE = "    serializedVersion: 2\n    m_Curve: []"
def physbone(cid, gid, root_tid):
    return f"""--- !u!114 &{cid}
MonoBehaviour:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  m_GameObject: {{fileID: {gid}}}
  m_Enabled: 1
  m_EditorHideFlags: 0
  m_Script: {PHYSBONE_SCRIPT}
  m_Name:
  m_EditorClassIdentifier:
  foldout_transforms: 1
  foldout_forces: 1
  foldout_collision: 0
  foldout_stretchsquish: 0
  foldout_limits: 1
  foldout_grabpose: 0
  foldout_options: 1
  foldout_gizmos: 0
  version: 1
  integrationType: 0
  rootTransform: {{fileID: {root_tid}}}
  ignoreTransforms: []
  endpointPosition: {{x: 0, y: 0, z: 0}}
  multiChildType: 0
  pull: 0.25
  pullCurve:
{CURVE}
  spring: 0.85
  springCurve:
{CURVE}
  stiffness: 0
  stiffnessCurve:
{CURVE}
  gravity: 0
  gravityCurve:
{CURVE}
  gravityFalloff: 0
  gravityFalloffCurve:
{CURVE}
  immobileType: 0
  immobile: 0
  immobileCurve:
{CURVE}
  allowCollision: 0
  collisionFilter:
    allowSelf: 0
    allowOthers: 0
  radius: 0
  radiusCurve:
{CURVE}
  colliders: []
  limitType: 1
  maxAngleX: 60
  maxAngleXCurve:
{CURVE}
  maxAngleZ: 0
  maxAngleZCurve:
{CURVE}
  limitRotation: {{x: 0, y: 0, z: 0}}
  limitRotationXCurve:
{CURVE}
  limitRotationYCurve:
{CURVE}
  limitRotationZCurve:
{CURVE}
  allowGrabbing: 0
  grabFilter:
    allowSelf: 0
    allowOthers: 0
  allowPosing: 0
  poseFilter:
    allowSelf: 0
    allowOthers: 0
  snapToHand: 0
  grabMovement: 0.5
  maxStretch: 0
  maxStretchCurve:
{CURVE}
  maxSquish: 0
  maxSquishCurve:
{CURVE}
  stretchMotion: 0
  stretchMotionCurve:
{CURVE}
  isAnimated: 0
  resetWhenDisabled: 1
  parameter: OTTBottleShake
  showGizmos: 1
  boneOpacity: 0.5
  limitOpacity: 0.5
"""

def contact_receiver(cid, gid, root_tid, radius):
    return f"""--- !u!114 &{cid}
MonoBehaviour:
  m_ObjectHideFlags: 0
  m_CorrespondingSourceObject: {{fileID: 0}}
  m_PrefabInstance: {{fileID: 0}}
  m_PrefabAsset: {{fileID: 0}}
  m_GameObject: {{fileID: {gid}}}
  m_Enabled: 1
  m_EditorHideFlags: 0
  m_Script: {RECEIVER_SCRIPT}
  m_Name: 
  m_EditorClassIdentifier: 
  rootTransform: {{fileID: {root_tid}}}
  shapeType: 0
  radius: {radius}
  height: 0
  position: {{x: 0, y: 0, z: 0}}
  rotation: {{x: 0, y: 0, z: 0, w: 1}}
  collisionTags:
  - Head
  allowSelf: 1
  allowOthers: 0
  localOnly: 1
  receiverType: 0
  parameter: OTTBottleDrink
  minVelocity: 0.05
"""

def make_prefab(b):
    name = b["name"]
    glass_mat = mat_guid[b["glass"]["mat"]]; liquid_mat = mat_guid[b["liquid"]["mat"]]
    glass_mesh = rgm[b["glass"]["mesh"]]; liquid_mesh = rgm[b["liquid"]["mesh"]]
    c, e = mesh_bounds(b["glass"]["mesh"])
    height = 2 * e[1]
    radius = max(e[0], e[2])
    grip_y = round(0.4 * height, 4)          # the hand closes 40% of the way up the bottle
    palm = round(radius + 0.006, 4)          # bottle axis one radius (plus glass) off the palm
    s = lambda k: fid(name + ":" + k)
    root, root_t = s("root"), s("root.t")
    grip, grip_t = s("grip"), s("grip.t")
    glass, glass_t, glass_mf, glass_mr = s("glass"), s("glass.t"), s("glass.mf"), s("glass.mr")
    liquid, liquid_t, liquid_mf, liquid_mr = s("liquid"), s("liquid.t"), s("liquid.mf"), s("liquid.mr")
    sensor, sensor_t, sensor_pb = s("sensor"), s("sensor.t"), s("sensor.pb")
    send, send_t = s("send"), s("send.t")
    mouth, mouth_t, mouth_rc = s("mouth"), s("mouth.t"), s("mouth.rc")
    comp = {k: s("vf." + k) for k in ["link", "bottle", "shake", "open", "fill", "drop"]}
    r = lambda k: fid(name + ":rid:" + k) % (1 << 62) + 1

    link = vrcfury_component(comp["link"], root, r("link"), armature_link_feature(r("link"), root))

    bottle_toggle = vrcfury_component(comp["bottle"], root, r("bottle"),
        toggle_feature(r("bottle"), "Bottle", [r("bottle.obj")], saved=1)
        + object_toggle_action(r("bottle.obj"), root, 0))

    shake = vrcfury_component(comp["shake"], root, r("shake"), full_controller_feature(r("shake"), anim_guid["Bottle Shake.controller"]))

    open_on = [r("open.capoff"), r("open.opened.l"), r("open.opened.g")]
    open_in = [r("open.in.capoff"), r("open.in.opened.l"), r("open.in.opened.g"), r("open.in.pop")]
    open_toggle = vrcfury_component(comp["open"], root, r("open"),
        toggle_feature(r("open"), "Bottle/Open", open_on, saved=1, has_transition=1, in_actions=open_in, in_time=0.0, global_param="OTTBottleOpen")
        + mat_prop_action(open_on[0], glass, "_CapOff", 1)
        + mat_prop_action(open_on[1], liquid, "_Opened", 1)
        + mat_prop_action(open_on[2], glass, "_Opened", 1)
        + mat_prop_action(open_in[0], glass, "_CapOff", 1)
        + mat_prop_action(open_in[1], liquid, "_Opened", 1)
        + mat_prop_action(open_in[2], glass, "_Opened", 1)
        + clip_action(open_in[3], anim_guid["Bottle Open Pop.anim"]))

    # The radial's default is the world material's own _Fill, so the avatar bottle starts
    # at the level its world prefab starts at (0.75 for the beer, 0.5 for the flask...).
    fill_on = [r("fill.l"), r("fill.g")]
    fill_toggle = vrcfury_component(comp["fill"], root, r("fill"),
        toggle_feature(r("fill"), "Bottle/Fill", fill_on, saved=1, slider=1, default_slider=world_fill[b["liquid"]["mat"]], global_param="OTTBottleFill")
        + mat_prop_action(fill_on[0], liquid, "_Fill", 1)
        + mat_prop_action(fill_on[1], glass, "_Fill", 1))

    drop_toggle = vrcfury_component(comp["drop"], root, r("drop"),
        toggle_feature(r("drop"), "Bottle/Drop", [r("drop.world")], saved=0)
        + world_drop_action(r("drop.world"), root))

    yaml = "%YAML 1.1\n%TAG !u! tag:unity3d.com,2011:\n"
    yaml += game_object(root, "OTT Bottle - " + name, [root_t, comp["link"], comp["bottle"], comp["shake"], comp["open"], comp["fill"], comp["drop"]])
    yaml += transform(root_t, root, 0, [grip_t])
    yaml += link + bottle_toggle + shake + open_toggle + fill_toggle + drop_toggle
    yaml += game_object(grip, "Grip", [grip_t])
    yaml += transform(grip_t, grip, root_t, [glass_t, liquid_t, sensor_t, mouth_t], pos=(palm, 0.02, -grip_y), rot=(0.7071068, 0, 0, 0.7071068), euler=(90, 0, 0))
    yaml += game_object(glass, "Glass", [glass_t, glass_mf, glass_mr])
    yaml += transform(glass_t, glass, grip_t, [])
    yaml += mesh_filter(glass_mf, glass, glass_mesh) + mesh_renderer(glass_mr, glass, glass_mat)
    yaml += game_object(liquid, "Liquid", [liquid_t, liquid_mf, liquid_mr])
    yaml += transform(liquid_t, liquid, grip_t, [])
    yaml += mesh_filter(liquid_mf, liquid, liquid_mesh) + mesh_renderer(liquid_mr, liquid, liquid_mat)
    yaml += game_object(sensor, "Shake Sensor", [sensor_t, sensor_pb])
    yaml += transform(sensor_t, sensor, grip_t, [send_t], pos=(0, round(0.5 * height, 4), 0))
    yaml += physbone(sensor_pb, sensor, sensor_t)
    yaml += game_object(send, "Shake Sensor End", [send_t])
    yaml += transform(send_t, send, sensor_t, [], pos=(0, -0.05, 0))
    # Mouth: a contact receiver on the lip of the bottle for the avatar's own default Head
    # sender. Tip the open bottle to your mouth and the drink layer sips the fill down.
    yaml += game_object(mouth, "Mouth", [mouth_t, mouth_rc])
    yaml += transform(mouth_t, mouth, grip_t, [], pos=(0, round(height, 4), 0))
    yaml += contact_receiver(mouth_rc, mouth, mouth_t, 0.06)

    rel = "Prefabs/OTT Bottle - " + name + ".prefab"
    write(PKG + "/" + rel, yaml)
    write_meta(PKG + "/" + rel, stable_guid("prefab:" + name), "PrefabImporter:\n  externalObjects: {}\n  userData: \n  assetBundleName: \n  assetBundleVariant: \n")
    return rel

# ---------------------------------------------------------------- run
if __name__ == "__main__":
    for d in ["Materials", "Prefabs", "Animations"]:
        p = PKG + "/" + d
        if not os.path.exists(p + ".meta"):
            write_meta(p, stable_guid("folder:" + d), FOLDER_META)
    for b in bottles:
        for k in ("glass", "liquid"):
            if b[k]["mat"] not in mat_guid:
                make_material(b[k]["mat"])
    for b in bottles:
        print(make_prefab(b))
    print(len(mat_guid), "materials")
