"""Exercise book selection, cabinet withdrawal and delayed effects in the stock server."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import DEDICATED, PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-books-world-"))
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(free_port()))
    first, second = root / "reading.log", root / "effects.log"
    print(root, flush=True)
    with ExitStack() as cleanup:
        server = start(cleanup, ["bash", "run-isolated.sh", str(root)], first, env, PROJECT)
        wait_for(server, first, r"\[Wickerbot\] TEST_HOME position", 100)
        command(server, 'local w=TheWorld.components local a=w.wicker_survivor.actor local shelf=assert(FindEntity(a,28,function(v) return v.prefab=="bookstation" end,{"structure"})) local book=assert(shelf.components.container:FindItem(function(v) return v.prefab=="book_horticulture_upgraded" end)) w.wicker_hearth:SetReserve("book_horticulture",1) w.wicker_hearth:SetReserve("book_silviculture",1) a.components.sanity:SetPercent(.15) TheWorld:DoTaskInTime(4,function() assert(book.components.finiteuses:GetUses()==3 and book.components.inventoryitem.owner==shelf) print("[BookTest] LOW_SANITY_HELD") a.components.sanity:SetPercent(1) end)')
        command(server, "TheSim:SetTimeScale(4)")
        wait_for(server, first, r"^\[[\d:]+\]: \[BookTest\] LOW_SANITY_HELD", 15)
        wait_for(server, first, r"TASK read_book step .*action=WITHDRAW_book_horticulture_upgraded", 120)
        wait_for(server, first, r"TASK read_book step .*action=READ", 70)
    with ExitStack() as cleanup:
        mod = app / "Contents/mods/autonomous_wickerbottom"
        mod.symlink_to(PROJECT / "autonomous_wickerbottom", target_is_directory=True)
        cleanup.callback(mod.unlink)
        binary = app / "Contents/MacOS" / DEDICATED
        server = start(cleanup, [str(binary), "-offline", "-skip_update_server_mods",
            "-persistent_storage_root", str(root / "state"), "-conf_dir", "DoNotStarveTogether",
            "-cluster", "WickerTest", "-shard", "Master", "-ugc_directory", str(root / "ugc")],
            second, env, binary.parent)
        wait_for(server, second, r"TEST_HOME .*restored=true", 70)
        command(server, "TheSim:SetTimeScale(2)")
        wait_for(server, second, r"book_result cause=book_horticulture_upgraded observed=[1-9]\d* uses=3.00->2.00", 35)
        command(server, 'local a=TheWorld.components.wicker_survivor.actor a.components.sanity:SetPercent(1) local b=SpawnPrefab("book_fire") a.components.inventory:GiveItem(b) local x,y,z=a.Transform:GetWorldPosition() for i=1,2 do local v=SpawnPrefab("sapling") v.Transform:SetPosition(x+i,y,z) v.components.burnable:StartWildfire() end')
        wait_for(server, second, r"book_result cause=book_fire observed=[1-9]\d* uses=3.00->2.00", 45)
    print("PASS low-sanity deferral, stock cabinet withdrawal, read and restore delayed growth, fire suppression")


if __name__ == "__main__":
    run()
