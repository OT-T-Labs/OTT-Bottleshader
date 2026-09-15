// UDONSHARP is a scripting define the VRChat Worlds SDK adds to the project; the
// Avatars SDK does not, so this file compiles to nothing in an avatar project and the
// shaders, meshes and materials of the package stay usable there (see README, Avatars).
#if UDONSHARP
using UdonSharp;
using UnityEngine;
using VRC.SDKBase;

[UdonBehaviourSyncMode(BehaviourSyncMode.Manual)]
/// <summary>
/// Late-joiner catch-up for BottleLiquidDriver: one bottle's fill and opened state
/// as manually synced variables. It lives on a CHILD of the pickup root because
/// VRCObjectSync on the root refuses to share its object with a manually synced
/// behaviour (the SDK upload check flags it as an error), and the driver has to stay
/// on the root for the pickup events. The driver pushes here on every state change
/// and a few times a second while pouring; live changes travel as the driver's
/// NetworkCalling event, so this only has to be right for whoever joins later.
/// Developed by Cyrie.
/// </summary>
public class BottleLiquidSync : UdonSharpBehaviour
{
    #region Serialized Fields
    [SerializeField, Tooltip("The driver on the pickup root this carries the state for")]
    private BottleLiquidDriver driver;
    [SerializeField, Tooltip("Activate debug logging")]
    private bool debugMode = false;
    #endregion Serialized Fields

    #region Private Fields
    [UdonSynced] private float _fill = 0.7f;
    [UdonSynced] private bool _opened = false;
    #endregion Private Fields

    #region EditorTest
#if UNITY_EDITOR
    public void _EDITOR_TEST()
    {
        float keepFill = _fill;
        bool keepOpened = _opened;
        _u_Push(0.25f, true);
        if (_fill != 0.25f || !_opened)
        {
            Debug.LogError("[BottleLiquidSync] Push did not land: " + _fill + " " + _opened);
        }
        OnDeserialization();
        _u_Push(keepFill, keepOpened);
    }
#endif
    #endregion EditorTest

    /// <summary>
    /// Called by the driver whenever the state changes. Takes ownership first,
    /// because the writer has to be the one everybody else and every later joiner
    /// reads from, then ships the values once.
    /// </summary>
    public void _u_Push(float fill, bool opened)
    {
        _fill = fill;
        _opened = opened;
        VRCPlayerApi local = Networking.LocalPlayer;
        if (local != null)
        {
            if (Networking.IsOwner(local, gameObject)) { }
            else Networking.SetOwner(local, gameObject);
            RequestSerialization();
            if (debugMode) Debug.Log("[BottleLiquidSync] Pushed fill " + fill + " opened " + opened);
        }
    }

    /// <summary>
    /// Lands on late joiners and on everybody else after a push. Quiet on purpose:
    /// the driver's catch-up path stamps the state without popping the cap, since
    /// a bottle opened minutes ago must not pop again when the packet arrives.
    /// </summary>
    public override void OnDeserialization()
    {
        if (driver != null)
        {
            driver._u_ApplyCatchUp(_fill, _opened);
        }
    }
}
#endif
