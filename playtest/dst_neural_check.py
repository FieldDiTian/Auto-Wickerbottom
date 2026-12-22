"""Measure asynchronous one-tick neural Q-learning on native DST observations."""
import argparse
import copy
import json
import random
import time

import numpy as np
import torch
from torch import nn
from dst_async import AsyncWorlds
from dst_tensor import ACTIONS, WIDTH, encode


class Learner:
    """A target network and one gradient update per fresh batch of transitions."""
    def __init__(self, batch, device, inference):
        self.device = device
        self.inference = inference if inference != "auto" else ("numpy" if device == "cpu" else "torch")
        if self.inference == "numpy" and device != "cpu":
            raise ValueError("shared NumPy weights require a CPU model")
        self.model = nn.Sequential(nn.Linear(WIDTH, 64), nn.ReLU(),
                                   nn.Linear(64, ACTIONS)).to(device)
        self.target = copy.deepcopy(self.model).requires_grad_(False)
        self.optimizer = torch.optim.Adam(self.model.parameters(), lr=.001)
        self.x = np.empty((batch, WIDTH), np.float32)
        self.next = np.empty_like(self.x)
        self.valid = np.empty((batch, ACTIONS), bool)
        self.action = np.empty(batch, np.int64)
        self.reward = np.empty(batch, np.float32)
        self.discount = np.empty(batch, np.float32)
        self.size = self.updates = self.consumed = 0
        self.loss = 0.
        self.initial = [p.detach().clone() for p in self.model.parameters()]

        # Adam updates the underlying CPU tensors in place.
        if self.inference == "numpy":
            self.weights = tuple(p.detach().numpy() for p in self.model.parameters())

    def tensor(self, array):
        return torch.from_numpy(array).to(self.device)

    @torch.no_grad()
    def predict_torch(self, rows, masks):
        q = self.model(self.tensor(rows))
        return q.masked_fill(~self.tensor(masks), -torch.inf).argmax(1).cpu().tolist()

    def predict(self, rows, masks):
        if self.inference == "torch":
            return self.predict_torch(rows, masks)
        w1, b1, w2, b2 = self.weights
        hidden = rows @ w1.T
        hidden += b1
        np.maximum(hidden, 0, out=hidden)
        out = hidden @ w2.T
        out += b2
        out[~masks] = -np.inf
        return out.argmax(axis=1).tolist()

    def add(self, x, action, reward, nxt, valid, done):
        i = self.size
        self.x[i], self.action[i], self.reward[i] = x, action, reward
        self.next[i], self.valid[i] = nxt, valid
        self.discount[i] = 0 if done else .985
        self.size += 1
        if self.size == len(self.x):
            self.update()

    def update(self):
        n = self.size
        if not n:
            return
        x, action, rew, nxt, mask, gamma = [
            self.tensor(a[:n]) for a in (self.x, self.action, self.reward,
                                         self.next, self.valid, self.discount)]
        with torch.no_grad():
            value = self.target(nxt).masked_fill(~mask, -torch.inf).amax(1)
            y = rew + gamma * value
        predicted = self.model(x).gather(1, action[:, None]).flatten()
        loss = nn.functional.smooth_l1_loss(predicted, y)
        self.optimizer.zero_grad(set_to_none=True)
        loss.backward()
        self.optimizer.step()
        self.loss = loss.item()
        self.updates += 1
        if self.updates % 16 == 0:
            self.target.load_state_dict(self.model.state_dict())
        self.consumed += n
        self.size = 0

    @torch.no_grad()
    def delta(self):
        return sum((w-p).abs().sum().item()
                   for w, p in zip(self.model.parameters(), self.initial))


def train(workers=1, steps=6000, batch=256, device="cpu", paired=False, inference="auto", verify=False):
    torch.set_num_threads(1)
    torch.manual_seed(41)
    rng = random.Random(41)
    learner = Learner(batch, device, inference)
    rows = np.empty((workers, WIDTH), np.float32)
    masks = np.empty((workers, ACTIONS), bool)
    prev = np.empty_like(rows)
    items, actions = [0]*workers, [0]*workers
    visits, gathered = [0]*workers, [0]*workers
    starts = [None]*workers
    decisions = forwards = ended = 0
    start = time.perf_counter()
    with AsyncWorlds(workers, paired=paired, loaders=6) as pool:
        events = []
        while len(events) < workers:
            events.extend(pool.receive())
        ready = time.perf_counter()
        while True:
            ids = []
            for i, ep, reset, obs in events:
                assert ep == 1 and obs["idx"] == visits[i] + (1 if reset else 2)
                j = len(ids)
                current = encode(obs, rows[j], masks[j])
                if reset:
                    starts[i] = obs["tick"]
                else:
                    visits[i] += 1
                    assert obs["tick"] == starts[i] + visits[i]
                    gain = current - items[i]
                    gathered[i] += max(0, gain)
                    reward = float(gain) - float(obs["done"])
                    learner.add(prev[i], actions[i], reward, rows[j], masks[j], obs["done"])
                if obs["done"] or visits[i] == steps:
                    ended += 1
                    continue
                items[i] = current
                ids.append(i)
            if ids:
                n = len(ids)
                chosen = learner.predict(rows[:n], masks[:n])
                if verify:
                    assert chosen == learner.predict_torch(rows[:n], masks[:n])
                forwards += 1
                for j, i in enumerate(ids):
                    a = chosen[j]
                    if rng.random() < .15:
                        a = int(rng.choice(np.flatnonzero(masks[j])))
                    assert masks[j, a]
                    prev[i] = rows[j]
                    actions[i] = a
                    pool.send(i, a)
                    decisions += 1
            if ended == workers:
                break
            events = pool.receive()
        learner.update()
        finish = time.perf_counter()
    elapsed = time.perf_counter()-start
    delta = learner.delta()
    assert np.isfinite(delta) and delta > 0 and np.isfinite(learner.loss)
    assert decisions == sum(visits) == learner.consumed
    print(json.dumps(dict(device=device, inference=learner.inference, verify=verify, workers=workers, paired=paired, batch=batch,
          visits=visits, gathered=gathered, samples=decisions, forwards=forwards,
          mean_batch=decisions/forwards, updates=learner.updates,
          weight_l1_change=delta, last_loss=learner.loss,
          boot_seconds=ready-start, training_seconds=finish-ready, total_seconds=elapsed,
          rate=decisions/(finish-ready), inclusive=decisions/elapsed)))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--workers", type=int, default=1)
    p.add_argument("--steps", type=int, default=6000)
    p.add_argument("--batch", type=int, default=256)
    p.add_argument("--device", choices=["cpu", "mps", "cuda"], default="cpu")
    p.add_argument("--paired", action="store_true")
    p.add_argument("--inference", choices=["auto", "torch", "numpy"], default="auto")
    p.add_argument("--verify", action="store_true")
    args = p.parse_args()
    if min(args.steps, args.batch) <= 0:
        p.error("steps and batch must be positive")
    train(**vars(args))
