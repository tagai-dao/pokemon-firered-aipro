"""Run repeatable Godot checks. Passing is not a visual quality score."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.getenv("GODOT") or shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"
CHECKS = {
    "champion_retry": "CHAMPION_RETRY true",
    "cloud_conflict": "queue retry, conflicts and local recovery: true",
    "league_ui": "LEAGUE UI passed",
    "league_forfeit": "LEAGUE SETTLEMENT passed",
    "cape_porch": "CAPE surfaces=",
    "save_roundtrip": "ROUNDTRIP failures=0",
    "interior_rooms": "loaded; 0 failed",
    "arcade_walk": "CELADON failures=0",
    "combat_scale": "COMBAT SCALE passed",
    "cover_camera": "Cover camera and model overlay checks passed",
    "label_edges": "label edges PASS",
    "night_prologue": "NIGHT PROLOGUE model=true",
    "pallet_lab": "LAB CHECK: walked in and returned to Pallet Town",
    "portrait_touch": "Squirtle idle range",
    "route1": "PARITY zone=",
    "streamed_water": "PASS Route 19 late water load",
    "whiteout_return": "Whiteout returned home",
    "gym_deck": "GYM DECK PASS",
    "ridge_ring": "RIDGE PASS",
    "ride_check": "RIDE failures=0",
    "trainer_group": "TRAINER GROUP PASS",
    "minimap_budget": "MINIMAP PASS",
    "viridian_walk": "VIRIDIAN failures=0",
    "tree_occlusion": "PASS tree occlusion and recovery, sign visibility",
    "hero_motion": "HERO motion failures=0",
    "companion_motion": "PASS walk, run, reverse and stop",
    "portrait_switch": "SWITCH PASS",
    "spray_turntable": "SPRAY PASS",
    "bag_catalog": "BAG CATALOG PASS",
    "mobile_controls": "all four skill hit targets passed.",
    "battle_pause": "BATTLE PAUSE passed",
    "battle_interrupt": "SWITCH_DONE failures=0",
    "deployment_recovery": "DEPLOY_DONE failures=0",
    "electric_recovery": "VOLT_DONE failures=0",
    "sprint_stream": "SPRINT_STREAM failures=0",
    "sprint_mobile": "SPRINT_STREAM failures=0",
    "sprint_single": "SPRINT_STREAM failures=0",
    "wrist_controls": "COAST_FIELD_DONE failures=0",
    "town_signs": "SIGNS_DONE readings=21 failures=0",
    "cape_pavilion": "PAVILION_DONE failures=0",
    "png_uids": "PNG_CHECK 44 failures=0",
    "braking_phases": "BRAKING_DONE phases=48 failed=false",
    "model_stream_state": "MODEL_STREAM_STATE failures=0",
    "close_check": "COMPLETE actors=214 / 214 failures=0",
    "species_motion": "TOTAL 151 animated=151 failed=false",
    "surf_reflections": "DONE REFLECTION errors=0",
    "dialogue_locale": "Dialogue tests passed for zh_CN and en",
}

BIPEDS = {s.lower(): s for s in ("Wartortle", "Charmander", "Charmeleon", "Psyduck", "Pikachu")}
for species in BIPEDS:
    for suffix in ("", "_turn"):
        CHECKS[species + suffix] = CHECKS["companion_motion"]


def run(name, home):
    marker = CHECKS[name]
    species = BIPEDS.get(name.removesuffix("_turn"))
    script = "companion_motion" if species else name
    if name in {"sprint_mobile", "sprint_single"}:
        script = "sprint_stream"
    frame_limit = 30000 if name in {"league_forfeit", "electric_recovery"} else 6000
    args = [GODOT, "--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--path", str(ROOT / "project"),
            "--script", str(ROOT / "verification" / (script + ".gd")), "--quit-after", str(frame_limit), "--"]
    if species:
        args.append(species)
        if name.endswith("_turn"):
            args.extend(["green", "short"])
    elif name == "route1":
        args.extend(["models", "follower"])
    elif name == "close_check":
        args.extend([home, "quick"])
    elif name in {"wrist_controls", "town_signs", "cape_pavilion", "png_uids"}:
        args.append(str(Path(home) / name))
        if name == "wrist_controls":
            args.extend(["watch", "fast"])
    elif name in {"sprint_mobile", "sprint_single"}:
        args.append("--mobile-build")
        if name == "sprint_single":
            args.append("--single-stream")
    args.extend(["--no-analytics", "--sound-test"])
    env = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, TMPDIR=home + os.sep,
               XDG_DATA_HOME=home + "/data", XDG_CONFIG_HOME=home + "/config", XDG_CACHE_HOME=home + "/cache")
    try:
        result = subprocess.run(args, cwd=ROOT, env=env,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, timeout=240)
    except subprocess.TimeoutExpired:
        print("TIMEOUT", name)
        return False
    log = result.stdout
    errors = ("ERROR:", "Failed loading resource:", "Parse Error:", "FATAL:",
              "ObjectDB instances leaked", "in use at exit")
    ok = result.returncode == 0 and marker in log and not any(e in log for e in errors)
    print("PASS" if ok else "FAIL", name, flush=True)
    if script == "companion_motion":
        for line in log.splitlines():
            if line.startswith(("companion ", "turn minimum_distance=", "FAIL ")):
                print(line, flush=True)
    if not ok:
        print(log[:2500], log[-500:])
    return ok

if __name__ == "__main__":
    results = []
    for name in sys.argv[1:] or CHECKS:
        with tempfile.TemporaryDirectory() as home:
            results.append(run(name, home))
    sys.exit(0 if all(results) else 1)
