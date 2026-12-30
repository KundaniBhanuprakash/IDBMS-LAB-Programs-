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
