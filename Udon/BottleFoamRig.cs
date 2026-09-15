// UDONSHARP is a scripting define the VRChat Worlds SDK adds to the project; the
// Avatars SDK does not, so this file compiles to nothing in an avatar project and the
// shaders, meshes and materials of the package stay usable there (see README, Avatars).
#if UDONSHARP
using UdonSharp;
using UnityEngine;
using VRC.SDKBase;

[UdonBehaviourSyncMode(BehaviourSyncMode.NoVariableSync)]
/// <summary>
/// Foam test rig. Puts every driven bottle under it through a scripted state at play
/// start so the foam of all liquid variants can be compared side by side. A station's
/// name says what happens to it (1 Open, 2 Shake, 3 Tilt, 4 Lying, 5 Empty, 6 Sealed),
/// its parent row is the variant. Debug only: keep the rig inactive or out of the
/// shipped scene. It has to be active when play starts, because the bottles under it
/// initialise on the local player's join like every other bottle.
/// Developed by Cyrie.
/// </summary>
public class BottleFoamRig : UdonSharpBehaviour
{
    #region Serialized Fields
    [SerializeField, Tooltip("Seconds after start before the stations are staged (the drivers need to have initialised)")]
    private float startDelay = 2f;
    [SerializeField, Tooltip("How long the Shake and Sealed stations are shaken (s)")]
    private float shakeSeconds = 1.5f;
    [SerializeField, Tooltip("Shake amplitude (m)")]
    private float shakeAmplitude = 0.04f;
    [SerializeField, Tooltip("Tilt station angle from upright (degrees)")]
    private float tiltAngle = 55f;
    [SerializeField, Tooltip("Pour angle for the Empty stations (degrees from upright)")]
    private float pourAngle = 110f;
    [SerializeField, Tooltip("How long the Empty stations pour before standing up again (s)")]
    private float pourSeconds = 5f;
    [SerializeField, Tooltip("Activate debug logging")]
    private bool debugMode = false;
    #endregion Serialized Fields

    #region Private Fields & Constants
    private BottleLiquidDriver[] _drivers;
    private Transform[] _tfs;
    private int[] _kind;
    private Vector3[] _home;
    private float _t0 = -1f;
    private bool _running = false;
    private bool _terminate = false;
    private bool _opened = false;
    private bool _stood = false;
    private const float TICK = 0.083f;
    private const int KIND_OPEN = 0;
    private const int KIND_SHAKE = 1;
    private const int KIND_TILT = 2;
    private const int KIND_LYING = 3;
    private const int KIND_EMPTY = 4;
    private const int KIND_SEALED = 5;
    #endregion Private Fields & Constants

    #region EditorTest
#if UNITY_EDITOR
    public void _EDITOR_TEST()
    {
        _u_Collect();
        if (_drivers.Length == 0)
        {
            Debug.LogError("[BottleFoamRig] No driven bottles under the rig");
        }
        // one pass of the staging with the clock at zero, then everything home
        _t0 = Time.timeSinceLevelLoad - startDelay;
        _opened = false;
        _stood = false;
        _u_Stage(0f);
        _u_Stage(pourSeconds + shakeSeconds + 1f);
        for (int i = 0; i < _tfs.Length; i++)
        {
            _tfs[i].localPosition = _home[i];
            _tfs[i].localRotation = Quaternion.identity;
        }
    }
#endif
    #endregion EditorTest

    public override void OnPlayerJoined(VRCPlayerApi player)
    {
        if (player.isLocal)
        {
            _u_Run();
        }
    }

    /// <summary>
    /// Collects the stations and starts the staging clock; safe to call again, a
    /// running rig ignores it.
    /// </summary>
    public void _u_Run()
    {
        if (_running) { }
        else
        {
            _u_Collect();
            _running = true;
            _terminate = false;
            _opened = false;
            _stood = false;
            _t0 = Time.timeSinceLevelLoad;
            SendCustomEventDelayedSeconds(nameof(_u_Tick), startDelay);
            if (debugMode) Debug.Log("[BottleFoamRig] " + _drivers.Length + " stations");
        }
    }

    public void _u_Stop()
    {
        _terminate = true;
    }

    private void _u_Collect()
    {
        _drivers = GetComponentsInChildren<BottleLiquidDriver>();
        int n = _drivers.Length;
        _tfs = new Transform[n];
        _kind = new int[n];
        _home = new Vector3[n];
        for (int i = 0; i < n; i++)
        {
            Transform tf = _drivers[i].transform;
            _tfs[i] = tf;
            _home[i] = tf.localPosition;
            string nm = tf.gameObject.name;
            int k = KIND_OPEN;
            if (nm.StartsWith("2")) k = KIND_SHAKE;
            if (nm.StartsWith("3")) k = KIND_TILT;
            if (nm.StartsWith("4")) k = KIND_LYING;
            if (nm.StartsWith("5")) k = KIND_EMPTY;
            if (nm.StartsWith("6")) k = KIND_SEALED;
            _kind[i] = k;
        }
    }

    public void _u_Tick()
    {
        if (_terminate)
        {
            _running = false;
        }
        else
        {
            float t = Time.timeSinceLevelLoad - _t0 - startDelay;
            _u_Stage(t);
            if (t < pourSeconds + shakeSeconds + 1f)
            {
                SendCustomEventDelayedSeconds(nameof(_u_Tick), TICK);
            }
            else
            {
                _running = false;
                if (debugMode) Debug.Log("[BottleFoamRig] Staged");
            }
        }
    }

    /// <summary>
    /// One step of the staging at rig time t: opens everything but the sealed
    /// stations once, wiggles the shaken ones for shakeSeconds, lays the tilted
    /// ones over, pours the empty ones and stands them up again.
    /// </summary>
    private void _u_Stage(float t)
    {
        bool shaking = t < shakeSeconds;
        for (int i = 0; i < _drivers.Length; i++)
        {
            int k = _kind[i];
            Transform tf = _tfs[i];
            if (_opened) { }
            else
            {
                if (k == KIND_SEALED) { }
                else _drivers[i]._u_SetOpened(true);
                if (k == KIND_TILT) tf.localRotation = Quaternion.Euler(0f, 0f, tiltAngle);
                if (k == KIND_LYING) tf.localRotation = Quaternion.Euler(0f, 0f, 90f);
                if (k == KIND_EMPTY) tf.localRotation = Quaternion.Euler(0f, 0f, pourAngle);
            }
            if (k == KIND_SHAKE || k == KIND_SEALED)
            {
                if (shaking)
                {
                    float w = t * 18.8f;
                    tf.localPosition = _home[i] + new Vector3(Mathf.Sin(w), 0f, 0.5f * Mathf.Cos(w * 1.3f)) * shakeAmplitude;
                    tf.localRotation = Quaternion.Euler(12f * Mathf.Sin(w * 0.9f), 0f, 0f);
                }
                else
                {
                    tf.localPosition = _home[i];
                    tf.localRotation = Quaternion.identity;
                }
            }
            if (k == KIND_EMPTY && t >= pourSeconds)
            {
                if (_stood) { }
                else tf.localRotation = Quaternion.identity;
            }
        }
        _opened = true;
        if (t >= pourSeconds) _stood = true;
    }
}
#endif
