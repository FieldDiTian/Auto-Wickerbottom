"""Drive independent DST worlds as soon as observations become available."""
from concurrent.futures import ThreadPoolExecutor, wait, FIRST_COMPLETED
from contextlib import ExitStack
import select
import time

from dst_env import Environment


class AsyncWorlds:
    """One outstanding action or reset per index. Each reply carries its episode."""

    def __init__(self, count, *, loaders=2, prefetch=0, episode_limit=None, **options):
        if type(count) is not int or count < 1 or type(loaders) is not int or loaders < 1:
            raise ValueError((count, loaders))
        if type(prefetch) is not int or prefetch < 0:
            raise ValueError("prefetch must be nonnegative")
        if episode_limit is not None:
            if type(episode_limit) is not int or episode_limit < count:
                raise ValueError("episode_limit must cover all workers")
            prefetch = min(prefetch, episode_limit-count)
        capacity = 9 if options.get("paired") else 19
        if count + prefetch > capacity:
            raise ValueError("active and spare worlds exceed isolated port capacity")
        self._worlds = [Environment(**options) for _ in range(count + prefetch)]
        self.envs = self._worlds[:count]
        self._spares = {}
        self._limit = episode_limit
        self._started = 0
        self.loaders = min(loaders, len(self._worlds))
        self.episodes = [0] * count
        self.loading = {}
        self.running = {}
        self.deadlines = {}
        self.stack = None

    def __enter__(self):
        if self.stack is not None:
            raise RuntimeError("pool already open")
        with ExitStack() as stack:
            stack.callback(self._close_worlds)
            # Join all loader threads before closing their private servers.
            self.executor = stack.enter_context(ThreadPoolExecutor(self.loaders))
            self.stack = stack
            self.envs[:] = self._worlds[:len(self.envs)]
            self._started = 0
            self._consumed = 0
            for i in range(len(self.envs)):
                self.reset(i)
            for env in self._worlds[len(self.envs):]:
                self._spares[env] = self._launch(env)
            self.stack = stack.pop_all()
        return self

    def _close_worlds(self):
        # Native termination waits are independent. Submit every close before
        # checking exceptions so a single failed shutdown cannot skip siblings.
        with ThreadPoolExecutor(len(self._worlds)) as pool:
            closing = [pool.submit(env.close) for env in self._worlds]
            for job in closing:
                job.result()

    def __exit__(self, *args):
        self.stack.close()
        self.stack = None
        self._spares.clear()
        self.loading.clear()
        self.running.clear()
        self.deadlines.clear()

    def _idle(self, i):
        if self.stack is None:
            raise RuntimeError("pool closed")
        if type(i) is not int or not 0 <= i < len(self.envs):
            raise IndexError(i)
        if i in self.loading or i in self.deadlines:
            raise RuntimeError("collect the pending reply first")
        return self.envs[i]

    def _launch(self, env):
        self._started += 1
        return self.executor.submit(env.reset)

    def reset(self, i):
        """Consume a fresh world stopped at its first observation, if available."""
        env = self._idle(i)
        if self._limit is not None and self._consumed >= self._limit:
            raise RuntimeError("episode limit exhausted")
        if self._spares:
            # A slow initializer must not block a different, ready world.
            nxt = next((e for e, job in self._spares.items() if job.done()),
                       next(iter(self._spares)))
            self.loading[i] = self._spares.pop(nxt)
            self.envs[i] = nxt
            if self._limit is None or self._started < self._limit:
                self._spares[env] = self._launch(env)
        else:
            self.loading[i] = self._launch(env)
        self._consumed += 1
        self.episodes[i] += 1

    def send(self, i, action, ticks=1):
        env = self._idle(i)
        env.send(action, ticks)
        self.running[env.proc.stdout.fileno()] = i
        self.deadlines[i] = time.monotonic() + env.timeout

    def receive(self):
        """Yield a batch of (world, episode, is_reset, observation) tuples."""
        if not self.running and not self.loading:
            raise RuntimeError("no pending requests")
        while True:
            batch = []
            for i, future in list(self.loading.items()):
                if future.done():
                    del self.loading[i]
                    batch.append((i, self.episodes[i], True, future.result()))
            if not self.running:
                if batch:
                    return batch
                wait(self.loading.values(), return_when=FIRST_COMPLETED)
                continue

            # Avoid a barrier across workers. Poll background loaders when
            # waiting on slow native ticks, and preserve the per-worker deadline.
            timeout = max(0, min(self.deadlines.values()) - time.monotonic())
            if self.loading:
                timeout = min(timeout, .01)
            ready = select.select(list(self.running), [], [], 0 if batch else timeout)[0]
            for fd in ready:
                i = self.running.pop(fd)
                del self.deadlines[i]
                # This pool is the sole reader. Reuse readiness only for
                # the first read, retaining deadlines for partial messages.
                self.envs[i]._readable = True
                batch.append((i, self.episodes[i], False, self.envs[i].recv()))
            if batch:
                return batch
            if self.deadlines and time.monotonic() >= min(self.deadlines.values()):
                raise TimeoutError(min(self.deadlines, key=self.deadlines.get))
