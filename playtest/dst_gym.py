"""Gymnasium interfaces to one-tick native DST environments."""
import math
import operator

import gymnasium as gym
from gymnasium.vector import AutoresetMode, VectorEnv
from gymnasium.vector.utils import batch_space
import numpy as np

from dst_async import AsyncWorlds
from dst_env import Environment, NAMED
from dst_tensor import WIDTH, ACTIONS, encode


def gathering(previous, action, current):
    """Small throughput task. Replace for any other training objective."""
    return (sum(current["inventory"].values()) - sum(previous["inventory"].values())
            - int(current["done"]))


class Task:
    def __init__(self, horizon, reward, extra_actions, paired):
        if horizon is not None and (type(horizon) is not int or horizon < 1):
            raise ValueError("horizon must be a positive tick count or None")
        self.horizon = horizon
        self.reward = reward
        self.extra = tuple(extra_actions)
        for action in self.extra:
            if not isinstance(action, str) or not NAMED.fullmatch(action):
                raise ValueError(action)
            if action.endswith(":MIGRATE") and not paired:
                raise ValueError("portal actions require paired=True")
        self.actions = gym.spaces.Discrete(ACTIONS + len(self.extra))
        self.space = gym.spaces.Box(-np.inf, np.inf, (WIDTH,), dtype=np.float32)

    def command(self, index, prev):
        i = operator.index(index)
        if not 0 <= i < self.actions.n:
            raise ValueError(i)
        if prev["receipt"] == "pending":
            return 0
        return i if i < ACTIONS else self.extra[i-ACTIONS]

    def features(self, state, row, mask):
        encode(state, row, mask[:ACTIONS])
        if self.extra:
            for j, action in enumerate(self.extra, ACTIONS):
                fields = action.split(":")
                valid = state["receipt"] != "pending"
                if fields[0] == "scene":
                    valid &= int(fields[1]) < len(state["nearby"])
                elif fields[0] in ("eat", "equip"):
                    valid &= fields[1] in state["inventory"]
                mask[j] = valid

    def result(self, prev, command, state):
        reward = float(self.reward(prev, command, state))
        if not math.isfinite(reward):
            raise ValueError("nonfinite reward")
        done = state["done"]
        cut = not done and self.horizon is not None and state["idx"]-1 >= self.horizon
        return reward, done, cut


class DSTEnv(gym.Env):
    metadata = {"render_modes": []}

    def __init__(self, *, horizon=None, reward=gathering, extra_actions=(), **options):
        self.task = Task(horizon, reward, extra_actions, options.get("paired", False))
        self.action_space = self.task.actions
        self.observation_space = self.task.space
        self.native = Environment(full=True, **options)
        self.episode = 0
        self.needs_reset = True

    def observation(self, state):
        row = np.empty(WIDTH, np.float32)
        mask = np.empty(self.action_space.n, bool)
        self.task.features(state, row, mask)
        return row, dict(action_mask=mask, tick=state["tick"], episode=self.episode,
                         shard=state.get("shard", "Master"), receipt=state["receipt"],
                         cause=state.get("cause", ""))

    def reset(self, *, seed=None, options=None):
        # Only wrapper sampling is seeded. DST retains its own random stream.
        super().reset(seed=seed)
        if seed is not None:
            self.action_space.seed(seed)
        self.needs_reset = True
        state = self.native.reset()
        self.episode += 1
        result = self.observation(state)
        self.needs_reset = False
        return result

    def step(self, action):
        if self.needs_reset:
            raise gym.error.ResetNeeded("call reset() before stepping")
        prev = self.native.state
        command = self.task.command(action, prev)
        self.needs_reset = True
        current = self.native.step(command)
        reward, terminal, cut = self.task.result(prev, command, current)
        row, info = self.observation(current)
        self.needs_reset = terminal or cut
        return row, reward, terminal, cut, info

    def close(self):
        self.needs_reset = True
        self.native.close()


gym.register("DSTNative-v0", entry_point=DSTEnv, nondeterministic=True)


class DSTVector(VectorEnv):
    """A Gymnasium batch with one process per shard and optional spare worlds."""
    metadata = {"render_modes": [], "autoreset_mode": AutoresetMode.NEXT_STEP}

    def __init__(self, count, *, horizon=None, reward=gathering, extra_actions=(),
                 loaders=2, prefetch=0, **options):
        self.pool = None
        self.task = Task(horizon, reward, extra_actions, options.get("paired", False))
        self.source = AsyncWorlds(count, loaders=loaders, prefetch=prefetch,
                                  full=True, **options)
        self.num_envs = count
        self.single_action_space = self.task.actions
        self.single_observation_space = self.task.space
        self.action_space = batch_space(self.task.actions, count)
        self.observation_space = batch_space(self.task.space, count)
        self.states = [None]*count
        self.pending_reset = np.zeros(count, bool)
        self.rows = np.empty((count, WIDTH), np.float32)
        self.masks = np.empty((count, self.task.actions.n), bool)
        self.episodes = np.zeros(count, np.int64)
        self.ticks = np.zeros(count, np.int64)
        self.closed = False

    def _collect(self, expected, commands=None):
        rewards = np.zeros(self.num_envs, np.float32)
        terminated = np.zeros(self.num_envs, bool)
        truncated = np.zeros(self.num_envs, bool)
        reset_rows = np.zeros(self.num_envs, bool)
        while expected:
            for i, ep, reset, state in self.pool.receive():
                if i not in expected or reset != (commands is None or commands[i] is None):
                    raise RuntimeError("unexpected worker response")
                expected.remove(i)
                if reset:
                    if ep != self.episodes[i]+1 or state["idx"] != 1:
                        raise RuntimeError("unexpected reset observation")
                    reset_rows[i] = True
                else:
                    if ep != self.episodes[i] or state["tick"] != self.ticks[i]+1:
                        raise RuntimeError("episode or tick discontinuity")
                    rewards[i], terminated[i], truncated[i] = self.task.result(
                        self.states[i], commands[i], state)
                self.task.features(state, self.rows[i], self.masks[i])
                self.pending_reset[i] = terminated[i] or truncated[i]
                self.states[i], self.episodes[i], self.ticks[i] = state, ep, state["tick"]
        info = dict(tick=self.ticks.copy(), episode=self.episodes.copy(),
                    action_mask=self.masks.copy(), is_reset=reset_rows)
        return self.rows.copy(), rewards, terminated, truncated, info

    def reset(self, *, seed=None, options=None):
        if self.closed:
            raise gym.error.ClosedEnvironmentError()
        super().reset(seed=seed)
        if seed is not None:
            self.action_space.seed(seed)
        mask = (options or {}).get("reset_mask")
        if mask is None:
            indices = set(range(self.num_envs))
        else:
            mask = np.asarray(mask)
            if mask.dtype != bool or mask.shape != (self.num_envs,) or not mask.any():
                raise ValueError("expected a nonempty boolean reset mask")
            indices = set(np.flatnonzero(mask).tolist())
        if self.pool is None and len(indices) != self.num_envs:
            raise gym.error.ResetNeeded("reset all workers once before partial reset")
        try:
            if self.pool is None:
                self.pool = self.source.__enter__()
            else:
                for i in indices:
                    self.pool.reset(i)
            rows, _, _, _, info = self._collect(indices)
            return rows, info
        except BaseException:
            self.close()
            raise

    def step(self, actions):
        if self.pool is None:
            raise gym.error.ResetNeeded("call reset() before stepping")
        if len(actions) != self.num_envs:
            raise ValueError("expected one action per world")
        # Validate the entire batch before advancing any world.
        commands = [None if self.pending_reset[i] else self.task.command(a, self.states[i])
                    for i, a in enumerate(actions)]
        try:
            for i, cmd in enumerate(commands):
                if cmd is None:
                    self.pool.reset(i)
                else:
                    self.pool.send(i, cmd)
            return self._collect(set(range(self.num_envs)), commands)
        except BaseException:
            self.close()
            raise

    def close_extras(self, **kwargs):
        if self.pool is not None:
            self.pool.__exit__(None, None, None)
            self.pool = None
