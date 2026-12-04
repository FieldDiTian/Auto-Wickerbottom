"""Exercise native bird and Pig King trades across a world save on an isolated DST server."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import DEDICATED, PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-trade-world-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(free_port()))
    first, second = root / "exchange.log", root / "reload.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], first, env, PROJECT)
        wait_for(server, first, r"TEST_HOME position", 110)
        # Place one nearby stock king in the test world and offer a stale meat ration.
        command(server, 'local w=TheWorld.components.wicker_survivor local a=w.actor local p=a:GetPosition() local offset=FindWalkableOffset(p,0,18,24,true,false) or Vector3(3,0,0) local k=SpawnPrefab("pigking") k.Transform:SetPosition((p+offset):Get()) TheWorld.components.wicker_hearth:SetTarget("bird_egg",0) TheWorld.components.wicker_hearth:SetTarget("goldnugget",1) for _,cow in ipairs(TheSim:FindEntities(p.x,0,p.z,35,{"beefalo"})) do cow.components.hunger:SetPercent(1) end local food=SpawnPrefab("monstermeat") food.components.perishable:SetPercent(.25) a.components.inventory:GiveItem(food)')
        # Shut down after the real king tosses gold and before the bot picks it up.
        command(server, 'WICKER_PAYOUT=TheWorld:DoPeriodicTask(FRAMES,function() local r=TheWorld.components.wicker_survivor.exchange if r and r.id=="gold_trade" and r.spent==1 then for _,v in ipairs(TheSim:FindEntities(r.x,0,r.z,12,{"_inventoryitem"},{"INLIMBO"})) do if v.prefab=="goldnugget" then WICKER_PAYOUT:Cancel() print("[TradeTest] GOLD_ON_GROUND") c_shutdown(true) return end end end end)')
        command(server, 'TheSim:SetTimeScale(3)')
        wait_for(server, first, r'EXCHANGE bird_trade completed.+received=1', 60)
        wait_for(server, first, r'^\[[\d:]+\]: \[TradeTest\] GOLD_ON_GROUND', 95)
        server.wait(timeout=20)
    with ExitStack() as stack:
        mod = app / "Contents/mods/autonomous_wickerbottom"
        mod.symlink_to(PROJECT / "autonomous_wickerbottom", target_is_directory=True)
        stack.callback(mod.unlink)
        binary = app / "Contents/MacOS" / DEDICATED
        server = start(stack, [str(binary), "-offline", "-skip_update_server_mods",
                         "-persistent_storage_root", str(root / "state"), "-conf_dir", "DoNotStarveTogether",
                         "-cluster", "WickerTest", "-shard", "Master", "-ugc_directory", str(root / "ugc")],
                       second, env, binary.parent)
        wait_for(server, second, r"TEST_HOME .*restored=true", 65)
        command(server, 'TheSim:SetTimeScale(3)')
        wait_for(server, second, r'EXCHANGE gold_trade completed.+spent=1 received=1', 70)
        assert "EXCHANGE_GIVE" not in second.read_text(errors="replace")
        command(server, 'local a=TheWorld.components.wicker_survivor.actor local _,g=a.components.inventory:Has("goldnugget",1) print("[TradeTest] PACK_GOLD",g)')
        wait_for(server, second, r'^\[[\d:]+\]: \[TradeTest\] PACK_GOLD\s+1', 5)
    print("PASS stale monster meat to egg, egg to gold, save before collection, one reward without a second gift")


if __name__ == "__main__":
    run()
