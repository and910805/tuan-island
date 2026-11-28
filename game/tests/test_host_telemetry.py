import collections
import json
import os
import statistics
import struct
import sys
import tempfile
import time
import types
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import host_telemetry as ht  # noqa: E402

Times = collections.namedtuple("Times", "user system")
Mem = collections.namedtuple("Mem", "rss")
VMem = collections.namedtuple("VMem", "percent available")
Disk = collections.namedtuple("Disk", "read_bytes write_bytes")
DiskBusy = collections.namedtuple("DiskBusy", "read_bytes write_bytes busy_time")


class NoSuchProcess(Exception):
    pass


class AccessDenied(Exception):
    pass


class ZombieProcess(NoSuchProcess):
    pass


class FakeProc:
    def __init__(self, pid, create=1.0, cpu=0.0, rss=100, name="x.exe", children=(), fail=None, children_error=None):
        self.pid, self.create, self.cpu, self.rss, self._name = pid, create, cpu, rss, name
        self._children, self.fail, self.children_error = list(children), fail, children_error

    def oneshot(self):
        return self

    def __enter__(self):
        if self.fail:
            raise self.fail()
        return self

    def __exit__(self, *args):
        return False

    def create_time(self):
        return self.create

    def cpu_times(self):
        return Times(self.cpu, 0.0)

    def memory_info(self):
        return Mem(self.rss)

    def name(self):
        return "C:\\secret\\dir\\" + self._name

    def children(self, recursive=False):
        if self.children_error:
            raise self.children_error()
        return list(self._children)


class FakePsutil:
    NoSuchProcess = NoSuchProcess
    AccessDenied = AccessDenied
    ZombieProcess = ZombieProcess

    def __init__(self, procs=(), disk=Disk(0, 0)):
        self.procs = {p.pid: p for p in procs}
        self.extra = []
        self.disk = disk
        self.cpu = 12.5
        self.vm_error = None

    def Process(self, pid):
        if pid not in self.procs:
            raise NoSuchProcess()
        return self.procs[pid]

    def process_iter(self, attrs=None, ad_value=None):
        out = []
        for p in list(self.procs.values()) + self.extra:
            if p.fail:
                info = {"pid": p.pid, "name": None, "create_time": None, "cpu_times": None, "memory_info": None}
            else:
                info = {"pid": p.pid, "name": p.name(), "create_time": p.create_time(), "cpu_times": p.cpu_times(),
                        "memory_info": p.memory_info()}
            out.append(types.SimpleNamespace(pid=p.pid, info=info))
        return out

    def cpu_percent(self, interval=None):
        return self.cpu

    def virtual_memory(self):
        if self.vm_error:
            raise self.vm_error()
        return VMem(40.0, 1000)

    def disk_io_counters(self):
        if isinstance(self.disk, Exception):
            raise self.disk
        return self.disk


class Clock:
    def __init__(self):
        self.t = 100.0

    def __call__(self):
        return self.t


def fake_source(ps):
    def source():
        for p in ps.process_iter():
            i = p.info
            t = i["cpu_times"]
            yield (i["pid"], i["name"], i["create_time"], None if t is None else t.user + t.system,
                   None if i["memory_info"] is None else i["memory_info"].rss)
    return source


def make(ps, clock=None, **kwargs):
    clock = clock or Clock()
    kwargs.setdefault("top_every", 1)
    kwargs.setdefault("top_source", fake_source(ps))
    return ht.HostSampler(kwargs.pop("out", None), kwargs.pop("pids", [10]), psutil_module=ps, clock=clock, wall=lambda: 1.7e9, **kwargs), clock


class SamplerTests(unittest.TestCase):
    def test_cpu_delta(self):
        server = FakeProc(10, cpu=5.0, rss=500)
        s, clock = make(FakePsutil([server]))
        first = s.sample_once()
        self.assertIsNone(first["server"]["cpu_delta_s"])
        server.cpu, clock.t = 6.5, clock.t + 2.0
        second = s.sample_once()
        self.assertAlmostEqual(second["server"]["cpu_delta_s"], 1.5)
        self.assertAlmostEqual(second["server"]["cpu_percent_of_one_core"], 75.0)
        self.assertAlmostEqual(second["interval_s"], 2.0)
        self.assertEqual(second["server"]["rss_bytes"], 500)

    def test_server_tree_and_pid_reuse(self):
        child = FakeProc(11, create=2.0, cpu=1.0)
        server = FakeProc(10, cpu=1.0, children=[child])
        s, clock = make(FakePsutil([server]))
        s.sample_once()
        child.pid, child.create, child.cpu = 11, 9.0, 500.0  # same pid, new process
        server.cpu, clock.t = 2.0, clock.t + 1
        rec = s.sample_once()
        self.assertAlmostEqual(rec["server"]["cpu_delta_s"], 1.0)  # reused pid contributes no delta

    def test_top_pid_reuse_and_ordering(self):
        a, b = FakeProc(20, cpu=1.0, name="a.exe"), FakeProc(21, cpu=1.0, name="b.exe")
        ps = FakePsutil([FakeProc(10), a, b])
        s, clock = make(ps, top=2)
        s.sample_once()
        a.cpu, b.cpu, b.create = 3.0, 900.0, 7.0
        rec = s.sample_once()
        self.assertEqual([r["pid"] for r in rec["top"]], [20])
        self.assertEqual(rec["top"][0]["name"], "a.exe")  # basename only
        self.assertAlmostEqual(rec["top"][0]["cpu_delta_s"], 2.0)

    def test_gone_and_denied_processes_skipped(self):
        ps = FakePsutil([FakeProc(10), FakeProc(30, fail=AccessDenied), FakeProc(31, fail=NoSuchProcess),
                         FakeProc(32, fail=ZombieProcess), FakeProc(33, cpu=1.0)])
        s, _ = make(ps, top=5)
        s.sample_once()
        ps.procs[33].cpu = 2.0
        rec = s.sample_once()
        self.assertEqual([r["pid"] for r in rec["top"]], [33])
        self.assertEqual(s.errors, 0)

    def test_server_gone_unavailable(self):
        s, _ = make(FakePsutil([]))
        rec = s.sample_once()
        self.assertEqual(rec["server"]["status"], "unavailable")
        self.assertIn("server", s.summary()["unavailable_fields"])

    def test_top_cadence_every_nth(self):
        s, clock = make(FakePsutil([FakeProc(10), FakeProc(20, cpu=1.0)]), top=3, top_every=3)
        recs = []
        for _ in range(7):
            recs.append(s.sample_once())
            clock.t += 1.0
        self.assertEqual([r["seq"] for r in recs if r["top"] is not None], [0, 3, 6])
        for r in recs:
            if r["seq"] % 3:
                self.assertIsNone(r["top"])
                self.assertFalse(r["top_skipped"])
                self.assertIsNone(r["top_window_s"])
        self.assertAlmostEqual(recs[3]["top_window_s"], 3.0)
        summary = s.summary()
        self.assertEqual((summary["top_scans"], summary["top_skipped_scans"]), (3, 0))
        self.assertEqual(ht.HostSampler(None, [10], psutil_module=FakePsutil()).top_every, 1)
        self.assertEqual(ht.HostSampler(None, [10], psutil_module=FakePsutil(), top_every=999).top_every, 60)

    def test_children_error_is_partial_not_unavailable(self):
        for error in (NoSuchProcess, AccessDenied):
            s, _ = make(FakePsutil([FakeProc(10, rss=77, children_error=error)]))
            rec = s.sample_once()
            self.assertEqual(rec["server"]["status"], "ok")
            self.assertTrue(rec["server"]["tree_partial"])
            self.assertEqual(rec["server"]["rss_bytes"], 77)
            self.assertNotIn("server", s.summary()["unavailable_fields"])
        s, _ = make(FakePsutil([FakeProc(10)]))
        self.assertFalse(s.sample_once()["server"]["tree_partial"])

    def test_root_missing_unavailable(self):
        s, _ = make(FakePsutil([]))
        rec = s.sample_once()
        self.assertEqual(rec["server"]["status"], "unavailable")
        self.assertEqual(set(rec["server"]), ht.SERVER_KEYS)

    def test_none_attrs_skipped_and_counted(self):
        ps = FakePsutil([FakeProc(10), FakeProc(30, fail=AccessDenied), FakeProc(31, fail=AccessDenied), FakeProc(33, cpu=1.0)])
        s, _ = make(ps, top=5)
        s.sample_once()
        self.assertEqual(s.summary()["top_unreadable"], 2)
        ps.procs[33].cpu = 2.0
        rec = s.sample_once()
        self.assertEqual([r["pid"] for r in rec["top"]], [33])
        self.assertEqual(s.summary()["top_unreadable"], 2)  # last-scan count, not cumulative

    def test_disk_unavailable_and_busy_missing(self):
        s, _ = make(FakePsutil([FakeProc(10)], disk=OSError("no")))
        self.assertEqual(s.sample_once()["disk"]["status"], "unavailable")
        s2, _ = make(FakePsutil([FakeProc(10)], disk=None))
        self.assertEqual(s2.sample_once()["disk"]["status"], "unavailable")
        self.assertIn("disk", s2.summary()["unavailable_fields"])
        ps = FakePsutil([FakeProc(10)], disk=Disk(100, 200))
        s3, _ = make(ps)
        s3.sample_once()
        ps.disk = Disk(150, 260)
        d = s3.sample_once()["disk"]
        self.assertEqual((d["read_bytes_delta"], d["write_bytes_delta"], d["busy_ms_delta"]), (50, 60, None))
        self.assertIn("disk_busy_time", s3.summary()["unavailable_fields"])
        ps.disk = DiskBusy(150, 260, 30)
        s3.sample_once()
        ps.disk = DiskBusy(150, 260, 80)
        self.assertEqual(s3.sample_once()["disk"]["busy_ms_delta"], 50)

    def test_ring_and_jsonl_caps(self):
        with tempfile.TemporaryDirectory() as tmp:
            s, _ = make(FakePsutil([FakeProc(10)]), out=tmp, ring_size=3, max_lines=4)
            s._file = open(os.path.join(tmp, "host-telemetry.jsonl"), "w", encoding="utf-8")
            for _ in range(7):
                s.sample_once()
            s.stop()
            with open(os.path.join(tmp, "host-telemetry.jsonl"), encoding="utf-8") as f:
                lines = f.read().splitlines()
        self.assertEqual(len(lines), 4)
        self.assertTrue(s.summary()["truncated"])
        self.assertEqual(len(s.last(30)), 3)
        self.assertEqual(s.summary()["samples"], 7)
        json.loads(lines[0])

    def test_byte_cap(self):
        with tempfile.TemporaryDirectory() as tmp:
            s, _ = make(FakePsutil([FakeProc(10)]), out=tmp, max_bytes=300)
            s._file = open(os.path.join(tmp, "host-telemetry.jsonl"), "w", encoding="utf-8")
            for _ in range(5):
                s.sample_once()
            s.stop()
            size = os.path.getsize(os.path.join(tmp, "host-telemetry.jsonl"))
        self.assertLessEqual(size, 300)
        self.assertTrue(s.truncated)

    def test_error_isolation_and_stop(self):
        ps = FakePsutil([FakeProc(10)])
        ps.Process = lambda pid: (_ for _ in ()).throw(RuntimeError("boom"))
        s, _ = make(ps, max_consecutive_errors=3)
        for _ in range(3):
            self.assertIsNone(s.sample_once())
        self.assertEqual(s.errors, 3)
        self.assertEqual(s.stopped_reason, "repeated_errors")
        self.assertTrue(s.last_error.startswith("RuntimeError: boom"))

    def test_thread_stops_after_errors_and_joins(self):
        ps = FakePsutil([FakeProc(10)])
        ps.Process = lambda pid: (_ for _ in ()).throw(RuntimeError("boom"))
        s = ht.HostSampler(None, [10], psutil_module=ps, max_consecutive_errors=2, top_source=lambda: [])  # psutil server path
        s.interval = 0.01  # test-only; the public minimum is 0.5
        s.start()
        s._thread.join(3)
        self.assertFalse(s._thread.is_alive())
        s.stop()
        self.assertEqual(s.summary()["errors"], 2)

    def test_privacy_key_sets(self):
        ps = FakePsutil([FakeProc(10, children=[FakeProc(11)]), FakeProc(20, cpu=1.0)], disk=Disk(1, 1))
        s, _ = make(ps, top=3)
        s.sample_once()
        ps.procs[20].cpu = 2.0
        rec = s.sample_once()
        self.assertEqual(set(rec), ht.RECORD_KEYS)
        self.assertEqual(set(rec["server"]), ht.SERVER_KEYS)
        self.assertEqual(set(rec["disk"]), ht.DISK_KEYS)
        self.assertTrue(rec["top"])
        for row in rec["top"]:
            self.assertEqual(set(row), ht.TOP_KEYS)
        text = json.dumps(rec)
        for word in ("cmdline", "\"exe\"","cwd", "environ", "username", "secret"):
            self.assertNotIn(word, text)

    def test_top_zero_has_no_process_list(self):
        s, _ = make(FakePsutil([FakeProc(10), FakeProc(20)]), top=0)
        rec = s.sample_once()
        self.assertIsNone(rec["top"])
        self.assertFalse(rec["top_skipped"])

    def test_top_clamped(self):
        s, _ = make(FakePsutil([FakeProc(10)]), top=99)
        self.assertEqual(s.top, ht.MAX_TOP)
        s2 = ht.HostSampler(None, [10], interval=0.1, psutil_module=FakePsutil())
        self.assertEqual(s2.interval, ht.MIN_INTERVAL)

    def test_own_processes_excluded(self):
        child = FakeProc(11, cpu=1.0)
        ps = FakePsutil([FakeProc(10, cpu=1.0, children=[child]), FakeProc(12, cpu=1.0), FakeProc(20, cpu=1.0)])
        ps.procs[11] = child
        s, _ = make(ps, top=5, pids=[10, 12])
        s.sample_once()
        for p in ps.procs.values():
            p.cpu += 1.0
        rec = s.sample_once()
        self.assertEqual([r["pid"] for r in rec["top"]], [20])

    def test_top_window_spans_skipped_sample(self):
        ps = FakePsutil([FakeProc(10), FakeProc(20, cpu=1.0)])
        clock = Clock()
        orig = ps.process_iter
        state = {"slow": False}

        def scan(attrs=None, ad_value=None):
            if state["slow"]:
                clock.t += 0.5  # simulated slow scan over the 100 ms budget
            return orig()
        ps.process_iter = scan
        s, _ = make(ps, clock=clock, top=3, budget_ms=100)
        first = s.sample_once()
        self.assertIsNone(first["top_window_s"])
        clock.t += 1.0
        state["slow"] = True
        skipped = s.sample_once()
        self.assertTrue(skipped["top_skipped"])
        self.assertIsNone(skipped["top_window_s"])
        state["slow"] = False
        clock.t += 0.5
        third = s.sample_once()
        self.assertFalse(third["top_skipped"])
        self.assertAlmostEqual(third["interval_s"], 1.0)
        self.assertAlmostEqual(third["top_window_s"], 2.0)  # spans the skipped sample: two intervals

    def test_budget_skips_top(self):
        ps = FakePsutil([FakeProc(10), FakeProc(20)])
        clock = Clock()
        orig = ps.process_iter

        def slow(attrs=None, ad_value=None):
            clock.t += 1.0  # simulated slow scan
            return orig()
        ps.process_iter = slow
        s, _ = make(ps, clock=clock, top=3, budget_ms=100)
        rec = s.sample_once()
        self.assertTrue(rec["top_skipped"])
        self.assertIsNone(rec["top"])
        self.assertGreaterEqual(rec["collect_ms"], 1000)
        self.assertEqual(s.summary()["max_collect_ms"], rec["collect_ms"])

    def test_real_psutil_sanity(self):
        import psutil
        s = ht.HostSampler(None, [os.getpid()], top=3)
        began = time.monotonic()
        first = s.sample_once()
        time.sleep(0.2)
        sum(i * i for i in range(300000))
        second = s.sample_once()
        self.assertLess(time.monotonic() - began, 10)
        self.assertEqual(s.errors, 0)
        self.assertEqual(second["server"]["status"], "ok")
        self.assertIsInstance(second["server"]["rss_bytes"], int)
        self.assertIsInstance(second["server"]["cpu_delta_s"], float)
        self.assertIsInstance(second["interval_s"], float)
        self.assertGreater(second["interval_s"], 0.1)
        self.assertIsInstance(second["host_cpu_percent"], float)
        self.assertIsInstance(second["mem_used_percent"], float)
        self.assertIsInstance(second["collect_ms"], float)
        self.assertEqual(set(second), ht.RECORD_KEYS)
        self.assertIsNone(first["interval_s"])
        self.assertIsNotNone(psutil)


def build_entry(pid, name, create, user, kernel, ws, base, name_offset, next_offset):
    entry = bytearray(256)
    struct.pack_into("<II", entry, 0, next_offset, 3)
    struct.pack_into("<qqq", entry, 32, create, user, kernel)
    nbytes = len(name.encode("utf-16-le"))
    struct.pack_into("<HH", entry, 56, nbytes, nbytes)
    struct.pack_into("<Q", entry, 64, base + name_offset)
    struct.pack_into("<Q", entry, 80, pid)
    struct.pack_into("<Q", entry, 144, ws)
    return entry


class NtBackendTests(unittest.TestCase):
    def test_parse_synthetic_buffer(self):
        base = 0x10000000
        names = {0: "System Idle Process", 1: "C:\\x\\Alpha.exe", 2: "beta.exe"}
        size = 256 * 3 + 512
        raw = bytearray(size)
        pos = 256 * 3
        specs = [(0, 0, 0, 0, 0), (4321, 1_000_000_000, 20_000_000, 10_000_000, 5000),
                 (99, 2_000_000_000, 10_000_000, 0, 7000)]
        for i, (pid, create, user, kernel, ws) in enumerate(specs):
            name = names[i]
            encoded = name.encode("utf-16-le")
            raw[pos:pos + len(encoded)] = encoded
            entry = build_entry(pid, name, create, user, kernel, ws, base, pos, 256 if i < 2 else 0)
            raw[i * 256:(i + 1) * 256] = entry
            pos += len(encoded)
        rows = ht.parse_process_buffer(bytes(raw), base)
        self.assertEqual([r[0] for r in rows], [4321, 99])
        self.assertEqual(rows[0], (4321, "Alpha.exe", 100.0, 3.0, 5000))
        self.assertEqual(rows[1][1:], ("beta.exe", 200.0, 1.0, 7000))

    def test_failure_marks_unavailable_without_fallback(self):
        def boom():
            raise OSError("no ntdll")
        s, _ = make(FakePsutil([FakeProc(10), FakeProc(20, cpu=1.0)]), top=3, top_source=boom)
        s.top_backend = "ntquery"
        rec = s.sample_once()
        s.sample_once()
        summary = s.summary()
        self.assertIn("top_processes", summary["unavailable_fields"])
        self.assertEqual(summary["top_backend"], "unavailable")
        self.assertEqual(summary["errors"], 1)
        self.assertFalse(rec["top"])

    @unittest.skipUnless(os.name == "nt", "Windows only")
    def test_real_matches_psutil_and_scan_cost(self):
        import psutil
        sum(i * i for i in range(2000000))
        rows = {r[0]: r for r in ht.nt_process_snapshot()}
        self.assertNotIn(0, rows)
        me = psutil.Process(os.getpid())
        pid, name, create, cpu, rss = rows[me.pid]
        times = me.cpu_times()
        self.assertLess(abs(create - 11644473600 - me.create_time()), 1.0)
        self.assertLess(abs(cpu - (times.user + times.system)), 0.5)
        self.assertEqual(name.lower(), me.name().lower())
        self.assertLess(abs(rss - me.memory_info().rss), 0.2 * me.memory_info().rss)
        costs = []
        for _ in range(10):
            began = time.perf_counter()
            ht.nt_process_snapshot()
            costs.append((time.perf_counter() - began) * 1000)
        print(f"nt scan median_ms={statistics.median(costs):.2f} max_ms={max(costs):.2f} procs={len(rows)}")
        self.assertLess(statistics.median(costs), 500)


class Snap:
    """Mutable fake NT snapshot: rows are (pid, name, create, cpu, rss, ppid)."""

    def __init__(self, *rows):
        self.rows = {r[0]: list(r) for r in rows}
        self.calls = 0

    def __call__(self):
        self.calls += 1
        return [tuple(r) for r in self.rows.values()]

    def set(self, *row):
        self.rows[row[0]] = list(row)

    def cpu(self, pid, value):
        self.rows[pid][3] = value


def nt_make(snap, **kwargs):
    kwargs.setdefault("top_every", 1)
    return make(FakePsutil([]), snapshot_source=snap, top_source=None, **kwargs)


class NtTreeTests(unittest.TestCase):
    def test_parse_parent_field(self):
        base = 0x10000000
        raw = bytearray(256 + 128)
        entry = build_entry(7, "a.exe", 10_000_000, 0, 0, 1, base, 256, 0)
        struct.pack_into("<Q", entry, 88, 4242)
        raw[0:256] = entry
        raw[256:256 + 10] = "a.exe".encode("utf-16-le")
        self.assertEqual(ht.parse_process_buffer(bytes(raw), base, True)[0][5], 4242)
        self.assertEqual(len(ht.parse_process_buffer(bytes(raw), base)[0]), 5)

    def test_chain_depth_three_and_source(self):
        snap = Snap((10, "s.exe", 10.0, 1.0, 100, 1), (11, "c.exe", 11.0, 1.0, 10, 10),
                    (12, "g.exe", 12.0, 1.0, 10, 11), (13, "gg.exe", 13.0, 2.0, 10, 12), (14, "o.exe", 14.0, 1.0, 999, 1))
        s, _ = nt_make(snap, top=0)
        rec = s.sample_once()
        self.assertEqual(rec["server"]["source"], "ntquery")
        self.assertEqual(rec["server"]["rss_bytes"], 130)
        self.assertEqual(snap.calls, 1)

    def test_cycle_terminates(self):
        snap = Snap((10, "a.exe", 10.0, 1.0, 1, 11), (11, "b.exe", 11.0, 1.0, 2, 10))
        s, _ = nt_make(snap, top=0, pids=[10])
        self.assertEqual(s.sample_once()["server"]["rss_bytes"], 3)

    def test_reused_parent_pid_excluded(self):
        snap = Snap((10, "s.exe", 10.0, 1.0, 1, 1), (11, "old.exe", 5.0, 1.0, 50, 10))  # child older than parent
        s, _ = nt_make(snap, top=0)
        self.assertEqual(s.sample_once()["server"]["rss_bytes"], 1)

    def test_missing_parent_orphan_not_included(self):
        snap = Snap((10, "s.exe", 10.0, 1.0, 1, 1), (12, "orph.exe", 12.0, 1.0, 50, 11))
        s, _ = nt_make(snap, top=0)
        self.assertEqual(s.sample_once()["server"]["rss_bytes"], 1)

    def test_child_appears_and_exits(self):
        snap = Snap((10, "s.exe", 10.0, 5.0, 1, 1))
        s, clock = nt_make(snap, top=0)
        s.sample_once()
        snap.set(11, "c.exe", 11.0, 100.0, 1, 10)  # new child with big pre-existing cpu: no delta on first sight
        snap.cpu(10, 6.0)
        clock.t += 1
        self.assertAlmostEqual(s.sample_once()["server"]["cpu_delta_s"], 1.0)
        snap.cpu(11, 100.5)
        clock.t += 1
        self.assertAlmostEqual(s.sample_once()["server"]["cpu_delta_s"], 0.5)
        del snap.rows[11]
        clock.t += 1
        rec = s.sample_once()
        self.assertEqual(rec["server"]["cpu_delta_s"], 0.0)  # exited child dropped, no negative

    def test_root_pid_reused_unavailable(self):
        snap = Snap((10, "s.exe", 10.0, 5.0, 1, 1))
        s, clock = nt_make(snap, top=0)
        s.sample_once()
        snap.set(10, "other.exe", 99.0, 1.0, 1, 1)
        clock.t += 1
        rec = s.sample_once()
        self.assertEqual((rec["server"]["status"], rec["server"]["reason"]), ("unavailable", "pid_reused"))
        self.assertIsNone(rec["server"]["rss_bytes"])
        self.assertIsNone(rec["server"]["cpu_delta_s"])

    def test_cpu_delta_matches_sum_over_three_samples(self):
        snap = Snap((10, "s.exe", 10.0, 1.0, 1, 1), (11, "c.exe", 11.0, 2.0, 1, 10), (12, "d.exe", 12.0, 3.0, 1, 11))
        s, clock = nt_make(snap, top=0)
        s.sample_once()
        total = 0.0
        for step in (1, 2):
            for pid, inc in ((10, 0.25 * step), (11, 0.5), (12, 0.125)):
                snap.cpu(pid, snap.rows[pid][3] + inc)
                total += inc
            clock.t += 1
            rec = s.sample_once()
            self.assertAlmostEqual(rec["server"]["cpu_delta_s"], 0.25 * step + 0.625)
        self.assertAlmostEqual(total, 0.25 * 3 + 1.25)

    def test_own_exclusion_includes_client_children(self):
        snap = Snap((10, "s.exe", 10.0, 1.0, 1, 1), (12, "cl.exe", 12.0, 1.0, 1, 1), (13, "clc.exe", 13.0, 1.0, 1, 12),
                    (14, "clcc.exe", 14.0, 1.0, 1, 13), (20, "other.exe", 20.0, 1.0, 1, 1))
        s, clock = nt_make(snap, top=5, pids=[10, 12])
        s.sample_once()
        for pid in snap.rows:
            snap.cpu(pid, snap.rows[pid][3] + 1.0)
        clock.t += 1
        rec = s.sample_once()
        self.assertEqual([r["pid"] for r in rec["top"]], [20])
        self.assertEqual(set(rec["top"][0]), ht.TOP_KEYS)

    def test_snapshot_once_per_sample_and_skipped_when_unneeded(self):
        snap = Snap((10, "s.exe", 10.0, 1.0, 1, 1), (20, "o.exe", 20.0, 1.0, 1, 1))
        s, clock = nt_make(snap, top=3, top_every=2)
        for _ in range(4):
            s.sample_once()
            clock.t += 1
        self.assertEqual(snap.calls, 4)

    def test_nt_failure_falls_back_to_psutil(self):
        def boom():
            raise OSError("no ntdll")
        ps = FakePsutil([FakeProc(10, rss=42)])
        s = ht.HostSampler(None, [10], top=3, psutil_module=ps, clock=Clock(), wall=lambda: 1.7e9, snapshot_source=boom)
        rec = s.sample_once()
        self.assertEqual(rec["server"]["source"], "psutil")
        self.assertEqual(rec["server"]["status"], "ok")
        self.assertEqual(rec["server"]["rss_bytes"], 42)
        self.assertFalse(rec["top"])
        summary = s.summary()
        self.assertEqual(summary["top_backend"], "unavailable")
        self.assertIn("top_processes", summary["unavailable_fields"])
        self.assertEqual(s.sample_once()["server"]["source"], "psutil")
        self.assertEqual(s.errors, 1)

    def test_privacy_keys_nt(self):
        snap = Snap((10, "C:\\secret\\s.exe", 10.0, 1.0, 1, 1), (20, "C:\\secret\\o.exe", 20.0, 1.0, 1, 1))
        s, clock = nt_make(snap, top=3)
        s.sample_once()
        snap.cpu(20, 2.0)
        clock.t += 1
        rec = s.sample_once()
        self.assertEqual(set(rec), ht.RECORD_KEYS)
        self.assertEqual(set(rec["server"]), ht.SERVER_KEYS)
        self.assertNotIn("secret", json.dumps(rec))
        self.assertEqual(rec["top"][0]["name"], "o.exe")

    def test_descendants_bounds(self):
        rows = [(i, "x", float(i), 0.0, 0, i - 1) for i in range(1, 200)]
        index = {}
        for r in rows:
            index.setdefault(r[5], []).append(r)
        self.assertEqual(len(ht.descendants(index, rows[0], max_depth=5)), 6)
        self.assertEqual(len(ht.descendants(index, rows[0], max_nodes=10)), 10)

    @unittest.skipUnless(os.name == "nt", "Windows only")
    def test_real_parent_field_resolves_self(self):
        rows = ht.nt_process_snapshot(True)
        me = [r for r in rows if r[0] == os.getpid()][0]
        import psutil
        self.assertEqual(me[5], psutil.Process().ppid())


class DefaultOffTests(unittest.TestCase):
    def test_flags_default_off(self):
        import run_mixed_world_soak as soak
        args = soak.build_parser().parse_args(["--engine", "e", "--output", "o"])
        self.assertFalse(args.host_telemetry)
        self.assertEqual(args.host_telemetry_top, 0)
        self.assertEqual(args.host_telemetry_interval, 1.0)
        self.assertEqual(args.host_telemetry_top_every, 1)
        on = soak.build_parser().parse_args(["--engine", "e", "--output", "o", "--host-telemetry", "--host-telemetry-top", "5"])
        self.assertTrue(on.host_telemetry)
        self.assertEqual(on.host_telemetry_top, 5)


def import_soak():
    """Import the runner; under `python -I` the user-site psutil is hidden, so fall back to an inert stub (argument parsing only)."""
    stubbed = False
    try:
        import psutil  # noqa: F401
    except ImportError:
        sys.modules["psutil"] = types.ModuleType("psutil")
        stubbed = True
    try:
        import run_mixed_world_soak as soak
    finally:
        if stubbed:
            sys.modules.pop("psutil", None)  # never leak the stub into the tests that need the real module
    return soak


class RetentionCapTests(unittest.TestCase):
    def test_validate_cap_range(self):
        self.assertEqual(ht.validate_cap_mb(1), 1)
        self.assertEqual(ht.validate_cap_mb(256), 256)
        for bad in (0, -1, 257, 1.5, "8", None, True):
            with self.assertRaises(ValueError):
                ht.validate_cap_mb(bad)

    def test_default_compatibility(self):
        s = ht.HostSampler(None, [10], psutil_module=FakePsutil())
        self.assertEqual((s.max_bytes, s.max_lines), (8 * 1024 * 1024, 20000))
        soak = import_soak()
        args = soak.build_parser().parse_args(["--engine", "e", "--output", "o"])
        self.assertIsNone(args.host_telemetry_max_mb)
        self.assertEqual(soak.resolve_telemetry_cap(args), {})

    def test_derived_cap_arithmetic_and_ceiling(self):
        # 28800 s at 1 s, top 5: rows = 28800*1.05+1 = 30241, row = 1012 B -> 29.19 MiB -> 30
        self.assertEqual(ht.derive_cap_mb(28800, 1.0, 5), 30)
        self.assertEqual(ht.derive_cap_mb(120, 1.0, 0), 1)  # floor
        self.assertEqual(ht.derive_cap_mb(10 ** 7, 0.5, 10), 256)  # hard ceiling
        self.assertEqual(ht.derive_cap_mb(28800, 0.1, 5), ht.derive_cap_mb(28800, 0.5, 5))  # interval floor 0.5

    def test_runner_cap_wiring(self):
        soak = import_soak()
        base = ["--engine", "e", "--output", "o", "--host-telemetry", "--host-telemetry-top", "5"]
        p = soak.build_parser()
        self.assertEqual(soak.resolve_telemetry_cap(p.parse_args(base + ["--host-telemetry-max-mb", "40"])),
                         {"max_bytes": 40 * 1024 * 1024, "max_lines": None})
        self.assertEqual(soak.resolve_telemetry_cap(p.parse_args(base + ["--host-telemetry-max-mb", "auto"]))["max_bytes"],
                         30 * 1024 * 1024)
        for bad in ("0", "257", "abc", "1.5", ""):
            with self.assertRaises(ValueError):
                soak.resolve_telemetry_cap(p.parse_args(base + ["--host-telemetry-max-mb", bad]))

    def test_truncation_counts_dropped_rows(self):
        with tempfile.TemporaryDirectory() as tmp:
            s, _ = make(FakePsutil([FakeProc(10)]), out=tmp, max_lines=3)
            s._file = open(os.path.join(tmp, "host-telemetry.jsonl"), "w", encoding="utf-8")
            for _ in range(10):
                s.sample_once()
            s.stop()
            with open(os.path.join(tmp, "host-telemetry.jsonl"), encoding="utf-8") as f:
                lines = f.read().splitlines()
        summary = s.summary()
        self.assertEqual(len(lines), 3)
        self.assertTrue(summary["truncated"])
        self.assertEqual(summary["samples"], 10)  # sampling continues after truncation
        self.assertEqual((summary["rows_written"], summary["rows_dropped"]), (3, 7))
        self.assertEqual(summary["bytes_written"], sum(len(x) + 1 for x in lines))
        self.assertEqual((summary["max_bytes"], summary["max_lines"]), (8 * 1024 * 1024, 3))

    def test_no_line_cap_keeps_all_rows_within_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            s, _ = make(FakePsutil([FakeProc(10)]), out=tmp, max_lines=None, max_bytes=1024 * 1024)
            s._file = open(os.path.join(tmp, "host-telemetry.jsonl"), "w", encoding="utf-8")
            for _ in range(25):
                s.sample_once()
            s.stop()
        summary = s.summary()
        self.assertFalse(summary["truncated"])
        self.assertEqual((summary["rows_written"], summary["rows_dropped"]), (25, 0))

    def test_no_file_means_no_drops(self):
        s, _ = make(FakePsutil([FakeProc(10)]), max_lines=1)
        for _ in range(3):
            s.sample_once()
        self.assertEqual((s.summary()["rows_written"], s.summary()["rows_dropped"], s.summary()["truncated"]), (0, 0, False))


if __name__ == "__main__":
    unittest.main()
