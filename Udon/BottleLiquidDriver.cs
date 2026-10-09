// UDONSHARP is a scripting define the VRChat Worlds SDK adds to the project; the
// Avatars SDK does not, so this file compiles to nothing in an avatar project and the
// shaders, meshes and materials of the package stay usable there (see README, Avatars).
#if UDONSHARP
using UdonSharp;
using UnityEngine;
using VRC.SDKBase;
using VRC.SDK3.Components;
using VRC.SDK3.UdonNetworkCalling;
using VRC.Udon.Common.Interfaces;

[UdonBehaviourSyncMode(BehaviourSyncMode.NoVariableSync)]
/// <summary>
/// Slosh driver for the OTT Labs/Bottle Liquid PC shader. Samples the bottle
/// transform on a ~12 Hz delayed loop (idle ticks early-out after a cheap
/// moved-check), advances the damped-oscillator state in closed form, adds
/// kicks from velocity and lean changes, and stamps epoch parameters to the
/// liquid renderer; the shader animates continuously between stamps. The slosh
/// itself runs locally on every client (the pickup transform is already synced).
/// Fill level and opened state are gameplay state, not motion, so those two are
/// synced for drinking scripts and late joiners. Use (click) while holding pops
/// the crown cap, an opened bottle tilted past the pour angle drains on its own,
/// which is the drinking, and using it again corks it back up with a fresh fill.
/// Opening, corking and any scripted fill change go out as a NetworkCalling event so
/// every client runs the same code path; late joiners catch up from the manually
/// synced variables on a BottleLiquidSync child. This behaviour syncs no variables of
/// its own because VRCObjectSync sits on the same GameObject and refuses a manually
/// synced neighbour; set syncState false to own the networking yourself. Place on the
/// pickup root so OnPickup/OnDrop fire.
/// Developed by Cyrie.
/// </summary>
public class BottleLiquidDriver : UdonSharpBehaviour
{
    #region Serialized Fields
    [SerializeField, Tooltip("Renderer using the OTT Labs/Bottle Liquid PC material")]
    private MeshRenderer liquidRenderer;
    [SerializeField, Tooltip("Optional glass renderer; gets the same surface state so it can light up with the liquid")]
    private MeshRenderer glassRenderer;
    [SerializeField, Tooltip("Optional far LOD renderers (a cheap stand-in under a LODGroup with the liquid and glass): they get the glass's surface state too, so their fill line, slosh and cap follow the bottle")]
    private MeshRenderer[] farRenderers;
    [SerializeField, Range(0f, 1f), Tooltip("Fill fraction stamped at init (0 = empty, 1 = full)")]
    private float fillFraction = 0.7f;
    [SerializeField, Tooltip("Sample loop interval (seconds)")]
    private float tickInterval = 0.083f;
    [SerializeField, Tooltip("Slope velocity kick per m/s of velocity change (signed)")]
    private float kickAccel = -2.5f;
    [SerializeField, Tooltip("Slope velocity kick per unit of container lean change (signed)")]
    private float kickTilt = 12f;
    [SerializeField, Tooltip("Per-axis kick clamp (slope/s)")]
    private float maxKick = 3f;
    [SerializeField, Tooltip("Slope velocity clamp (slope/s)")]
    private float maxSlopeVelocity = 8f;
    [SerializeField, Tooltip("Agitation added per m/s of velocity change")]
    private float agitationVelGain = 0.6f;
    [SerializeField, Tooltip("Agitation added per unit of lean change")]
    private float agitationTiltGain = 1.5f;
    [SerializeField, Tooltip("Movement below this adds no agitation at all (rejects nudges and carry wobble)")]
    private float agitationThreshold = 0.35f;
    [SerializeField, Tooltip("Slosh kick below this is dropped (rejects nudges); gentle tilts still pour")]
    private float kickThreshold = 0.25f;
    [SerializeField, Tooltip("Impulse ripple added per unit of slosh kick")]
    private float rippleGain = 0.4f;
    [SerializeField, Tooltip("Position deadzone per tick (m), rejects sync jitter")]
    private float deadzonePos = 0.005f;
    [SerializeField, Tooltip("Lean deadzone per tick, rejects sync jitter")]
    private float deadzoneTilt = 0.01f;
    [SerializeField, Tooltip("Still ticks before the oscillator bookkeeping goes dormant")]
    private int settleTicks = 10;
    [SerializeField, Tooltip("Bottle starts opened (an opened bottle keeps fizzing)")]
    private bool startOpened = false;
    [SerializeField, Range(0f, 1f), Tooltip("Agitation kick when the bottle is opened (the pop)")]
    private float openFizzKick = 0.35f;
    [SerializeField, Tooltip("Pickup whose Use pops the cap; left empty the driver takes the one on this object")]
    private VRCPickup pickup;
    [SerializeField, Range(0f, 180f), Tooltip("Tilt from upright past which an opened bottle starts to pour (degrees)")]
    private float drinkTiltDegrees = 55f;
    [SerializeField, Tooltip("Fill drained per second at a full tip")]
    private float drinkRate = 0.5f;
    [SerializeField, Tooltip("Drain only while somebody is holding it (off = an opened bottle also empties lying down)")]
    private bool drinkOnlyWhenHeld = true;
    [SerializeField, Range(0f, 3f), Tooltip("Agitation stirred up per second of pouring")]
    private float drinkFizz = 0.8f;
    [SerializeField, Tooltip("Looping glug played while pouring; needs spatialBlend 1 and a VRCSpatialAudioSource, or it goes out flat across the whole world")]
    private AudioSource drinkAudio;
    [SerializeField, Range(0f, 1f), Tooltip("Glug volume at a full tip; it tracks the pour rate below that")]
    private float drinkVolume = 0.85f;
    [SerializeField, Tooltip("Use prompt while the bottle is still capped")]
    private string closedUseText = "Open";
    [SerializeField, Tooltip("Use prompt once it is open")]
    private string openedUseText = "Cork";
    [SerializeField, Tooltip("Corking an opened bottle puts a fresh one back (refills to the authored fill)")]
    private bool refillOnCork = true;
    [SerializeField, Tooltip("Sync fill and opened state (off = the caller handles networking)")]
    private bool syncState = true;
    [SerializeField, Tooltip("BottleLiquidSync on a CHILD object: the manually synced fill and opened state late joiners land on (cannot sit on the pickup root next to VRCObjectSync)")]
    private BottleLiquidSync stateSync;
    [SerializeField, Tooltip("While pouring, the owner re-asserts the fill through the synced state this often (seconds)")]
    private float pourSyncInterval = 0.5f;
    [SerializeField, Tooltip("Activate debug logging")]
    private bool debugMode = false;
    #endregion Serialized Fields

    #region Private Fields & Constants
    private Transform _liquidTf;
    private MaterialPropertyBlock _mpb;
    private MaterialPropertyBlock _glassMpb;
    private bool _hasGlass = false;
    private bool _hasFar = false;
    private bool _needsInit = true;
    private bool _ready = false;
    private bool _loopStopped = true;
    private bool _terminateLoop = false;
    private bool _active = false;
    private int _stillTicks = 0;
    private float _omega = 16f;
    private float _damp = 1.1f;
    private float _agitationDecay = 0.4f;
    private float _impulseOmega = 34f;
    private float _impulseDamp = 2.5f;
    private float _maxSlope = 0.35f;
    private float _sx, _sz, _sdx, _sdz;
    private float _epoch = -1f;
    private float _agAmp = 0f;
    private float _agEpoch = -1f;
    private float _impAmp = 0f;
    private float _impEpoch = -1f;
    private float _impPhase = 0f;
    private bool _opened = false;
    private bool _hasPickup = false;
    private bool _hasDrinkAudio = false;
    private bool _pouring = false;
    private float _drinkCos = 0.574f;
    private float _fullFill = 0.7f;
    private bool _hasSync = false;
    private float _lastPourSync = -1f;
    private Vector3 _lastPos;
    private Vector3 _lastVel;
    private float _lastLeanX, _lastLeanZ;
    private float _lastTickTime;
    private Vector3 _foamUpLag = Vector3.up;
    private float _foamLagStamp = -1f;
    private float _foamClingLag = 1.5f;
    private float _foamFill = 0.7f;
    private float _foamFillStamp = -1f;
    private float _foamDissolve = 8f;
    private const float TWO_PI = 6.2831853f;
    #endregion Private Fields & Constants

    #region Public State
    public float Fill { get { return fillFraction; } }
    public bool Opened { get { return _opened; } }
    public bool Pouring { get { return _pouring; } }
    #endregion Public State

    #region EditorTest
#if UNITY_EDITOR
    public void _EDITOR_TEST()
    {
        _u_Initialize();
        if (_ready)
        {
            float now = Time.timeSinceLevelLoad;
            _u_AdvanceState(now);
            _sdx = Mathf.Clamp(_sdx + Random.Range(-2f, 2f), -maxSlopeVelocity, maxSlopeVelocity);
            _sdz = Mathf.Clamp(_sdz + Random.Range(-2f, 2f), -maxSlopeVelocity, maxSlopeVelocity);
            _agAmp = Mathf.Min(1f, _u_AgitationNow(now) + 0.5f);
            _agEpoch = now;
            _u_AdvanceImpulse(now);
            _impAmp = Mathf.Min(1f, _impAmp + 0.5f);
            _u_StampAll();
            _u_Escalate();

            // restored, so repeat runs land on the same state
            float keepFill = fillFraction;
            bool keepOpened = _opened;
            bool keepHeldOnly = drinkOnlyWhenHeld;
            drinkOnlyWhenHeld = false;
            _u_SetOpened(false);
            OnPickupUseDown();
            _u_Drink(0.1f);
            _u_PourTick(now, 0.1f, Vector3.down);
            // upright again, so the test does not leave the glug looping
            _u_PourTick(now, 0.1f, Vector3.up);
            OnPickupUseDown();
            if (refillOnCork && fillFraction < _fullFill - 0.001f)
            {
                Debug.LogError("[BottleLiquid] Corking did not refill: " + fillFraction);
            }
            drinkOnlyWhenHeld = keepHeldOnly;
            _u_SetFillFraction(keepFill);
            _u_SetOpened(keepOpened);
        }
    }
#endif
    #endregion EditorTest

    /// <summary>
    /// Real init after the local player exists, per the entrypoint rules.
    /// </summary>
    public override void OnPlayerJoined(VRCPlayerApi player)
    {
        if (player.isLocal)
        {
            _u_Initialize();
            _u_StartLoop();
        }
    }

    public override void OnPickup()
    {
        _u_Escalate();
    }

    public override void OnDrop()
    {
        _u_Escalate();
    }

    /// <summary>
    /// Use (click) while holding pops the crown cap, and again corks it back up.
    /// Corking hands back a fresh bottle rather than resealing a half-drunk one,
    /// which is what makes the prop reusable without anyone having to reset it.
    /// </summary>
    public override void OnPickupUseDown()
    {
        if (_ready)
        {
            bool corking = _opened;
            float fill = (corking && refillOnCork) ? _fullFill : fillFraction;
            // one event for both, because corking IS the refill: sending them
            // separately lets a remote client see a corked empty bottle for a
            // packet and then watch it fill itself
            _u_ChangeState(fill, !_opened);
        }
    }

    /// <summary>
    /// Wakes the oscillator bookkeeping and takes one immediate sample.
    /// </summary>
    public void _u_Escalate()
    {
        if (_ready)
        {
            _active = true;
            _stillTicks = 0;
            _u_Sample();
        }
    }

    /// <summary>
    /// Sets the fill fraction (0 = empty, 1 = full). Drinking-script hook.
    /// </summary>
    public void _u_SetFillFraction(float fill)
    {
        _u_ChangeState(fill, _opened);
    }

    /// <summary>
    /// Takes a sip: lowers the fill by amount, never below empty.
    /// </summary>
    public void _u_Drink(float amount)
    {
        _u_SetFillFraction(fillFraction - amount);
    }

    /// <summary>
    /// Opens or closes the bottle. A closed one settles still after a shake; an
    /// opened one keeps outgassing, and opening pops a burst of fizz.
    /// </summary>
    public void _u_SetOpened(bool opened)
    {
        _u_ChangeState(fillFraction, opened);
    }

    /// <summary>
    /// The one way gameplay state changes. Applies it here, updates the catch-up
    /// variables, then relays it so every other client runs the SAME path rather
    /// than reading the new values out of a sync packet: the pop is a burst of
    /// agitation stamped at the moment of opening, and a client that only sees
    /// _netOpened flip has no moment to stamp it at, so the bottle used to pop
    /// for the drinker and quietly change state for everybody else.
    /// </summary>
    private void _u_ChangeState(float fill, bool opened)
    {
        _u_ApplyState(fill, opened);
        _u_PushSync();
        if (syncState)
        {
            if (Networking.IsClogged) { }
            else NetworkCalling.SendCustomNetworkEvent((IUdonEventReceiver)this,
                NetworkEventTarget.Others, nameof(ReceiveBottleState), fillFraction, _opened);
        }
    }

    /// <summary>
    /// Open/cork/fill relay. Runs on every client but the one that sent it.
    /// </summary>
    [NetworkCallable(maxEventsPerSecond: 5)]
    public void ReceiveBottleState(float fill, bool opened)
    {
        // The bottle is a pickup, so the player entitled to change it is the one
        // holding it - which in VRChat is the same player as the owner. Both are
        // accepted because the two propagate on their own schedules and either can
        // still be in flight when this lands; a caller who is neither is holding a
        // different bottle, or none.
        VRCPlayerApi caller = NetworkCalling.CallingPlayer;
        bool entitled = false;
        if (Utilities.IsValid(caller))
        {
            entitled = Networking.IsOwner(caller, gameObject);
            if (_hasPickup && Utilities.IsValid(pickup.currentPlayer))
            {
                entitled = entitled || pickup.currentPlayer.playerId == caller.playerId;
            }
        }
        if (entitled)
        {
            _u_ApplyState(fill, opened);
        }
        else if (debugMode)
        {
            Debug.Log("[BottleLiquid] Dropped state from a player who does not hold it");
        }
    }

    /// <summary>
    /// Local half of a state change: no networking, so the relay and the sender
    /// cannot echo each other.
    /// </summary>
    private void _u_ApplyState(float fill, bool opened)
    {
        bool popping = opened && !_opened;
        if (_ready)
        {
            _u_TrackFoamFill(Time.timeSinceLevelLoad);
        }
        fillFraction = Mathf.Clamp01(fill);
        _opened = opened;
        if (_ready)
        {
            if (popping)
            {
                float now = Time.timeSinceLevelLoad;
                _agAmp = Mathf.Min(1f, _u_AgitationNow(now) + openFizzKick);
                _agEpoch = now;
            }
            _u_StampAll();
            _u_Escalate();
        }
        _u_RefreshUseText();
    }

    private void _u_RefreshUseText()
    {
        if (_hasPickup)
        {
            pickup.UseText = _opened ? openedUseText : closedUseText;
        }
    }

    private void _u_PushSync()
    {
        // The root's owner is who the relay accepts state from, so a scripted
        // setter takes it; the values themselves go out once, manually, through
        // the child, which takes its own ownership
        if (syncState && Networking.LocalPlayer != null)
        {
            if (!Networking.IsOwner(Networking.LocalPlayer, gameObject))
            {
                Networking.SetOwner(Networking.LocalPlayer, gameObject);
            }
        }
        if (_hasSync)
        {
            stateSync._u_Push(fillFraction, _opened);
        }
    }

    /// <summary>
    /// Catch-up only, called by the BottleLiquidSync child when its variables land.
    /// The relay carries every change that happens while a client is present, so
    /// this is what a LATE JOINER and the owner's pour corrections land on - and it
    /// stays quiet on purpose: stamping the pop here would fire it again at whatever
    /// moment the packet arrived, on a bottle that was opened minutes ago.
    /// </summary>
    public void _u_ApplyCatchUp(float fill, bool opened)
    {
        if (syncState)
        {
            // a joiner has no foam history and lands on the state as it is; a
            // client that has one keeps its foam subsiding through the correction
            if (_foamFillStamp >= 0f)
            {
                _u_TrackFoamFill(Time.timeSinceLevelLoad);
            }
            else
            {
                _foamFill = Mathf.Clamp01(fill);
            }
            fillFraction = Mathf.Clamp01(fill);
            _opened = opened;
            if (_ready)
            {
                _u_RefreshUseText();
                _u_StampAll();
            }
        }
    }

    private void _u_Initialize()
    {
        if (_needsInit)
        {
            _needsInit = false;
            if (liquidRenderer == null)
            {
                Debug.LogError("[BottleLiquid] No liquid renderer assigned, driver disabled");
            }
            else
            {
                _mpb = new MaterialPropertyBlock();
                _liquidTf = liquidRenderer.transform;
                // The material is the single source of truth for the oscillator
                // constants, so shader and driver can never drift apart
                Material mat = liquidRenderer.sharedMaterial;
                _omega = mat.GetFloat("_SloshOmega");
                _damp = mat.GetFloat("_SloshDamp");
                _agitationDecay = mat.GetFloat("_AgitationDecay");
                _impulseOmega = mat.GetFloat("_ImpulseOmega");
                _impulseDamp = mat.GetFloat("_ImpulseDamp");
                _maxSlope = mat.GetFloat("_MaxSlope");
                _foamClingLag = mat.GetFloat("_FoamClingLag");
                _foamDissolve = mat.GetFloat("_FoamDissolve");
                _foamFill = fillFraction;
                _foamUpLag = _liquidTf.InverseTransformDirection(Vector3.up);
                _lastPos = _liquidTf.position;
                Vector3 up = _liquidTf.up;
                _lastLeanX = up.x;
                _lastLeanZ = up.z;
                _lastVel = Vector3.zero;
                _lastTickTime = Time.timeSinceLevelLoad;
                _hasGlass = glassRenderer != null;
                _hasFar = farRenderers != null && farRenderers.Length > 0;
                if (_hasGlass || _hasFar)
                {
                    // the far renderers solve the same surface as the glass, from the same block
                    _glassMpb = new MaterialPropertyBlock();
                    _u_SyncGlassConstants(mat);
                }
                if (_hasGlass)
                {
                    _u_SyncLabelToLiquid();
                }
                if (pickup == null)
                {
                    pickup = GetComponent<VRCPickup>();
                }
                _hasPickup = pickup != null;
                _hasDrinkAudio = drinkAudio != null;
                if (_hasDrinkAudio)
                {
                    drinkAudio.loop = true;
                    drinkAudio.playOnAwake = false;
                    // a 2D source is heard by the whole instance at full volume no
                    // matter where the bottle is, which is the one thing this must
                    // not do, so the driver asserts it rather than trusting the prefab
                    drinkAudio.spatialBlend = 1f;
                    drinkAudio.Stop();
                }
                _drinkCos = Mathf.Cos(drinkTiltDegrees * Mathf.Deg2Rad);
                _fullFill = fillFraction;
                _opened = startOpened;
                _u_RefreshUseText();
                _hasSync = syncState && stateSync != null;
                if (syncState && stateSync == null)
                {
                    Debug.LogWarning("[BottleLiquid] No BottleLiquidSync child assigned: late joiners will see the authored state until the next change");
                }
                _ready = true;
                _u_StampAll();
                if (debugMode) Debug.Log("[BottleLiquid] Initialized, omega " + _omega + " damp " + _damp);
            }
        }
    }

    /// <summary>
    /// Copies the surface constants from the liquid material onto the glass, so the
    /// two solve the same waterline and cannot be left disagreeing by a stale value
    /// on one of the materials.
    /// </summary>
    private void _u_SyncGlassConstants(Material mat)
    {
        _glassMpb.SetVector("_BoundsY", mat.GetVector("_BoundsY"));
        _glassMpb.SetFloat("_NeckStartY", mat.GetFloat("_NeckStartY"));
        _glassMpb.SetFloat("_NeckY", mat.GetFloat("_NeckY"));
        _glassMpb.SetFloat("_NeckRadius", mat.GetFloat("_NeckRadius"));
        _glassMpb.SetFloat("_ProfileOn", mat.GetFloat("_ProfileOn"));
        Texture profile = mat.GetTexture("_ProfileTex");
        if (profile != null)
        {
            _glassMpb.SetTexture("_ProfileTex", profile);
        }
        _glassMpb.SetFloat("_SloshOmega", _omega);
        _glassMpb.SetFloat("_SloshDamp", _damp);
        _glassMpb.SetFloat("_MaxSlope", _maxSlope);
        _glassMpb.SetFloat("_AgitationDecay", _agitationDecay);
        _glassMpb.SetFloat("_Carbonation", mat.GetFloat("_Carbonation"));
        _glassMpb.SetFloat("_FizzSettle", mat.GetFloat("_FizzSettle"));
        _glassMpb.SetFloat("_OpenFizz", mat.GetFloat("_OpenFizz"));
        _glassMpb.SetFloat("_FoamHeight", mat.GetFloat("_FoamHeight"));
        _glassMpb.SetFloat("_FoamHeightAgit", mat.GetFloat("_FoamHeightAgit"));
        _glassMpb.SetFloat("_FoamMaxShare", mat.GetFloat("_FoamMaxShare"));
        _glassMpb.SetFloat("_FoamSettle", mat.GetFloat("_FoamSettle"));
        _glassMpb.SetFloat("_FoamResidual", mat.GetFloat("_FoamResidual"));
        // the glass glows in the colour the pour scatters, so it tracks the liquid;
        // a pour that emits hands the glass its own light instead
        Vector4 glowColor = mat.GetVector("_ScatterColor");
        if (mat.HasProperty("_Glow"))
        {
            if (mat.GetFloat("_Glow") > 0.001f)
            {
                glowColor = mat.GetVector("_GlowColor");
            }
        }
        _glassMpb.SetVector("_LiquidGlowColor", glowColor);
    }

    /// <summary>
    /// Copies the label print and its projection from the glass onto the pour, so the
    /// back of the far label can be stood up behind the beer without the two ever
    /// disagreeing about which print it is or where it is wrapped.
    /// </summary>
    private void _u_SyncLabelToLiquid()
    {
        Material gmat = glassRenderer.sharedMaterial;
        _mpb.SetTexture("_LabelTex", gmat.GetTexture("_LabelTex"));
        _mpb.SetFloat("_LabelRotate", gmat.GetFloat("_LabelRotate"));
        _mpb.SetVector("_ProjectY", gmat.GetVector("_ProjectY"));
    }

    private void _u_StartLoop()
    {
        if (_ready)
        {
            if (_loopStopped)
            {
                _loopStopped = false;
                SendCustomEventDelayedFrames(nameof(_u_Tick), 1);
            }
            _terminateLoop = false;
        }
    }

    private void _u_StopLoop()
    {
        _terminateLoop = true;
    }

    public void _u_Tick()
    {
        if (_terminateLoop)
        {
            _loopStopped = true;
        }
        else
        {
            _u_Sample();
            SendCustomEventDelayedSeconds(nameof(_u_Tick), tickInterval);
        }
    }

    private void _u_Sample()
    {
        float now = Time.timeSinceLevelLoad;
        float dt = now - _lastTickTime;
        if (dt > 0.004f)
        {
            Vector3 pos = _liquidTf.position;
            Vector3 up = _liquidTf.up;
            Vector3 vel = (pos - _lastPos) / dt;
            Vector3 dvel = vel - _lastVel;
            float dlx = up.x - _lastLeanX;
            float dlz = up.z - _lastLeanZ;
            float leanDelta = Mathf.Abs(dlx) + Mathf.Abs(dlz);
            bool moved = Vector3.Distance(pos, _lastPos) > deadzonePos || leanDelta > deadzoneTilt;

            if (moved)
            {
                _active = true;
                _stillTicks = 0;
                _u_AdvanceState(now);
                float kx = Mathf.Clamp(kickAccel * dvel.x + kickTilt * dlx, -maxKick, maxKick);
                float kz = Mathf.Clamp(kickAccel * dvel.z + kickTilt * dlz, -maxKick, maxKick);
                // Soft knee, not a hard gate: subtracting the threshold and keeping
                // the remainder means a real shake is barely damped while a nudge
                // or the wobble of simply carrying the bottle lands on nothing.
                float kMag = Mathf.Sqrt(kx * kx + kz * kz);
                if (kMag > kickThreshold)
                {
                    float kScale = (kMag - kickThreshold) / kMag;
                    kx *= kScale;
                    kz *= kScale;
                }
                else
                {
                    kx = 0f;
                    kz = 0f;
                }
                _sdx = Mathf.Clamp(_sdx + kx, -maxSlopeVelocity, maxSlopeVelocity);
                _sdz = Mathf.Clamp(_sdz + kz, -maxSlopeVelocity, maxSlopeVelocity);
                float sMag = Mathf.Sqrt(_sx * _sx + _sz * _sz);
                if (sMag > _maxSlope)
                {
                    float scale = _maxSlope / sMag;
                    _sx *= scale;
                    _sz *= scale;
                }

                float agKick = agitationVelGain * dvel.magnitude
                             + agitationTiltGain * leanDelta
                             - agitationThreshold;
                if (agKick > 0f)
                {
                    _agAmp = Mathf.Min(1f, _u_AgitationNow(now) + agKick);
                    _agEpoch = now;
                }
                float kickMag = Mathf.Abs(kx) + Mathf.Abs(kz);
                if (kickMag > 0.2f)
                {
                    _u_AdvanceImpulse(now);
                    _impAmp = Mathf.Min(1f, _impAmp + rippleGain * kickMag);
                }
                // Foam residue: the line the foam is left on trails the real one
                // by _FoamClingLag. Advanced on every move; the shader closes the
                // gap from the stamp while the bottle rests.
                _u_TrackFoamUp(now);
                _u_StampAll();
            }
            else if (_active)
            {
                _u_AdvanceState(now);
                float energy = _omega * _omega * (_sx * _sx + _sz * _sz) + _sdx * _sdx + _sdz * _sdz;
                if (energy < 0.001f && _u_AgitationNow(now) < 0.02f)
                {
                    _stillTicks++;
                    if (_stillTicks >= settleTicks)
                    {
                        _active = false;
                        if (debugMode) Debug.Log("[BottleLiquid] Settled, dormant");
                    }
                }
                else
                {
                    _stillTicks = 0;
                }
            }

            _u_PourTick(now, dt, up);

            _lastPos = pos;
            _lastVel = vel;
            _lastLeanX = up.x;
            _lastLeanZ = up.z;
            _lastTickTime = now;
        }
    }

    /// <summary>
    /// Drains an opened bottle that is tilted past the pour angle. Runs on the
    /// owner only: the holder of a pickup already is the owner, and letting every
    /// client drain its own copy would spend the same beer several times over and
    /// then fight the sync about it.
    /// </summary>
    private void _u_PourTick(float now, float dt, Vector3 up)
    {
        // Whether it LOOKS and SOUNDS like it is pouring is decided on every client,
        // from state every client already has: opened and fill are synced, and the
        // transform is synced by VRCObjectSync. Every client drains its own copy
        // too, so the level slides smoothly for everybody; the owner's copy is the
        // one that counts, and it re-asserts itself through the synced state every
        // pourSyncInterval and once more when the pour ends. A manually synced
        // value cannot carry a continuous drain on its own: left to the owner alone
        // the others would step down in half-second jumps between packets.
        bool pouring = _opened && fillFraction > 0f && up.y < _drinkCos;
        if (pouring && drinkOnlyWhenHeld)
        {
            pouring = _hasPickup && pickup.IsHeld;
        }
        // 0 at the pour angle and 1 by the time it is well past horizontal, so
        // a sip is a tip rather than a switch that empties at one rate
        float flow = Mathf.Clamp01((_drinkCos - up.y) / (_drinkCos + 0.5f));

        bool owner = true;
        if (syncState)
        {
            owner = Networking.LocalPlayer != null
                 && Networking.IsOwner(Networking.LocalPlayer, gameObject);
        }
        if (pouring)
        {
            _u_TrackFoamFill(now);
            fillFraction = Mathf.Max(0f, fillFraction - drinkRate * flow * dt);
            if (owner && now - _lastPourSync > pourSyncInterval)
            {
                _lastPourSync = now;
                _u_PushSync();
            }
            if (drinkFizz > 0f)
            {
                _agAmp = Mathf.Min(1f, _u_AgitationNow(now) + drinkFizz * flow * dt);
                _agEpoch = now;
            }
            // the pour is motion, so the oscillator has to stay awake through it
            _active = true;
            _stillTicks = 0;
            _u_StampAll();
        }

        if (_hasDrinkAudio)
        {
            bool started = pouring && !_pouring;
            bool ended = _pouring && !pouring;
            if (started)
            {
                drinkAudio.Play();
            }
            if (ended)
            {
                drinkAudio.Stop();
            }
            if (pouring)
            {
                drinkAudio.volume = drinkVolume * Mathf.Max(flow, 0.25f);
            }
        }
        // the final level goes out once the pour stops, so every copy converges
        if (owner && _pouring && pouring == false)
        {
            _u_PushSync();
        }
        _pouring = pouring;
    }

    /// <summary>
    /// The up the foam's line is keyed to, in object space. It relaxes toward the
    /// bottle's current up over the material's _FoamClingLag, so the residue trails
    /// the receding surface briefly and forgets a wall the liquid has washed over;
    /// the shader continues the same relaxation from the stamp while the bottle
    /// rests. Call on every move.
    /// </summary>
    private void _u_TrackFoamUp(float now)
    {
        Vector3 upNow = _liquidTf.InverseTransformDirection(Vector3.up);
        float e = 0f;
        if (_foamLagStamp >= 0f)
        {
            e = Mathf.Exp(-(now - _foamLagStamp) / _foamClingLag);
        }
        _foamUpLag = Vector3.Slerp(upNow, _foamUpLag, e);
        _foamLagStamp = now;
    }

    /// <summary>
    /// The fill the foam believes in. It relaxes toward the real fill over the
    /// material's _FoamDissolve, on the way down only, so the head a drained bottle
    /// keeps subsides on its own time instead of vanishing with the pour; the
    /// shader closes the same gap from the stamped value. Call BEFORE the fill
    /// changes, so the stamp is the foam fill at the moment of the change.
    /// </summary>
    private void _u_TrackFoamFill(float now)
    {
        float e = 0f;
        if (_foamFillStamp >= 0f)
        {
            e = Mathf.Exp(-(now - _foamFillStamp) / _foamDissolve);
        }
        _foamFill = fillFraction + Mathf.Max(_foamFill - fillFraction, 0f) * e;
        _foamFillStamp = now;
    }

    /// <summary>
    /// Advances the stored oscillator state to now with the same closed form
    /// the shader evaluates, so restamps are position-continuous.
    /// </summary>
    private void _u_AdvanceState(float now)
    {
        if (_epoch >= 0f)
        {
            float tau = now - _epoch;
            float e = Mathf.Exp(-_damp * tau);
            float c = Mathf.Cos(_omega * tau);
            float s = Mathf.Sin(_omega * tau);
            float bx = (_sdx + _damp * _sx) / _omega;
            float bz = (_sdz + _damp * _sz) / _omega;
            float nsx = e * (_sx * c + bx * s);
            float nsz = e * (_sz * c + bz * s);
            _sdx = -_damp * nsx + e * _omega * (bx * c - _sx * s);
            _sdz = -_damp * nsz + e * _omega * (bz * c - _sz * s);
            _sx = nsx;
            _sz = nsz;
        }
        _epoch = now;
    }

    /// <summary>
    /// Re-anchors the impulse envelope at now, carrying amplitude decay and
    /// accumulated phase so the standing wave never jumps on restamp.
    /// </summary>
    private void _u_AdvanceImpulse(float now)
    {
        if (_impEpoch >= 0f)
        {
            float tau = now - _impEpoch;
            _impAmp = _impAmp * Mathf.Exp(-_impulseDamp * tau);
            _impPhase = Mathf.Repeat(_impPhase + _impulseOmega * tau, TWO_PI);
        }
        _impEpoch = now;
    }

    private float _u_AgitationNow(float now)
    {
        if (_agEpoch >= 0f)
        {
            return _agAmp * Mathf.Exp(-_agitationDecay * (now - _agEpoch));
        }
        return 0f;
    }

    private void _u_StampAll()
    {
        // Epochs are Time.timeSinceLevelLoad to match _Time.y in the shader on
        // every client (house _TriggerTime contract)
        _mpb.SetFloat("_SloshEpoch", _epoch);
        _mpb.SetVector("_SloshState", new Vector4(_sx, _sz, _sdx, _sdz));
        _mpb.SetFloat("_AgitationAmp", _agAmp);
        _mpb.SetFloat("_AgitationEpoch", _agEpoch);
        _mpb.SetFloat("_ImpulseAmp", _impAmp);
        _mpb.SetFloat("_ImpulseEpoch", _impEpoch);
        _mpb.SetFloat("_ImpulsePhase", _impPhase);
        _mpb.SetFloat("_Fill", fillFraction);
        _mpb.SetFloat("_Opened", _opened ? 1f : 0f);
        _mpb.SetVector("_FoamUpPrev", new Vector4(_foamUpLag.x, _foamUpLag.y, _foamUpLag.z, 0f));
        _mpb.SetFloat("_FoamUpEpoch", _foamLagStamp);
        _mpb.SetFloat("_FoamFillPrev", _foamFill);
        _mpb.SetFloat("_FoamFillEpoch", _foamFillStamp);
        liquidRenderer.SetPropertyBlock(_mpb);

        if (_hasGlass || _hasFar)
        {
            _glassMpb.SetFloat("_SloshEpoch", _epoch);
            _glassMpb.SetVector("_SloshState", new Vector4(_sx, _sz, _sdx, _sdz));
            _glassMpb.SetFloat("_AgitationAmp", _agAmp);
            _glassMpb.SetFloat("_AgitationEpoch", _agEpoch);
            _glassMpb.SetFloat("_Fill", fillFraction);
            _glassMpb.SetFloat("_FoamFillPrev", _foamFill);
            _glassMpb.SetFloat("_FoamFillEpoch", _foamFillStamp);
            _glassMpb.SetFloat("_Opened", _opened ? 1f : 0f);
            // you open a beer by taking the crown cap off, so the cap follows the
            // opened flag rather than needing its own call
            _glassMpb.SetFloat("_CapOff", _opened ? 1f : 0f);
            if (_hasGlass)
            {
                glassRenderer.SetPropertyBlock(_glassMpb);
            }
            if (_hasFar)
            {
                for (int i = 0; i < farRenderers.Length; i++)
                {
                    if (farRenderers[i] != null)
                    {
                        farRenderers[i].SetPropertyBlock(_glassMpb);
                    }
                }
            }
        }
    }
}
#endif
