import json

class WALSystem:
    def __init__(self):
        self.lsn_counter = 0
        self.log = []
        self.data_pages = {'P1': 100, 'P2': 200, 'P3': 300}
        self.active_txns = set()

    def _append_log(self, tid, rec_type, page_id=None, before=None, after=None, undo_next=None):
        self.lsn_counter += 1
        record = {
            'LSN': self.lsn_counter,
            'tid': tid,
            'type': rec_type,
            'page_id': page_id,
            'before': before,
            'after': after,
            'undo_next': undo_next
        }
        self.log.append(record)
        return self.lsn_counter

    def begin(self, tid):
        self.active_txns.add(tid)
        self._append_log(tid, 'BEGIN')

    def write(self, tid, page_id, new_val):
        old_val = self.data_pages[page_id]
        self._append_log(tid, 'UPDATE', page_id, old_val, new_val)
        self.data_pages[page_id] = new_val

    def commit(self, tid):
        self._append_log(tid, 'COMMIT')
        self.active_txns.discard(tid)

    def checkpoint(self):
        self._append_log('SYS', 'CHECKPOINT', after=list(self.active_txns))

    def aries_recover(self):
        print("\n=== STARTING ARIES RECOVERY ===")
        # 1. ANALYSIS PHASE
        ckpt_idx = 0
        att = set()
        dpt = {} # page_id -> recLSN
        for i, rec in enumerate(self.log):
            if rec['type'] == 'CHECKPOINT':
                ckpt_idx = i
                att = set(rec['after'])

        for rec in self.log[ckpt_idx + 1:]:
            tid = rec['tid']
            if rec['type'] == 'BEGIN':
                att.add(tid)
            elif rec['type'] == 'COMMIT':
                att.discard(tid)
            elif rec['type'] == 'UPDATE':
                att.add(tid)
                if rec['page_id'] not in dpt:
                    dpt[rec['page_id']] = rec['LSN']

        print(f"[Analysis] Active Txns at Crash (Losers): {att}")
        print(f"[Analysis] Dirty Page Table (recLSN): {dpt}")

        # 2. REDO PHASE
        min_rec_lsn = min(dpt.values()) if dpt else 1
        print(f"[Redo] Replaying from LSN {min_rec_lsn}...")
        for rec in self.log:
            if rec['LSN'] >= min_rec_lsn and rec['type'] == 'UPDATE':
                self.data_pages[rec['page_id']] = rec['after']
                print(f"  Redid LSN {rec['LSN']}: {rec['page_id']} -> {rec['after']}")

        # 3. UNDO PHASE
        print(f"[Undo] Rolling back loser transactions {att}...")
        for rec in reversed(self.log):
            if rec['tid'] in att and rec['type'] == 'UPDATE':
                self.data_pages[rec['page_id']] = rec['before']
                clr_lsn = self._append_log(rec['tid'], 'CLR', rec['page_id'], rec['after'], rec['before'])
                print(f"  Undid LSN {rec['LSN']} ({rec['tid']}): Restored {rec['page_id']} to {rec['before']} (Wrote CLR LSN {clr_lsn})")

# Simulation
db = WALSystem()
db.begin('T1')
db.write('T1', 'P1', 150)
db.checkpoint()
db.commit('T1')          # T1 commits (Expected P1 = 150)

db.begin('T2')
db.write('T2', 'P2', 250) # T2 in-progress at crash
db.begin('T3')
db.write('T3', 'P3', 350) # T3 in-progress at crash

print("State at Crash:", db.data_pages)
db.aries_recover()
print("\nFinal Recovered DB State:", db.data_pages)
assert db.data_pages == {'P1': 150, 'P2': 200, 'P3': 300}
print("Verification Passed: Matches T1 committed, T2 & T3 rolled back.")
