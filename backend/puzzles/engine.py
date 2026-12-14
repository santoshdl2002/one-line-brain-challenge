"""Pure-Python puzzle engine for One Line - Brain Challenge.

No Django imports: this module is unit-testable on its own and is shared by the
level generator (management command) and the server-side route validator.

Ruleset ``visit_all_once`` (ruleset version 1): the player draws one continuous
stroke that visits every node exactly once, moving only along permitted edges
(a Hamiltonian path). Optional ``start``/``end`` lists restrict the first/last node.

Puzzle dict format (also the format of the shipped level catalogue)::

    {"id": "classic_000001", "level": 1, "world": 1, "seed": 1007922,
     "rows": 3, "cols": 3, "nodes": [[x, y], ...], "edges": [[a, b], ...],
     "start": [], "end": [], "sol": [...], "difficulty": "beginner",
     "score": 4.0, "gv": 1}
"""
from __future__ import annotations

import hashlib
import json
import math
import random

GENERATOR_VERSION = 1
RULESET_VERSION = 1
TOTAL_LEVELS = 5000

WORLDS = [
    # (number, name, first_level, last_level, difficulty label)
    (1, "Awakening", 1, 500, "beginner"),
    (2, "Discovery", 501, 1500, "easy"),
    (3, "Intelligence", 1501, 2500, "medium"),
    (4, "Mastermind", 2501, 4000, "hard"),
    (5, "Genius", 4001, 5000, "expert"),
]


def world_for_level(level: int):
    for w in WORLDS:
        if w[2] <= level <= w[3]:
            return w
    raise ValueError(f"level out of range: {level}")


# --------------------------------------------------------------------------- graph

def adjacency(puzzle: dict) -> list[set[int]]:
    adj = [set() for _ in puzzle["nodes"]]
    for a, b in puzzle["edges"]:
        adj[a].add(b)
        adj[b].add(a)
    return adj


def validate_route(puzzle: dict, route) -> tuple[bool, str]:
    """Independent validator. Returns (ok, reason)."""
    n = len(puzzle["nodes"])
    if not isinstance(route, list) or not all(isinstance(v, int) for v in route):
        return False, "route must be a list of node ids"
    if len(route) != n:
        return False, "route must visit every node"
    if any(v < 0 or v >= n for v in route):
        return False, "unknown node id"
    if len(set(route)) != n:
        return False, "node visited more than once"
    if puzzle.get("start") and route[0] not in puzzle["start"]:
        return False, "invalid start node"
    if puzzle.get("end") and route[-1] not in puzzle["end"]:
        return False, "invalid end node"
    adj = adjacency(puzzle)
    for a, b in zip(route, route[1:]):
        if b not in adj[a]:
            return False, f"no edge between {a} and {b}"
    return True, "ok"


def count_solutions(puzzle: dict, cap: int = 20, budget: int = 60000) -> tuple[int, bool]:
    """Count Hamiltonian paths (directed, respecting start/end) up to ``cap``.

    Returns (count, exhausted) where exhausted=True means the search finished
    within ``budget`` expansions (count is exact up to cap).
    """
    adj = [sorted(s) for s in adjacency(puzzle)]
    n = len(adj)
    starts = puzzle.get("start") or list(range(n))
    ends = set(puzzle.get("end") or range(n))
    visited = [False] * n
    state = {"count": 0, "steps": 0}

    def reachable_ok(cur: int, left: int) -> bool:
        # Unvisited nodes must form one component reachable from cur.
        seen = {cur}
        stack = [cur]
        while stack:
            u = stack.pop()
            for w in adj[u]:
                if not visited[w] and w not in seen:
                    seen.add(w)
                    stack.append(w)
        return len(seen) - 1 == left

    def dfs(cur: int, depth: int) -> bool:
        state["steps"] += 1
        if state["steps"] > budget or state["count"] >= cap:
            return True
        if depth == n:
            if cur in ends:
                state["count"] += 1
            return False
        left = n - depth
        if depth % 3 == 0 and not reachable_ok(cur, left):
            return False
        for w in adj[cur]:
            if not visited[w]:
                visited[w] = True
                stop = dfs(w, depth + 1)
                visited[w] = False
                if stop:
                    return True
        return False

    for s in starts:
        visited[s] = True
        stop = dfs(s, 1)
        visited[s] = False
        if stop:
            break
    exhausted = state["steps"] <= budget and state["count"] < cap
    return state["count"], exhausted


# --------------------------------------------------------------------------- generation

def level_params(level: int) -> dict:
    t = (level - 1) / (TOTAL_LEVELS - 1)
    if level <= 3:
        n = 3 + level  # tutorial: 4, 5, 6 nodes
    else:
        n = min(35, 5 + int(level ** 0.5 * 0.43))
    cols = min(6, max(3, math.ceil(math.sqrt(n * 1.3))))
    rows = min(8, max(3, math.ceil(n * 1.3 / cols)))
    while rows * cols < n + 2:
        rows += 1
    return {
        "n": n,
        "rows": rows,
        "cols": cols,
        "diagonals": level > 12,
        "extra": 0.0 if level <= 3 else 0.2 + 0.5 * t,
        "fixed_start": level > 30 and level % 7 == 0,
        "fixed_end": level > 2500 and level % 11 == 0,
    }


def _crosses(a, b, diag_used) -> bool:
    (x1, y1), (x2, y2) = a, b
    if x1 != x2 and y1 != y2:
        key = (min(x1, x2), min(y1, y2))
        return key in diag_used
    return False


def _mark(a, b, diag_used):
    (x1, y1), (x2, y2) = a, b
    if x1 != x2 and y1 != y2:
        diag_used.add((min(x1, x2), min(y1, y2)))


def _walk(rng: random.Random, rows: int, cols: int, n: int, diagonals: bool):
    dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)]
    if diagonals:
        dirs += [(1, 1), (1, -1), (-1, 1), (-1, -1)]
    for _attempt in range(50):
        start = (rng.randrange(cols), rng.randrange(rows))
        path = [start]
        used = {start}
        diag_used: set = set()
        steps = [0]

        def extend() -> bool:
            if len(path) == n:
                return True
            steps[0] += 1
            if steps[0] > 4000:
                return False
            x, y = path[-1]
            opts = []
            for dx, dy in dirs:
                c = (x + dx, y + dy)
                if 0 <= c[0] < cols and 0 <= c[1] < rows and c not in used and not _crosses(path[-1], c, diag_used):
                    opts.append(c)
            rng.shuffle(opts)
            for c in opts:
                had_diag = len(diag_used)
                _mark(path[-1], c, diag_used)
                path.append(c)
                used.add(c)
                if extend():
                    return True
                path.pop()
                used.discard(c)
                if len(diag_used) != had_diag:
                    x2, y2 = c
                    diag_used.discard((min(x, x2), min(y, y2)))
            return False

        if extend():
            return path, diag_used
    raise RuntimeError("could not build walk")


def fingerprint(p: dict) -> str:
    key = json.dumps([p["rows"], p["cols"], sorted(map(tuple, p["nodes"])),
                      sorted(tuple(sorted((tuple(p["nodes"][a]), tuple(p["nodes"][b])))) for a, b in p["edges"]),
                      p["start"], p["end"]], separators=(",", ":"))
    return hashlib.sha1(key.encode()).hexdigest()


def generate(level: int, seed: int, params: dict | None = None) -> dict:
    """Deterministically build one solvable puzzle for ``level`` from ``seed``."""
    prm = params or level_params(level)
    rng = random.Random(seed)
    walk, diag_used = _walk(rng, prm["rows"], prm["cols"], prm["n"], prm["diagonals"])

    # Stable ids sorted by position so ids reveal nothing about the solution.
    cells = sorted(walk, key=lambda c: (c[1], c[0]))
    idx = {c: i for i, c in enumerate(cells)}
    edges = {tuple(sorted((idx[a], idx[b]))) for a, b in zip(walk, walk[1:])}

    # Distractor edges between neighbouring nodes, never crossing another edge.
    cand = []
    for a in cells:
        for b in cells:
            if idx[a] < idx[b] and max(abs(a[0] - b[0]), abs(a[1] - b[1])) == 1:
                diag = a[0] != b[0] and a[1] != b[1]
                if diag and not prm["diagonals"]:
                    continue
                if tuple(sorted((idx[a], idx[b]))) not in edges:
                    cand.append((a, b))
    rng.shuffle(cand)
    for a, b in cand:
        if rng.random() < prm["extra"] and not _crosses(a, b, diag_used):
            _mark(a, b, diag_used)
            edges.add(tuple(sorted((idx[a], idx[b]))))

    sol = [idx[c] for c in walk]
    w = world_for_level(level)
    puzzle = {
        "id": f"classic_{level:06d}",
        "level": level,
        "world": w[0],
        "seed": seed,
        "rows": prm["rows"],
        "cols": prm["cols"],
        "nodes": [list(c) for c in cells],
        "edges": [list(e) for e in sorted(edges)],
        "start": [sol[0]] if prm["fixed_start"] else [],
        "end": [sol[-1]] if prm["fixed_end"] else [],
        "sol": sol,
        "difficulty": w[4],
        "gv": GENERATOR_VERSION,
    }
    ok, reason = validate_route(puzzle, sol)
    if not ok:  # pragma: no cover - generator invariant
        raise RuntimeError(f"generator produced invalid puzzle: {reason}")
    return puzzle


def difficulty_score(p: dict) -> float:
    n = len(p["nodes"])
    branching = 2 * len(p["edges"]) / n
    sols, exact = count_solutions(p, cap=20, budget=20000)
    uniqueness = 1.0 if sols <= 1 else (0.5 if sols <= 5 else 0.2)
    if not exact:
        uniqueness = 0.6
    return round(n * (0.6 + 0.4 * uniqueness) + branching * 2 + (3 if p["start"] else 0) + (3 if p["end"] else 0), 2)


def seed_for(level: int, attempt: int = 0) -> int:
    return 1_000_003 + level * 7919 + attempt * 104_729


def generate_catalogue(first: int = 1, last: int = TOTAL_LEVELS, log=None) -> list[dict]:
    seen: set[str] = set()
    out = []
    for level in range(first, last + 1):
        for attempt in range(20):
            p = generate(level, seed_for(level, attempt))
            fp = fingerprint(p)
            if fp not in seen:
                break
        seen.add(fp)
        p["score"] = difficulty_score(p)
        out.append(p)
        if log and level % 500 == 0:
            log(f"generated {level} levels")
    return out


def daily_puzzle(date_str: str) -> dict:
    """Deterministic daily puzzle for an ISO date (YYYY-MM-DD)."""
    digits = int(date_str.replace("-", ""))
    rng = random.Random(digits)
    level = rng.randint(900, 3200)
    p = generate(level, digits * 31 + 7)
    p["id"] = f"daily_{date_str.replace('-', '')}"
    p["level"] = 0
    p["world"] = 0
    p["difficulty"] = "daily"
    p["score"] = difficulty_score(p)
    return p
