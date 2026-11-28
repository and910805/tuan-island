"""Opt-in, bounded host-wide sampler for attributing seconds-long stalls (diagnostic data only).

Runs in a daemon thread. Records only: pid, image basename, cpu delta and rss for other processes
(never command lines, paths, environments, user names or window titles). Any internal failure is
counted and isolated; it never raises into the caller.
"""

import collections
import json
import os
import struct
import threading
import time

MAX_TOP = 10
MIN_INTERVAL = 0.5

# File retention. Default (no explicit cap) stays 8 MiB / 20000 rows so existing runs are unchanged.
DEFAULT_MAX_BYTES = 8 * 1024 * 1024
DEFAULT_MAX_LINES = 20000
MIN_CAP_MB = 1
MAX_CAP_MB = 256  # hard ceiling for any explicit or derived cap
ROW_BYTES_BASE = 512  # estimated JSONL row size = base + per-top-entry bytes (measured ~882 B at top=5)
ROW_BYTES_PER_TOP = 100


def validate_cap_mb(value):
    """Return an int MiB cap in [MIN_CAP_MB, MAX_CAP_MB]; raise ValueError otherwise (bool/float/str garbage rejected)."""
    if isinstance(value, bool) or not isinstance(value, int) or not MIN_CAP_MB <= value <= MAX_CAP_MB:
        raise ValueError(f"host telemetry cap must be an integer {MIN_CAP_MB}-{MAX_CAP_MB} MiB")
    return value


def derive_cap_mb(seconds, interval, top):
    """MiB needed to keep every row of a run (5 % row-count margin, estimated row size), clamped to the hard ceiling."""
    interval = max(MIN_INTERVAL, float(interval))
    rows = float(seconds) / interval * 1.05 + 1
    row_bytes = ROW_BYTES_BASE + ROW_BYTES_PER_TOP * max(0, min(MAX_TOP, int(top)))
    needed = -(-int(rows * row_bytes) // (1024 * 1024))
    return max(MIN_CAP_MB, min(MAX_CAP_MB, needed))

RECORD_KEYS = {"seq", "mono_s", "unix_s", "interval_s", "collect_ms", "server", "host_cpu_percent",
               "mem_used_percent", "mem_available_bytes", "disk", "top", "top_skipped",
               "top_window_s"}
SERVER_KEYS = {"status", "cpu_delta_s", "cpu_percent_of_one_core", "rss_bytes", "tree_partial", "source", "reason"}
TOP_KEYS = {"pid", "name", "cpu_delta_s", "rss_bytes"}
DISK_KEYS = {"status", "read_bytes_delta", "write_bytes_delta", "busy_ms_delta"}


STATUS_INFO_LENGTH_MISMATCH = 0xC0000004
MAX_NT_BUFFER = 16 * 1024 * 1024
_TICKS = 1e7  # 100 ns units per second


MAX_TREE_DEPTH = 64
MAX_TREE_NODES = 4096


def descendants(children_by_parent, root, max_depth=MAX_TREE_DEPTH, max_nodes=MAX_TREE_NODES):
    """Root plus descendants from snapshot rows (pid, name, create, cpu, rss, ppid).

    Cycle-safe (visited set), bounded by depth and size. A child counts only if it was created at or after its
    parent: Windows keeps a stale ppid after the parent exits, so an older "child" means a reused parent PID.
    """
    seen = {root[0]}
    out = [root]
    frontier = [root]
    depth = 0
    while frontier and depth < max_depth and len(out) < max_nodes:
        nxt = []
        for parent in frontier:
            for child in children_by_parent.get(parent[0], ()):
                if child[0] in seen or child[2] < parent[2]:
                    continue
                seen.add(child[0])
                out.append(child)
                nxt.append(child)
                if len(out) >= max_nodes:
                    return out
        frontier = nxt
        depth += 1
    return out


def parse_process_buffer(raw, base_address, with_parent=False):
    """Walk SYSTEM_PROCESS_INFORMATION (x64) entries in `raw`; yield (pid, name, create_s, cpu_s, rss_bytes).

    With `with_parent` each row gets a 6th field: InheritedFromUniqueProcessId (offset 88).
    ImageName.Buffer is an absolute pointer into the same buffer, so `base_address` is the address `raw`
    had when the kernel filled it. pid 0 (System Idle Process) is excluded.
    """
    offset, size = 0, len(raw)
    rows = []
    while offset + 152 <= size:
        next_offset, = struct.unpack_from("<I", raw, offset)
        length, = struct.unpack_from("<H", raw, offset + 56)
        pointer, = struct.unpack_from("<Q", raw, offset + 64)
        create, user, kernel = struct.unpack_from("<qqq", raw, offset + 32)
        pid, = struct.unpack_from("<Q", raw, offset + 80)
        working_set, = struct.unpack_from("<Q", raw, offset + 144)
        name = ""
        start = pointer - base_address
        if length and 0 <= start and start + length <= size:
            name = bytes(raw[start:start + length]).decode("utf-16-le", "replace")
        if pid != 0:
            row = (pid, os.path.basename(name), create / _TICKS, (user + kernel) / _TICKS, working_set)
            if with_parent:
                row += (struct.unpack_from("<Q", raw, offset + 88)[0],)
            rows.append(row)
        if next_offset == 0:
            break
        offset += next_offset
    return rows


def nt_process_snapshot(with_parent=False):
    """One NtQuerySystemInformation(SystemProcessInformation) call. Raises on non-Windows / ctypes failure."""
    if os.name != "nt":
        raise OSError("NtQuerySystemInformation is Windows-only")
    import ctypes
    from ctypes import wintypes
    query = ctypes.WinDLL("ntdll").NtQuerySystemInformation
    query.argtypes = [ctypes.c_ulong, ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong)]
    query.restype = ctypes.c_long
    size = 1024 * 1024
    while True:
        buffer = ctypes.create_string_buffer(size)
        needed = ctypes.c_ulong(0)
        status = query(5, buffer, size, ctypes.byref(needed)) & 0xFFFFFFFF
        if status == 0:
            return parse_process_buffer(buffer.raw, ctypes.addressof(buffer), with_parent)
        if status != STATUS_INFO_LENGTH_MISMATCH:
            raise OSError(f"NtQuerySystemInformation status 0x{status:08X}")
        size = max(size * 2, int(needed.value) + 65536)
        if size > MAX_NT_BUFFER:
            raise OSError("NtQuerySystemInformation buffer cap exceeded")


class HostSampler:
    def __init__(self, output_dir, target_pids, interval=1.0, top=0, psutil_module=None, clock=time.monotonic,
                 wall=time.time, ring_size=300, max_lines=DEFAULT_MAX_LINES, max_bytes=DEFAULT_MAX_BYTES, budget_ms=4000.0,
                 max_consecutive_errors=5, own_pids=None, top_every=1, top_source=None, snapshot_source=None):
        if psutil_module is None:
            import psutil as psutil_module
        self.ps = psutil_module
        self.path = None if output_dir is None else os.path.join(str(output_dir), "host-telemetry.jsonl")
        self.target_pids = list(target_pids)
        self.interval = max(MIN_INTERVAL, float(interval))
        self.top = max(0, min(MAX_TOP, int(top)))
        self.top_every = max(1, min(60, int(top_every)))
        self.clock, self.wall = clock, wall
        self.ring = collections.deque(maxlen=ring_size)
        self.max_lines, self.max_bytes, self.budget_ms = max_lines, max_bytes, budget_ms
        self.max_consecutive_errors = max_consecutive_errors
        self.extra_own = set(own_pids or ())
        self.own_runner = os.getpid()
        self.errors = 0
        self.consecutive_errors = 0
        self.last_error = None
        self.stopped_reason = None
        self.truncated = False
        self.samples = 0
        self.max_interval_s = 0.0
        self.max_collect_ms = 0.0
        self.max_top_scan_ms = 0.0
        self.top_scans = 0
        self.top_skipped_scans = 0
        self.top_unreadable = 0
        self.unavailable = set()
        # snapshot_source yields (pid, name, create, cpu, rss, ppid) rows and serves server tree, own set and top-N.
        # A legacy injected top_source (5-field rows, no parents) keeps the psutil server path.
        injected = top_source is not None or snapshot_source is not None
        if snapshot_source is None and top_source is None:
            snapshot_source = lambda: nt_process_snapshot(True)  # noqa: E731
        self.snapshot_source = snapshot_source
        self.top_source = top_source or nt_process_snapshot
        self.top_backend = "injected" if injected else "ntquery"
        self._top_disabled = False
        self._nt_failed = False
        self._root_id = None
        self._lines = 0
        self._bytes = 0
        self.rows_dropped = 0  # rows sampled while a file was open but not persisted because a cap was hit
        self.rows_write_failed = 0
        self._file = None
        self._prev_mono = None
        self._prev_server = {}
        self._prev_procs = {}
        self._prev_procs_mono = None
        self._top_window_s = None
        self._prev_disk = None
        self._stop = threading.Event()
        self._thread = None
        self._lock = threading.Lock()

    # -- lifecycle -------------------------------------------------------------------------
    def start(self):
        try:
            self.ps.cpu_percent(interval=None)  # prime: first real sample then covers the interval since start
            if self.path:
                self._file = open(self.path, "w", encoding="utf-8")
        except Exception as error:
            self._note_error(error)
        self._thread = threading.Thread(target=self._loop, name="host-telemetry", daemon=True)
        self._thread.start()

    def stop(self, timeout=3.0):
        self._stop.set()
        thread = self._thread
        if thread is not None and thread.is_alive():
            thread.join(timeout)
        file, self._file = self._file, None
        if file is not None:
            try:
                file.close()
            except Exception:
                pass

    def _loop(self):
        while not self._stop.is_set():
            began = self.clock()
            self.sample_once()
            if self.stopped_reason:
                break
            self._stop.wait(max(0.0, self.interval - (self.clock() - began)))

    # -- one sample ------------------------------------------------------------------------
    def sample_once(self):
        """Collect, store and return one record; returns None on isolated failure."""
        try:
            record = self._collect()
        except Exception as error:
            self._note_error(error)
            return None
        self.consecutive_errors = 0
        with self._lock:
            self.ring.append(record)
            self.samples += 1
            self.max_interval_s = max(self.max_interval_s, record["interval_s"] or 0.0)
            self.max_collect_ms = max(self.max_collect_ms, record["collect_ms"])
        self._write(record)
        return record

    def _note_error(self, error):
        self.errors += 1
        self.consecutive_errors += 1
        self.last_error = f"{type(error).__name__}: {str(error)[:80]}"
        if self.consecutive_errors >= self.max_consecutive_errors:
            self.stopped_reason = "repeated_errors"

    def _collect(self):
        began = self.clock()
        mono = began
        interval = None if self._prev_mono is None else round(mono - self._prev_mono, 4)
        dt = None if interval is None else (mono - self._prev_mono)
        self._prev_mono = mono
        ps = self.ps
        record = {"seq": self.samples, "mono_s": round(mono, 4), "unix_s": round(self.wall(), 4), "interval_s": interval}
        snapshot = self._snapshot()
        record["server"] = self._server(dt, snapshot)
        record["host_cpu_percent"] = self._guard("host_cpu", lambda: float(ps.cpu_percent(interval=None)))
        memory = self._guard("memory", lambda: ps.virtual_memory())
        record["mem_used_percent"] = None if memory is None else float(memory.percent)
        record["mem_available_bytes"] = None if memory is None else int(memory.available)
        record["disk"] = self._disk()
        record["top"] = None
        record["top_skipped"] = False
        record["top_window_s"] = None
        if self.top > 0 and record["seq"] % self.top_every == 0:
            self._top_window_s = None
            result = self._top(began, snapshot)
            self.top_scans += 1
            self.max_top_scan_ms = max(self.max_top_scan_ms, (self.clock() - began) * 1000)
            record["top_window_s"] = self._top_window_s
            if result is None:
                record["top_skipped"] = True
                self.top_skipped_scans += 1
                self.unavailable.add("top_processes_over_budget")
            else:
                record["top"] = result
        record["collect_ms"] = round((self.clock() - began) * 1000, 2)
        return record

    def _guard(self, field, call):
        try:
            return call()
        except Exception:
            self.unavailable.add(field)
            return None

    def _key(self, process):
        return (process.pid, process.create_time())

    def _snapshot(self):
        """One process snapshot per sample (None when no NT backend or it failed; failure disables it for good)."""
        if self.snapshot_source is None or self._nt_failed:
            return None
        try:
            return list(self.snapshot_source())
        except Exception as error:  # no guessing: server falls back to psutil, top-N becomes unavailable
            self._nt_failed = True
            self._top_disabled = True
            self.top_backend = "unavailable"
            self.errors += 1
            self.last_error = f"{type(error).__name__}: {str(error)[:80]}"
            if self.top > 0:
                self.unavailable.add("top_processes")
            return None

    @staticmethod
    def _children_index(snapshot):
        index = {}
        for row in snapshot:
            index.setdefault(row[5], []).append(row)
        return index

    def _unavailable_server(self, source, partial=False, reason=None):
        self._prev_server = {}
        self.unavailable.add("server")
        return {"status": "unavailable", "cpu_delta_s": None, "cpu_percent_of_one_core": None, "rss_bytes": None,
                "tree_partial": partial, "source": source, "reason": reason}

    def _server_nt(self, dt, snapshot):
        root_pid = self.target_pids[0]
        root = next((row for row in snapshot if row[0] == root_pid), None)
        if root is None:
            return self._unavailable_server("ntquery", reason="root_missing")
        if self._root_id is None:
            self._root_id = (root_pid, root[2])
        elif self._root_id != (root_pid, root[2]):
            self.unavailable.add("server_pid_reused")
            return self._unavailable_server("ntquery", reason="pid_reused")  # never attribute to a different process
        current, rss, delta, matched = {}, 0, 0.0, False
        for row in descendants(self._children_index(snapshot), root):
            key = (row[0], row[2])
            current[key] = row[3]
            rss += row[4]
            if key in self._prev_server:  # same pid AND create time; new children get no first-sample delta
                delta += max(0.0, row[3] - self._prev_server[key])
                matched = True
        self._prev_server = current
        pct = round(delta / dt * 100, 1) if (matched and dt and dt > 0) else None
        return {"status": "ok", "cpu_delta_s": round(delta, 4) if matched else None, "cpu_percent_of_one_core": pct,
                "rss_bytes": rss, "tree_partial": False, "source": "ntquery", "reason": None}

    def _server(self, dt, snapshot=None):
        if snapshot is not None:
            return self._server_nt(dt, snapshot)
        ps = self.ps
        gone = (ps.NoSuchProcess, ps.AccessDenied, getattr(ps, "ZombieProcess", ps.NoSuchProcess))
        current, rss, delta, matched, partial = {}, 0, 0.0, False, False
        for pid in self.target_pids[:1]:  # server is first; its tree is the process under study
            try:
                root = ps.Process(pid)
            except gone:
                return self._unavailable_server("psutil")
            try:
                tree = [root, *root.children(recursive=True)]
            except gone:
                tree, partial = [root], True  # child exited mid-enumeration; keep the root
            for process in tree:
                try:
                    with process.oneshot():
                        key = self._key(process)
                        times = process.cpu_times()
                        total = times.user + times.system
                        rss += process.memory_info().rss
                except gone:
                    continue
                current[key] = total
                if key in self._prev_server:  # same pid AND create_time, so no PID-reuse deltas
                    delta += max(0.0, total - self._prev_server[key])
                    matched = True
        self._prev_server = current
        if not current:
            self.unavailable.add("server")
            return {"status": "unavailable", "cpu_delta_s": None, "cpu_percent_of_one_core": None, "rss_bytes": None,
                    "tree_partial": partial, "source": "psutil", "reason": None}
        pct = round(delta / dt * 100, 1) if (matched and dt and dt > 0) else None
        return {"status": "ok", "cpu_delta_s": round(delta, 4) if matched else None, "cpu_percent_of_one_core": pct, "rss_bytes": rss,
                "tree_partial": partial, "source": "psutil", "reason": None}

    def _disk(self):
        try:
            counters = self.ps.disk_io_counters()
        except Exception:
            counters = None
        if counters is None:
            self.unavailable.add("disk")
            return {"status": "unavailable", "read_bytes_delta": None, "write_bytes_delta": None, "busy_ms_delta": None}
        now = (counters.read_bytes, counters.write_bytes, getattr(counters, "busy_time", None))
        prev, self._prev_disk = self._prev_disk, now
        if getattr(counters, "busy_time", None) is None:
            self.unavailable.add("disk_busy_time")
        if prev is None:
            return {"status": "ok", "read_bytes_delta": None, "write_bytes_delta": None, "busy_ms_delta": None}
        busy = None if now[2] is None or prev[2] is None else max(0, now[2] - prev[2])
        return {"status": "ok", "read_bytes_delta": max(0, now[0] - prev[0]), "write_bytes_delta": max(0, now[1] - prev[1]),
                "busy_ms_delta": busy}

    def _own(self, snapshot=None):
        ps = self.ps
        own = {self.own_runner, *self.extra_own, *self.target_pids}
        if snapshot is not None:
            index, by_pid = self._children_index(snapshot), {row[0]: row for row in snapshot}
            for pid in self.target_pids:
                if pid in by_pid:
                    own.update(row[0] for row in descendants(index, by_pid[pid]))
            return own
        for pid in self.target_pids:
            try:
                own.update(child.pid for child in ps.Process(pid).children(recursive=True))
            except Exception:
                pass
        return own

    def _top(self, began, snapshot=None):
        current, rows, unreadable = {}, [], 0
        if self._top_disabled:
            self.unavailable.add("top_processes")
            return []
        own = self._own(snapshot)
        try:
            source = snapshot if snapshot is not None else list(self.top_source())
        except Exception as error:  # no slow psutil fallback: top-N is simply unavailable
            self._top_disabled = True
            self.top_backend = "unavailable"
            self.unavailable.add("top_processes")
            self.errors += 1
            self.last_error = f"{type(error).__name__}: {str(error)[:80]}"
            return []
        for pid, raw_name, created, total, rss, *_rest in source:
            if (self.clock() - began) * 1000 > self.budget_ms:
                return None  # keep the previous baseline; skip this scan's top-N
            if pid in own:
                continue
            if pid is None or total is None or rss is None or created is None or raw_name is None:
                unreadable += 1
                continue
            key = (pid, created)
            current[key] = total
            before = self._prev_procs.get(key)
            if before is not None:
                rows.append({"pid": pid, "name": os.path.basename(str(raw_name)),
                             "cpu_delta_s": round(max(0.0, total - before), 4), "rss_bytes": rss})
        self.top_unreadable = unreadable
        self._top_window_s = None if self._prev_procs_mono is None else round(began - self._prev_procs_mono, 4)
        self._prev_procs = current
        self._prev_procs_mono = began
        rows.sort(key=lambda row: row["cpu_delta_s"], reverse=True)
        return rows[:self.top]

    # -- storage / reporting ---------------------------------------------------------------
    def _write(self, record):
        if self._file is None:
            return
        if self.truncated:
            self.rows_dropped += 1
            return
        line = json.dumps(record, separators=(",", ":")) + "\n"
        if (self.max_lines is not None and self._lines + 1 > self.max_lines) or self._bytes + len(line) > self.max_bytes:
            self.truncated = True
            self.rows_dropped += 1
            return
        try:
            self._file.write(line)
            self._file.flush()
            self._lines += 1
            self._bytes += len(line)
        except Exception as error:
            self.rows_write_failed += 1
            self._note_error(error)

    def last(self, count=30):
        with self._lock:
            return list(self.ring)[-count:]

    def summary(self):
        with self._lock:
            return {"samples": self.samples, "max_interval_s": round(self.max_interval_s, 4),
                    "max_collect_ms": round(self.max_collect_ms, 2),
                    "max_top_scan_ms": round(self.max_top_scan_ms, 2), "top_scans": self.top_scans,
                    "top_skipped_scans": self.top_skipped_scans, "top_unreadable": self.top_unreadable,
                    "top_every": self.top_every, "top_backend": self.top_backend, "errors": self.errors, "last_error": self.last_error,
                    "truncated": self.truncated, "stopped_reason": self.stopped_reason,
                    # truncated=True means the file cap was hit: rows after the cut were still sampled (see samples) and
                    # kept in the in-memory ring and summary, but not written; rows_dropped counts them.
                    "max_bytes": self.max_bytes, "max_lines": self.max_lines, "rows_written": self._lines,
                    "bytes_written": self._bytes, "rows_dropped": self.rows_dropped,
                    "rows_write_failed": self.rows_write_failed,
                    "unavailable_fields": sorted(self.unavailable), "interval_requested_s": self.interval, "top": self.top}
