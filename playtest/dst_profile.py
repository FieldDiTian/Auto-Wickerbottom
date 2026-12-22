"""Attribute one-tick latency by adding back work on a repeated native route."""
import json
import statistics
import time

from dst_env import Environment

# Diagnostic only. Every block applies the same 240 native movement actions.
# Rotate modes so each mode occupies every position in the cycle.
MODES = ("native", "observe", "pack", "transfer", "interactive")
SPAN = 240
ORDER = [(i + j) % len(MODES) for j in range(5) for i in range(5)]


class Profile(Environment):
    def _script(self):
        src = super()._script()
        marker = "    local s=snapshot(tick,prior,index)"
        assert src.count(marker) == 1
        setup = """
    local offset=(index-1)%240
    local mode=profileModes[math.floor((index-1)/240)+1]
    local internal=mode and mode<4
    if internal and offset>0 then
        assert(tick==prior+1 and not dead and not c.health:IsDead())
        if mode>0 then
            local s=snapshot(tick,prior,index)
            if mode>=2 then
                local out=pack(s)
                if mode==3 then TheSim:LuaPrint("DST_SAMPLE"..out) end
            end
        end
        c.locomotor:RunInDirection(offset%80<40 and 0 or 180)
        pace()
        return
    end
"""
        modes = "local profileModes={" + ",".join(map(str, ORDER)) + "}\n"
        return modes + src.replace(marker, setup + marker)

    def run(self):
        for block, mode in enumerate(ORDER):
            start = self.state["tick"]
            assert self.state["idx"] == block * SPAN + 1
            begin = time.perf_counter_ns()
            if mode == 4:
                for i in range(SPAN):
                    self.step(2 if i % 80 < 40 else 6)
            else:
                self.send(2)
                self.pending = None
                self.deadline = time.monotonic() + self.timeout
                if mode == 3:
                    from dst_env import decode_observation
                    for i in range(1, SPAN):
                        row = next(line for line in self.lines if b": DST_SAMPLE{" in line)
                        state = decode_observation(row.split(b"DST_SAMPLE", 1)[1])
                        assert state["tick"] == start + i and not state["done"]
                self.state = self._receive()
            elapsed = (time.perf_counter_ns()-begin)/SPAN/1000
            assert self.state["tick"] == start + SPAN and not self.state["done"]
            yield MODES[mode], elapsed


if __name__ == "__main__":
    samples = {name: [] for name in MODES}
    with Profile() as env:
        for name, elapsed in env.run():
            samples[name].append(elapsed)
            print(json.dumps(dict(mode=name, mean_us=elapsed)), flush=True)
    print(json.dumps(dict(median_us={k: statistics.median(v) for k, v in samples.items()})))
