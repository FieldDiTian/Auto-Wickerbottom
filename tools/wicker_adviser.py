#!/usr/bin/env python3
"""Reference client for the adviser bridge (docs/design/AGENT_INTERFACE.md).

The mod writes her situation brief to the shard's save folder and reads
tool calls from it; this program is the other end of that mailbox.

  wicker_adviser.py --dir <shard save folder> brief
  wicker_adviser.py --dir <shard save folder> tools
  wicker_adviser.py --dir <shard save folder> send '{"tool":"say","args":{"text":"Good morning."}}'
  wicker_adviser.py --dir <shard save folder> advise [--once]

brief, tools and send need only the standard library. advise asks a
Claude model what to advise and needs the `anthropic` package and
credentials. What the model reads includes chat lines and player ids.

The shard save folder is `<cluster>/Master/save` on a dedicated server.
The mod's "Adviser bridge" option must be on: "Read only" for brief and
tools, "Advise" for send and advise.
"""
import argparse
import json
import os
import sys
import time
import uuid
from pathlib import Path

HEADER = b"KLEI     1 "  # the game's persistent-string file header
BRIEF, INBOX, TOOLS = "wicker_agent_out.json", "wicker_agent_in.json", "wicker_agent_tools.json"


class Mailbox:
    def __init__(self, folder):
        self.folder = Path(folder)

    def read(self, name):
        data = (self.folder / name).read_bytes()
        if data.startswith(HEADER):
            data = data[len(HEADER):]
        return json.loads(data)

    def brief(self):
        return self.read(BRIEF)

    def tools(self):
        return self.read(TOOLS)

    def send(self, calls, author="adviser", timeout=30.0):
        """Deliver one message and wait for the game's per-call results."""
        ident = uuid.uuid4().hex[:16]
        body = json.dumps({"id": ident, "author": author, "calls": calls}, ensure_ascii=False).encode()
        # Replace the inbox in one step, so the game never reads half a message.
        scratch = self.folder / (INBOX + ".tmp")
        scratch.write_bytes(HEADER + body)
        os.replace(scratch, self.folder / INBOX)
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            time.sleep(0.5)
            try:
                replies = self.brief().get("inbox", {}).get("replies") or []
            except (OSError, ValueError):
                continue  # the game is mid-write; read again
            for reply in replies:
                if reply.get("id") == ident:
                    return reply.get("results") or []
        raise TimeoutError(f"the game did not answer message {ident} within {timeout:.0f}s")


SYSTEM = """You advise Wickerbottom, an autonomous character in Don't Starve Together, from outside the game.

She is driven by a rule-based planner that already keeps her fed, warm, sane and out of danger, obeys the orders \
of players who hold her Guide, and works through a long mission toward two bosses. You are not in that loop and \
cannot move her. You see a situation brief every so often and may call tools that add to her plans: raise a stock \
target, add an item to craft, raise her food reserve, ask for exploration, pass on a player's order, or speak.

How your advice lands: it is merged into her daily agenda and competes like her own items. Player orders and \
survival always come first, and her mission stage comes before the agenda. Advice lapses on its own after a day \
unless you set `days`. It can only add; you cannot cancel or lower anything she decided herself.

The brief's `attention` list is where she could use judgment she does not have: a player spoke, a forecast shows \
a shortfall, a mission step has no skill yet, a task is waiting. Start there. `strategy.early` is the pessimistic \
day each account (food, warmth, sanity) runs out; `map.named` is what she remembers of the world; `advice` is what \
you already have in force; `notes` are yours and persist with the save.

When a player speaks to her (an `utterance` event), answer with `say` in the player's language and set \
`reply_to`. If they asked for work the Guide can order and `holdsGuide` is true, pass it on with `issue_order` \
using their `user` id; if they do not hold the Guide, tell them she takes orders from whoever holds it. \
Refused calls come back with the reason; do not repeat a refused call unchanged.

Most briefs need nothing. If she is doing fine, call no tools and reply with one short line saying so. Keep a \
`write_note` for plans that span days, and `acknowledge` an attention item once you have dealt with it."""


def advise_once(client, box, tools, args, seen):
    brief = box.brief()
    fresh = [a["id"] for a in brief.get("attention") or [] if a["id"] not in seen]
    if not fresh and not args.always:
        return None
    seen.update(fresh)
    messages = [{"role": "user", "content": "Situation brief:\n" + json.dumps(brief, ensure_ascii=False, sort_keys=True)}]
    for _ in range(args.max_turns):
        response = client.beta.messages.create(
            model=args.model,
            max_tokens=16000,
            output_config={"effort": args.effort},
            # A safety decline is retried on a fallback model inside the same call.
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
            # Tools and system prompt never change between briefs: cache them.
            system=[{"type": "text", "text": SYSTEM, "cache_control": {"type": "ephemeral"}}],
            tools=tools,
            messages=messages,
        )
        if response.stop_reason == "refusal":
            return "(the model declined this brief)"
        uses = [b for b in response.content if b.type == "tool_use"]
        if response.stop_reason != "tool_use" or not uses:
            return " ".join(b.text for b in response.content if b.type == "text").strip()
        messages.append({"role": "assistant", "content": response.content})
        try:
            results = box.send([{"tool": b.name, "args": b.input} for b in uses], author=args.model)
        except TimeoutError as err:
            results = [{"ok": False, "error": str(err)}] * len(uses)
        answers = []
        for block, result in zip(uses, results):
            print(f"  {block.name} {json.dumps(block.input, ensure_ascii=False)} -> "
                  f"{'ok' if result.get('ok') else 'refused: ' + str(result.get('error'))}")
            answers.append({"type": "tool_result", "tool_use_id": block.id,
                            "content": json.dumps(result, ensure_ascii=False), "is_error": not result.get("ok")})
        messages.append({"role": "user", "content": answers})
    return "(stopped after the turn limit)"


def advise(box, args):
    try:
        import anthropic
    except ImportError:
        sys.exit("advise needs the SDK: pip install anthropic   (then `ant auth login` or set ANTHROPIC_API_KEY)")
    catalogue = box.tools()
    if catalogue.get("mode") != "advise":
        sys.exit('the mod\'s "Adviser bridge" option is not set to "Advise"; tool calls would be refused')
    tools = [{"name": t["name"], "description": t["description"], "input_schema": t["input_schema"]}
             for t in catalogue["tools"]]
    client = anthropic.Anthropic()
    seen = set()
    while True:
        try:
            said = advise_once(client, box, tools, args, seen)
            if said is not None:
                print(f"[day {box.brief().get('clock', {}).get('day', '?')}] {said}")
        except (OSError, ValueError) as err:
            print(f"brief not readable yet: {err}", file=sys.stderr)
        except anthropic.RateLimitError:
            print("rate limited; waiting", file=sys.stderr)
        except anthropic.APIStatusError as err:
            print(f"API error {err.status_code}: {err.message}", file=sys.stderr)
        except anthropic.APIConnectionError as err:
            print(f"network error: {err}", file=sys.stderr)
        if args.once:
            return
        time.sleep(args.every)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dir", required=True, help="the shard's save folder, e.g. <cluster>/Master/save")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("brief", help="print the current situation brief")
    commands.add_parser("tools", help="print the tool catalogue")
    send = commands.add_parser("send", help="send tool calls and print the game's answer")
    send.add_argument("calls", nargs="+", help='one JSON object per call: {"tool": ..., "args": {...}}')
    send.add_argument("--author", default="console")
    run = commands.add_parser("advise", help="let a Claude model advise her")
    run.add_argument("--model", default="claude-opus-5-5")
    run.add_argument("--effort", default="medium", choices=["low", "medium", "high", "xhigh", "max"])
    run.add_argument("--every", type=float, default=30, help="seconds between looks at the brief")
    run.add_argument("--max-turns", type=int, default=4, help="model turns per brief")
    run.add_argument("--always", action="store_true", help="ask the model on every look, not only on new attention items")
    run.add_argument("--once", action="store_true", help="look once and exit")
    args = parser.parse_args()
    box = Mailbox(args.dir)
    if args.command == "brief":
        print(json.dumps(box.brief(), ensure_ascii=False, indent=2, sort_keys=True))
    elif args.command == "tools":
        print(json.dumps(box.tools(), ensure_ascii=False, indent=2))
    elif args.command == "send":
        print(json.dumps(box.send([json.loads(c) for c in args.calls], author=args.author), ensure_ascii=False, indent=2))
    else:
        advise(box, args)


if __name__ == "__main__":
    main()
