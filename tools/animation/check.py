"""Fail closed even when Godot returns zero after a script assertion."""
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

here = Path(__file__).resolve().parent
project = here.parents[1] / "project"
for script in ("verify.py", "mesh_test.py"):
    subprocess.run([sys.executable,script],cwd=here,check=True,timeout=60)

with TemporaryDirectory() as temp:
    for script, cwd, expected in [
        ("clearance_test.gd",project,1),
        ("import_test.gd",project,1), ("motion_test.gd",project,3), ("stance_test.gd",project,3),
        ("clock_test.gd",here,1), ("runtime.gd",here,3)
    ]:
        cmd = ["godot","--headless","--log-file",str(Path(temp)/"run.log"),
               "--quit-after","10","-s",str(here/script)]
        run = subprocess.run(cmd,cwd=cwd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                             text=True,timeout=90)
        print(run.stdout,flush=True)
        passed = sum(s.startswith("PASS ") for s in run.stdout.splitlines())
        if run.returncode or "SCRIPT ERROR" in run.stdout or passed != expected:
            raise SystemExit(f"{script}: {passed}/{expected} checks passed, exit {run.returncode}")
