"""Compare the native clock and the phase visible to gameplay at each tick."""
import argparse
import json
import time

from dst_env import Environment


class ClockCheck(Environment):
    def _script(self):
        marker = "    local s=snapshot(tick,prior,index)"
        src = super()._script()
        assert src.count(marker) == 1
        diagnostic = """
    local clock=TheWorld.net.components.clock:OnSave()
    if index==1 or clock.phase~=clockphase or s.phase~=worldphase
        or clock.cycles~=clockcycle or s.day~=worldday then
        TheSim:LuaPrint("CHANGE "..json.encode({idx=index,tick=tick,sim=GetTime(),
            phase=s.phase,day=s.day,actual=clock.phase,cycles=clock.cycles,
            remaining=clock.remainingtimeinphase,static=TheSim:GetStaticTick()}))
        clockphase,worldphase,clockcycle,worldday=clock.phase,s.phase,clock.cycles,s.day
    end
"""
        return ("local clockphase,worldphase,clockcycle,worldday\n" +
                src.replace(marker, marker + diagnostic))

    def _lines(self):
        for row in super()._lines():
            if b": CHANGE {" in row:
                change = json.loads(row.split(b": CHANGE ", 1)[1])
                self.changes.append(change)
                print(json.dumps(change), flush=True)
            yield row


def check(speed, paired, stall_before=0):
    env = ClockCheck(speed=speed, paired=paired)
    env.changes = []
    with env:
        start = time.monotonic()
        limit = "dusk" if speed == 1 else "night"
        # Absolute native ticks in the bundled wild-dev snapshot.
        expected = {"dusk": 3233, "night": 8633}
        pauses = []
        for i in range(11000):
            if stall_before and env.state["tick"] + stall_before in expected.values():
                pauses.append(env.state["tick"])
                time.sleep(.180)
            state = env.step()
            if state["done"] or state["phase"] == limit:
                break
        elapsed = time.monotonic()-start
        assert not state["done"] and state["phase"] == limit
        lags = {}
        for phase in (["dusk"] if speed == 1 else ["dusk", "night"]):
            actual = next(r for r in env.changes if r["actual"] == phase)
            visible = next(r for r in env.changes if r["phase"] == phase)
            lags[phase] = visible["tick"] - actual["tick"]
            if stall_before:
                assert actual["tick"] == expected[phase] and actual["tick"]-stall_before in pauses
        print(json.dumps(dict(stall_before=stall_before, pauses=pauses, speed=speed, paired=paired, steps=i+1, elapsed=elapsed,
                              lag_ticks=lags)), flush=True)
        assert all(n == 1 for n in lags.values()), lags


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--speed", type=int, default=128)
    parser.add_argument("--paired", action="store_true")
    parser.add_argument("--stall-before", type=int, choices=range(1, 19), default=0,
                        help="Pause for 180 ms this many ticks before each wild-dev transition")
    args = parser.parse_args()
    check(args.speed, args.paired, args.stall_before)
