"""Verify a Guide refusal in a real offline Wilson client's chat history."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, dedicated_bundle, free_port, installed_game, join, observer_profile, send_script, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-read-chat-", dir="/tmp"))
    print(root, flush=True)
    app = installed_game()
    private = dedicated_bundle(app, root)
    cluster = "Wicker Read " + root.name.rsplit("-", 1)[-1]
    profile = observer_profile(root)
    log = root / "state/DoNotStarveTogether/WickerTest/Master/server_log.txt"
    client_log = profile / "DoNotStarveTogether/client_log.txt"
    with ExitStack() as stack:
        port = free_port(locks=stack, cache=Path.home() / "Library/Caches/WickerbottomPlaytest")
        env = dict(os.environ, DST_APP=str(private), DST_TEST_MODE="forage", DST_TEST_PORT=str(port),
                   DST_TEST_AUTO_SUMMON="true", DST_TEST_LEARNING="false", DST_TEST_CLUSTER_NAME=cluster)
        server = start(stack, ["bash", "run-isolated.sh", str(root)], root/"console.log", env, PROJECT)
        wait_for(server, log, r"Telling Client our new session identifier", 145)
        client, _ = join(stack, server, app, root, profile, port, cluster, "wilson", reconnect=None)
        send_script(client, """
local timer
timer=ThePlayer:DoPeriodicTask(.2,function()
    for _,row in pairs(ChatHistory.history) do
        if type(row)=="table" and row.sender and row.message and row.message:find("76.75",1,true)
            and row.message:find(STRINGS.NAMES.BOOK_GARDENING,1,true) then
            print("[ReadChat] RECEIVED",row.sender,row.message)
            timer:Cancel()
            return
        end
    end
end)
""")
        send_script(server, (Path(__file__).parent / "fixtures/read_chat.lua").read_text())
        print(wait_for(server, log, r"^\[[\d:]+\]: \[Wickerbot\] FEEDBACK failed kind=read [^\n]*76\.75[^\n]*",
                       35, client=client, reject=r"^\[[\d:]+\]: \[string .*\]:\d+:")[0], flush=True)
        print(wait_for(server, client_log, r"^\[[\d:]+\]: \[ReadChat\] RECEIVED[^\n]+",
                       25, client=client, reject=r"^\[[\d:]+\]: \[string .*\]:\d+:")[0], flush=True)


if __name__ == "__main__":
    run()
