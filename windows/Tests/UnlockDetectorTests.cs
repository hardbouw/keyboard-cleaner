using UnlockCore;
using Xunit;

public class UnlockDetectorTests
{
    private const int L = UnlockDetector.LeftCtrl, R = UnlockDetector.RightCtrl, Q = UnlockDetector.Q, A = 0x41, Shift = 0xA0, Alt = 0xA5;
    private readonly UnlockDetector _d = new();

    [Fact] public void CtrlQUnlocksAfterTwoSeconds()
    {
        _d.KeyDown(L, 0); _d.KeyDown(Q, 1);
        Assert.Equal(Hold.CtrlQ, _d.Hold);
        Assert.Equal(0.5, _d.Progress(2), 3);
        Assert.Equal(1, _d.Progress(3));
    }
    [Fact] public void RepeatsDoNotRestartTheHold()
    {
        _d.KeyDown(L, 0); _d.KeyDown(Q, 0);
        for (double t = 0.5; t < 2; t += 0.03) _d.KeyDown(Q, t);
        Assert.Equal(1, _d.Progress(2));
    }
    [Fact] public void LettingGoStartsOver()
    {
        _d.KeyDown(R, 0); _d.KeyDown(Q, 0); _d.KeyUp(Q, 1.9);
        Assert.Equal(0, _d.Progress(3));
        _d.KeyDown(Q, 3);
        Assert.Equal(0.5, _d.Progress(4), 3);
    }
    [Fact] public void BothCtrlsUnlock()
    {
        _d.KeyDown(L, 0);
        Assert.Equal(0, _d.Progress(5));
        _d.KeyDown(R, 5);
        Assert.Equal(1, _d.Progress(7));
    }
    [Fact] public void QAloneDoesNothing() { _d.KeyDown(Q, 0); Assert.Equal(0, _d.Progress(9)); }
    [Theory, InlineData(A), InlineData(Shift), InlineData(Alt)]
    public void AnyOtherKeySpoilsIt(int other)
    {
        _d.KeyDown(L, 0); _d.KeyDown(Q, 0); _d.KeyDown(other, 1);
        Assert.Equal(0, _d.Progress(9));
        _d.KeyUp(other, 10);
        Assert.Equal(0.5, _d.Progress(11), 3);
    }
    [Fact] public void AltGrIsNotCtrl() { _d.KeyDown(L, 0); _d.KeyDown(Alt, 0); _d.KeyDown(Q, 0); Assert.Equal(0, _d.Progress(9)); }
    [Fact] public void ButtonUnlocksEvenWithKeysWiped()
    {
        _d.KeyDown(A, 0); _d.SetButton(true, 1);
        Assert.Equal(1, _d.Progress(3));
        _d.SetButton(false, 4);
        Assert.Equal(0, _d.Progress(9));
    }
    [Fact] public void IdleOnlyWhenEverythingIsReleased()
    {
        _d.KeyDown(L, 0); _d.KeyDown(Q, 0); _d.KeyUp(Q, 3); Assert.False(_d.IsIdle);
        _d.KeyUp(L, 3); Assert.True(_d.IsIdle);
    }
    [Fact] public void ResetForgetsStuckKeys() { _d.KeyDown(Alt, 0); _d.KeyDown(L, 0); _d.Reset(); Assert.True(_d.IsIdle); _d.KeyDown(L, 1); _d.KeyDown(Q, 1); Assert.Equal(1, _d.Progress(3)); }
}
