"""Reproducible offline audit. Use an imported, trusted local Godot project."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import argparse, hashlib, os, shutil, subprocess, sys, tempfile

here=Path(__file__).resolve().parent
root=here.parents[1]
project=root/'project'
source=project/'assets/aipro_3d'
parser=argparse.ArgumentParser()
parser.add_argument('--workers',type=int,default=4,choices=range(1,9))
parser.add_argument('--blender',default=shutil.which('blender') or '/Applications/Blender.app/Contents/MacOS/Blender')
args=parser.parse_args()

def fingerprints():
    files=[*source.glob('*.glb'),*(source/'kanto').glob('*.glb'),*project.glob('scripts/*.gd'),here/'roster-review.csv',here/'rig_audit.gd',here/'rig_contacts.py',here/'crossing_visibility.py',here/'exact_contact.py']
    return {str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}

def check(*cmd):
    subprocess.run(cmd,cwd=here,check=True,timeout=3600)

before=fingerprints()
with tempfile.TemporaryDirectory(prefix='aipro-qa-') as work:
    check(sys.executable,'clip_review.py')
    capture=subprocess.run(['godot','--headless','--path',str(project),'--log-file',work+'/godot.log','--quit-after','15','-s','../tools/animation/rig_audit.gd','--',work],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=900)
    if capture.returncode or 'SCRIPT ERROR' in capture.stdout or capture.stdout.count('SAMPLED ')!=258:
        raise SystemExit(capture.stdout)
    def scan(worker):
        for mode in ('shape','contacts','classify','visibility','exact'):
            check(args.blender,'-b','-t','1','--disable-autoexec','--python-exit-code','1','-P','rig_contacts.py','--',work,str(worker),str(args.workers),mode)
    with ThreadPoolExecutor(args.workers) as pool:
        list(pool.map(scan,range(args.workers)))
    if before!=fingerprints():
        raise SystemExit('Sources changed during audit. Rerun against a stable revision.')
    for i in range(1,259):
        shutil.copyfile(Path(work)/f'{i}.classified',Path(work)/f'{i}.cross')
    check(sys.executable,'rig_report.py',work)
    check(sys.executable,'classify_report.py',work)
    check(args.blender,'-b','-t','1','--disable-autoexec','--python-exit-code','1','-P','separation.py','--',work)
    check(sys.executable,'audit.py')
