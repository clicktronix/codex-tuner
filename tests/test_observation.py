#!/usr/bin/env python3
"""Cancellation at the TERM/KILL boundary must not abandon the owned group."""

import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
DOCTOR = Path(os.environ.get('OBSERVATION_DOCTOR', ROOT / 'plugins/codex-tuner/scripts/setup/doctor.py'))


class Observation(unittest.TestCase):
    def test_timeout_does_not_wait_for_detached_pipe_writer(self):
        # A detached helper inherits both pipes but is outside the observed group.
        with tempfile.TemporaryDirectory() as temp:
            done = Path(temp) / 'done'
            helper = f'from pathlib import Path; import time; time.sleep(3); Path({str(done)!r}).touch()'
            wrapper = f"""import subprocess, sys, time
subprocess.Popen([sys.executable, '-c', {helper!r}], start_new_session=True)
time.sleep(10)
"""
            runner = f"""import sys
sys.path.insert(0, {str(DOCTOR.parent)!r})
import doctor
print(doctor.command([sys.executable, '-c', {wrapper!r}], '.', 0.5)[0])
"""
            try:
                result = subprocess.run(
                    [sys.executable, '-B', '-c', runner],
                    text=True,
                    capture_output=True,
                    timeout=2,
                    check=True,
                )
                self.assertEqual(result.stdout.strip(), '124')
            finally:
                deadline = time.monotonic() + 5
                while not done.exists() and time.monotonic() < deadline:
                    time.sleep(0.05)
                self.assertTrue(done.exists(), 'detached helper did not finish independently')

    def test_interrupt_during_cleanup_is_delivered_after_reaping(self):
        with tempfile.TemporaryDirectory(prefix='codex-observe-') as temp:
            pidfile = Path(temp) / 'child'
            child_code = 'import os,signal,sys,time; from pathlib import Path; signal.signal(signal.SIGTERM,signal.SIG_IGN); Path(sys.argv[1]).write_text(str(os.getpid())); time.sleep(30)'
            runner = f"""
import importlib.util,os,signal,subprocess,sys,time
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,{str(ROOT / 'plugins/codex-tuner/scripts/setup')!r})
spec=importlib.util.spec_from_file_location('doctor_under_test',{str(DOCTOR)!r})
doctor=importlib.util.module_from_spec(spec);spec.loader.exec_module(doctor)
child=subprocess.Popen([sys.executable,'-c',{child_code!r},{str(pidfile)!r}],start_new_session=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
deadline=time.monotonic()+8
while not Path({str(pidfile)!r}).exists() and time.monotonic()<deadline: time.sleep(.01)
if not Path({str(pidfile)!r}).exists(): child.kill();child.wait();raise SystemExit('child never became ready')
# Deterministically inject a single cancellation after TERM, before KILL.
doctor.time.sleep=lambda _: os.kill(os.getpid(),signal.SIGINT)
try: doctor.stop(child)
except KeyboardInterrupt: raise SystemExit(130)
raise SystemExit('cancellation was lost')
"""
            process = subprocess.Popen(
                [sys.executable, '-c', runner],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                start_new_session=True,
            )
            try:
                out, err = process.communicate(timeout=12)
                self.assertEqual(process.returncode, 130, out + err)
                pid = int(pidfile.read_text())
                state = subprocess.run(
                    ['ps', '-p', str(pid), '-o', 'stat='], text=True, capture_output=True
                ).stdout.strip()
                self.assertTrue(not state or state.startswith('Z'), f'child survived: {state}')
            finally:
                if pidfile.exists():
                    try:
                        os.killpg(int(pidfile.read_text()), signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                if process.poll() is None:
                    process.kill()
                    process.communicate()


if __name__ == '__main__':
    unittest.main()
