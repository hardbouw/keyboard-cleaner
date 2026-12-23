namespace UnlockCore;

public enum Hold { None, CtrlQ, BothCtrls, Button }

/// <summary>
/// Decides when the user has deliberately asked to unlock. The same rules as the Mac app's
/// Sources/UnlockCore/UnlockDetector.swift, with Ctrl in place of Command. Knows nothing about
/// Windows events, so it can be unit tested.
/// </summary>
public sealed class UnlockDetector(double holdSeconds = 2)
{
    public const int Q = 0x51, LeftCtrl = 0xA2, RightCtrl = 0xA3;
    // Shift, Alt and the Windows keys: with any of these down it is not an unlock.
    private static readonly HashSet<int> OtherModifiers = [0x10, 0xA0, 0xA1, 0x12, 0xA4, 0xA5, 0x5B, 0x5C];

    private readonly HashSet<int> _down = [];
    private bool _button;
    private double _holdStart;

    public Hold Hold { get; private set; }

    /// <summary>No key or on-screen button is being held.</summary>
    public bool IsIdle => _down.Count == 0 && !_button;
    public bool IsCtrlDown => _down.Contains(LeftCtrl) || _down.Contains(RightCtrl);
    public bool IsDown(int key) => _down.Contains(key);

    public void KeyDown(int key, double now) { _down.Add(key); Update(now); }
    public void KeyUp(int key, double now) { _down.Remove(key); Update(now); }
    public void SetButton(bool down, double now) { _button = down; Update(now); }

    /// <summary>Forget everything, e.g. after Ctrl+Alt+Del, when key-ups were missed.</summary>
    public void Reset() { _down.Clear(); _button = false; Hold = Hold.None; }

    /// <summary>0 to 1; 1 means unlock.</summary>
    public double Progress(double now) => Hold == Hold.None ? 0 : Math.Clamp((now - _holdStart) / holdSeconds, 0, 1);

    private void Update(double now)
    {
        int ctrls = (_down.Contains(LeftCtrl) ? 1 : 0) + (_down.Contains(RightCtrl) ? 1 : 0);
        int keys = _down.Count - ctrls;
        Hold next =
            _button ? Hold.Button
            : _down.Overlaps(OtherModifiers) ? Hold.None
            : ctrls > 0 && keys == 1 && _down.Contains(Q) ? Hold.CtrlQ
            : ctrls == 2 && keys == 0 ? Hold.BothCtrls
            : Hold.None;
        if (next == Hold) return;
        Hold = next;
        _holdStart = now;
    }
}
