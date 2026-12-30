import re
from collections import defaultdict

class Schedule:
    def __init__(self, ops_str):
        self.operations = []
        self.transactions = set()
        for op in ops_str.split(','):
            op = op.strip()
            match = re.match(r'(T\d+)_([RW])\((.+)\)', op)
            if match:
                t, action, item = match.groups()
                self.operations.append((t, action, item))
                self.transactions.add(t)

    def check_conflict_serializability(self):
        adj = defaultdict(set)
        n = len(self.operations)
        
        for i in range(n):
            t1, act1, item1 = self.operations[i]
            for j in range(i + 1, n):
                t2, act2, item2 = self.operations[j]
                if t1 != t2 and item1 == item2 and (act1 == 'W' or act2 == 'W'):
                    adj[t1].add(t2)

        visited = set()
        rec_stack = set()
        topo_order = []

        def dfs(node):
            visited.add(node)
            rec_stack.add(node)
            for neighbor in sorted(adj[node]):
                if neighbor not in visited:
                    if dfs(neighbor):
                        return True
                elif neighbor in rec_stack:
                    return True
            rec_stack.remove(node)
            topo_order.append(node)
            return False

        has_cycle = False
        for t in sorted(self.transactions):
            if t not in visited:
                if dfs(t):
                    has_cycle = True
                    break

        edges = [(u, v) for u in sorted(adj) for v in sorted(adj[u])]
        if has_cycle:
            return edges, False, None
        return edges, True, topo_order[::-1]

class TwoPhaseLocking:
    def __init__(self):
        self.locks = {}  # item -> ('S'/'X', set of transactions)
        self.wait_for = defaultdict(set)

    def request_lock(self, t, mode, item):
        if item not in self.locks:
            self.locks[item] = (mode, {t})
            return f"{t} granted {mode}({item})"
        
        curr_mode, holders = self.locks[item]
        if holders == {t}:
            if curr_mode == 'S' and mode == 'X':
                self.locks[item] = ('X', {t})
                return f"{t} upgraded to X({item})"
            return f"{t} already holds {curr_mode}({item})"
        
        if curr_mode == 'S' and mode == 'S':
            holders.add(t)
            return f"{t} granted shared S({item})"
        
        for h in holders:
            if h != t:
                self.wait_for[t].add(h)
        return f"{t} WAITING for {mode}({item}) held by {holders}"

    def detect_and_resolve_deadlock(self, timestamps):
        visited, stack = set(), set()
        cycle_nodes = []

        def dfs(node, path):
            visited.add(node)
            stack.add(node)
            for nxt in self.wait_for[node]:
                if nxt not in visited:
                    if dfs(nxt, path + [nxt]):
                        return True
                elif nxt in stack:
                    cycle_nodes.extend(path[path.index(nxt):])
                    return True
            stack.remove(node)
            return False

        for t in list(self.wait_for.keys()):
            if t not in visited:
                if dfs(t, [t]):
                    youngest = max(cycle_nodes, key=lambda x: timestamps[x])
                    return cycle_nodes, youngest
        return None, None

# (b) Test on 5 schedules
schedules = [
    "T1_R(A), T2_R(A), T1_W(A), T2_W(A)",
    "T1_R(A), T1_W(A), T2_R(A), T2_W(A)",
    "T1_R(A), T2_R(B), T1_W(B), T2_W(A)",
    "T1_W(A), T2_R(A), T3_W(A), T1_R(B), T3_W(B)",
    "T1_R(X), T2_W(X), T2_R(Y), T3_W(Y), T1_W(Z)"
]

print("--- PART (b): PRECEDENCE GRAPH & SERIALIZABILITY ---")
for idx, s_str in enumerate(schedules, 1):
    s = Schedule(s_str)
    edges, is_ser, order = s.check_conflict_serializability()
    print(f"Schedule {idx}: {s_str}")
    print(f"  Edges: {edges} | Serializable: {is_ser} | Serial Order: {order}")

# (c) 2PL Deadlock Simulation
print("\n--- PART (c): 2PL DEADLOCK DETECTION & RESOLUTION ---")
tpl = TwoPhaseLocking()
timestamps = {'T1': 1, 'T2': 2, 'T3': 3} # T3 is youngest
print(tpl.request_lock('T1', 'X', 'A'))
print(tpl.request_lock('T2', 'X', 'B'))
print(tpl.request_lock('T3', 'X', 'C'))
print(tpl.request_lock('T1', 'X', 'B')) # T1 waits for T2
print(tpl.request_lock('T2', 'X', 'C')) # T2 waits for T3
print(tpl.request_lock('T3', 'X', 'A')) # T3 waits for T1 -> Cycle!

cycle, victim = tpl.detect_and_resolve_deadlock(timestamps)
print(f"Waits-For Graph: {dict(tpl.wait_for)}")
print(f"Deadlock Detected in Cycle: {cycle} -> Aborting Youngest Transaction: {victim}")
