#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Bound the lifetime of a direct QMI LOC request, even with no NMEA data."""
from contextlib import contextmanager
import fcntl
import os
from pathlib import Path
import pwd
import re
import select
import stat
import subprocess as sp
import sys
import time

RUN = Path("/run/cheip-gnss")
CLI = "/usr/bin/qmicli"
LEASE = 180.0
POLL = 0.5
TIMEOUT = 15


def now():
    return time.clock_gettime(time.CLOCK_BOOTTIME)


@contextmanager
def locked(name):
    with (RUN / name).open("a") as fp:
        fcntl.flock(fp, fcntl.LOCK_EX)
        yield


def read_request():
    try:
        token, expires = (RUN / "wanted").read_text().split()
        if token.isdecimal() and now() < float(expires) <= now() + LEASE:
            return token
    except (OSError, ValueError, UnicodeError):
        pass
    return None


def clear():
    for name in ("wanted", "nmea", "nmea.new"):
        (RUN / name).unlink(missing_ok=True)


def control(on):
    with locked("control"):
        if not on:
            clear()
            return
        token = read_request()
        if token:
            (RUN / "wanted").write_text(f"{token} {now() + LEASE}")
            return
        clear()
        token = str(time.monotonic_ns())
        (RUN / "wanted").write_text(f"{token} {now() + LEASE}")
        try:
            sp.Popen([sys.executable, "-I", "-B", __file__, "worker", token],
                     stdin=sp.DEVNULL, stdout=sp.DEVNULL, stderr=sp.DEVNULL,
                     close_fds=True, start_new_session=True)
        except OSError:
            clear()
            raise


class TraceClock:
    """Only advancing GNSS seconds refresh the 30 s receipt window."""
    def __init__(self):
        self.second = None
        self.since = None

    def accept(self, sentence, received):
        match = re.fullmatch(rb"\$[A-Z]{2}(?:GGA|RMC),(\d\d)(\d\d)(\d\d)(?:\.\d+)?,[ -~]{1,230}", sentence)
        if not match:
            return False
        # A corrupt future time must not move the clock past good fixes.
        body, star, check = sentence[1:].partition(b"*")
        if star:
            checksum = 0
            for octet in body:
                checksum ^= octet
            if check.upper() != b"%02X" % checksum:
                return False
        h, m, sec = map(int, match.groups())
        if h > 23 or m > 59 or sec > 59:
            return False
        current = h * 3600 + m * 60 + sec
        if self.second is not None:
            # GGA and RMC may both describe this second. Neither can
            # extend its deadline. Ignore delayed frames across midnight.
            delta = (current - self.second) % 86400
            if not delta:
                return received - self.since < 1
            if delta >= 43200:
                return False
        self.second, self.since = current, received
        return True


def active(token):
    with locked("control"):
        return read_request() == token


def publish(token, sentence, gid, clock):
    with locked("control"):
        if read_request() != token:
            return False
        received = now()
        if clock.since is not None and received - clock.since >= 30:
            # Keep the last UTC second even after eviction. Otherwise a
            # frozen stream would repopulate the cache on the next poll.
            (RUN / "nmea").unlink(missing_ok=True)
        # Pass only the sentence to the cache, never a diagnostic prefix.
        if sentence and sentence.startswith(b"NMEA: '") and sentence.endswith(b"'"):
            sentence = sentence[7:-1]
        if sentence and clock.accept(sentence, received):
            tmp = RUN / "nmea.new"
            tmp.unlink(missing_ok=True)
            with tmp.open("xb") as out:
                out.write(sentence + b"\n")
                os.fchown(out.fileno(), -1, gid)
                os.fchmod(out.fileno(), 0o640)
            tmp.replace(RUN / "nmea")
        return True


def follow(args, token, gid):
    process = sp.Popen(args, stdout=sp.PIPE, stderr=sp.DEVNULL)
    try:
        pending = b""
        clock = TraceClock()
        while publish(token, None, gid, clock):
            if not select.select([process.stdout], [], [], POLL)[0]:
                continue
            data = os.read(process.stdout.fileno(), 4096)
            if not data:
                return "stream-ended"
            *lines, pending = (pending + data).split(b"\n")
            if len(pending) > 256:
                pending = b""
            for line in lines:
                if not publish(token, line.rstrip(b"\r"), gid, clock):
                    return "cancelled"
        return "cancelled"
    finally:
        # This exact child only. A numeric CID can occur on other services.
        process.stdout.close()
        if process.poll() is None:
            process.terminate()
        try:
            process.wait(timeout=2)
        except sp.TimeoutExpired:
            process.kill()
            process.wait()


def session(token, device, gid):
    args = [CLI, "-p", "-d", str(device)]
    # Obtain the client before starting a fix. A stalled LOC start can
    # then still be stopped using our own CID.
    allocated = sp.run(args + ["--loc-noop", "--client-no-release-cid"],
                       stdout=sp.PIPE, stderr=sp.DEVNULL, timeout=TIMEOUT)
    ids = re.findall(rb"(?m)^[ \t]*CID: '([0-9]{1,3})'[ \t]*$", allocated.stdout)
    if len(ids) != 1 or not 1 <= int(ids[0]) < 255:
        return "no-cid"
    args.append("--client-cid=" + ids[0].decode())
    result = "cancelled"
    cleanup = "--loc-noop"
    try:
        if not allocated.returncode and active(token):
            cleanup = "--loc-stop"
            start = sp.run(args + ["--loc-start", "--client-no-release-cid"],
                           stdout=sp.DEVNULL, stderr=sp.DEVNULL, timeout=TIMEOUT)
            if start.returncode:
                result = "start-failed"
            elif active(token):
                result = follow(args + ["--loc-follow-nmea", "--client-no-release-cid"], token, gid)
    except sp.TimeoutExpired:
        result = "start-timeout"
    finally:
        # Release only after the follower has exited. No LOC stop for a
        # cancelled allocation that never attempted to start a session.
        stop = sp.run(args + [cleanup], stdout=sp.DEVNULL, stderr=sp.DEVNULL, timeout=TIMEOUT)
    return result if not stop.returncode else "stop-unconfirmed"


def worker(token):
    # A rapid off/on can create a new request while the old stop is pending.
    with locked("session"):
        result = "unavailable"
        try:
            if not active(token):
                return
            devices = [p for p in Path("/dev").glob("wwan0qmi*")
                       if re.fullmatch(r"wwan0qmi[0-9]+", p.name) and stat.S_ISCHR(p.lstat().st_mode)]
            if len(devices) == 1:
                result = session(token, devices[0], pwd.getpwnam("cheip").pw_gid)
        except sp.TimeoutExpired:
            result = "timeout-unconfirmed"
        except (KeyError, OSError):
            result = "worker-error"
        finally:
            with locked("control"):
                if read_request() in (None, token):
                    clear()
                (RUN / "last-result").write_text(result + "\n")
                (RUN / "last-result").chmod(0o644)


if __name__ == "__main__":
    os.umask(0o077)
    RUN.mkdir(exist_ok=True)
    info = RUN.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid or info.st_mode & 0o022:
        sys.exit(1)
    RUN.chmod(0o711)
    if sys.argv[1:] in (["gps-on"], ["gps-off"]):
        control(sys.argv[1] == "gps-on")
    elif len(sys.argv) == 3 and sys.argv[1] == "worker" and sys.argv[2].isdecimal():
        worker(sys.argv[2])
    else:
        sys.exit(2)
