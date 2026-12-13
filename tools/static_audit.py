#!/usr/bin/env python3
"""
Idle Kingdoms — Permanent Static Audit & Modularization Regression Verifier.

Verifies:
  1. Rojo build (`rojo build default.project.json -o KingdomIdle.rbxlx`) exit == 0
  2. Luau require DAG & zero cycles
  3. Zero duplicate function definitions within any file
  4. All 9 production/offline safety flags remain `false`
  5. Exact Remote inventory (names, classes, handlers, validation guards)
  6. Exact provider/callback/hook wiring inventory
  7. Exact service Init() & Start() sequence and server loops
  8. Exact Studio test actions & legacy test ID/assertion counts
  9. Optional JSON snapshot export & before/after structural comparison (`--compare`)
"""

import argparse
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"

EXPECTED_FALSE_FLAGS = [
    "ALLOW_ARCHER_TOWER",
    "STUDIO_TEST_UNLOCK_BYPASS",
    "ALLOW_NEW_WORLD_IN_PROD",
    "ALLOW_MERGE_IN_PROD",
    "ALLOW_ENCOUNTERS_IN_PROD",
    "ALLOW_PVP_IN_PROD",
    "ALLOW_RNG_ARENA_IN_PROD",
    "ALLOW_WORLD_BOSSES_IN_PROD",
    "ALLOW_DEPLETABLE",
]


def find_rojo() -> str:
    local_app = os.environ.get("LOCALAPPDATA", "")
    cand = Path(local_app) / "Rojo" / "bin" / "rojo.exe"
    if cand.exists():
        return str(cand)
    return "rojo"


def run_rojo_build() -> dict:
    rojo = find_rojo()
    proc = subprocess.run(
        [rojo, "build", "default.project.json", "-o", "KingdomIdle.rbxlx"],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
    )
    return {
        "exit_code": proc.returncode,
        "stdout": proc.stdout.strip(),
        "stderr": proc.stderr.strip(),
    }


def collect_files() -> dict[str, list[str]]:
    out = {}
    for p in sorted(SRC.rglob("*.luau")):
        rel = p.relative_to(ROOT).as_posix()
        out[rel] = p.read_text(encoding="utf-8", errors="replace").splitlines()
    return out


def check_requires_and_cycles(files: dict[str, list[str]]) -> dict:
    req_pat = re.compile(r"require\(([^)]+)\)")
    name_to_rel = {Path(rel).stem: rel for rel in files}
    adj: dict[str, set[str]] = defaultdict(set)
    edge_count = 0
    for rel, lines in files.items():
        src_name = Path(rel).stem
        for line in lines:
            if line.strip().startswith("--"):
                continue
            for m in req_pat.finditer(line):
                target = m.group(1).strip()
                parts = re.split(r'[:.]|WaitForChild\("|"\)', target)
                parts = [
                    x.strip('"')
                    for x in parts
                    if x.strip('"')
                    and x.strip('"')
                    not in (
                        "script",
                        "Parent",
                        "Services",
                        "ServerModules",
                        "Combat",
                        "Persistence",
                        "HUD",
                        "HUDFolder",
                        "Shared",
                        "ReplicatedStorage",
                        "ServerScriptService",
                        "game",
                    )
                ]
                short = parts[-1] if parts else target
                if short in name_to_rel:
                    adj[src_name].add(short)
                    edge_count += 1

    visited, stack, cycles = set(), set(), []

    def dfs(u: str, path: list[str]):
        visited.add(u)
        stack.add(u)
        for v in sorted(adj[u]):
            if v not in visited:
                dfs(v, path + [v])
            elif v in stack:
                cycles.append(path[path.index(v) :] + [v])
        stack.remove(u)

    for node in sorted(name_to_rel):
        if node not in visited:
            dfs(node, [node])

    return {"file_count": len(files), "edge_count": edge_count, "cycles": cycles}


def check_duplicate_functions(files: dict[str, list[str]]) -> list[dict]:
    fn_pat = re.compile(r"^(?:local\s+)?function\s+([\w.:]+)\s*\(")
    dups = []
    for rel, lines in files.items():
        seen: dict[str, list[int]] = defaultdict(list)
        for i, line in enumerate(lines, 1):
            m = fn_pat.match(line)
            if m:
                seen[m.group(1)].append(i)
        for fn, locs in seen.items():
            if len(locs) > 1:
                dups.append({"file": rel, "function": fn, "lines": locs})
    return dups


def check_safety_flags(files: dict[str, list[str]]) -> dict:
    cfg = "\n".join(files["src/ReplicatedStorage/Shared/Config.luau"])
    found = {}
    for flag in EXPECTED_FALSE_FLAGS:
        m = re.search(rf"\b{flag}\s*=\s*(true|false)\b", cfg)
        found[flag] = m.group(1) if m else "MISSING"
    all_false = all(v == "false" for v in found.values())
    return {"flags": found, "all_false": all_false}


def extract_remotes(files: dict[str, list[str]]) -> dict:
    # Search Bootstrap + ServerModules for ensureRemote declarations and handler bindings
    server_files = [
        rel
        for rel in sorted(files)
        if rel == "src/ServerScriptService/Bootstrap.server.luau"
        or rel.startswith("src/ServerScriptService/ServerModules/")
    ]
    created = {}
    var_to_name = {}
    create_pat1 = re.compile(
        r'local\s+(\w+)\s*=\s*ensureRemote\(\s*"(Remote(?:Function|Event))"\s*,\s*"([^"]+)"\s*\)'
    )
    create_pat2 = re.compile(
        r'(\w+)\s*=\s*ensureRemote\(\s*"(Remote(?:Function|Event))"\s*,\s*"([^"]+)"\s*\)'
    )
    for rel in server_files:
        for line in files[rel]:
            s = line.strip()
            if s.startswith("--"):
                continue
            m = create_pat1.search(s) or create_pat2.search(s)
            if m:
                var_name, cls_name, rem_name = m.group(1), m.group(2), m.group(3)
                created[rem_name] = cls_name
                var_to_name[var_name] = rem_name

    # Collect handlers with parameter lists and validation flags
    handlers = {}
    h_pat = re.compile(
        r"^(?:[\w.]+\.)?(\w+)\.(OnServerInvoke|OnServerEvent)\s*(?:=\s*function|:Connect\(\s*function)\s*\(([^)]*)\)"
    )
    for rel in server_files:
        lines = files[rel]
        starts = []
        for idx, line in enumerate(lines):
            m = h_pat.match(line.strip())
            if m:
                starts.append((idx, m.group(1), m.group(2), m.group(3).strip()))
        for j, (st_idx, var_name, kind, params) in enumerate(starts):
            end_idx = starts[j + 1][0] if j + 1 < len(starts) else len(lines)
            # Clip at Players.PlayerAdded or return if last handler
            block_lines = []
            for k in range(st_idx, end_idx):
                if lines[k].startswith("Players.PlayerAdded") or lines[k].startswith("return "):
                    break
                block_lines.append(lines[k])
            block = "\n".join(block_lines)
            rem_name = var_to_name.get(var_name, var_name)
            # Normalize var name if remotes.<RemoteName> is used directly
            if var_name in created:
                rem_name = var_name
            guards = []
            if "requireSession" in block:
                guards.append("requireSession")
            if "IsSessionActive" in block and "requireSession" not in block:
                guards.append("IsSessionActiveOnly")
            if "checkRemoteRateLimit" in block:
                guards.append("rateLimit")
            if "lastCommandAt" in block:
                guards.append("cmdThrottle0.05")
            if "isFiniteNumber" in block:
                guards.append("finiteNum")
            if "isFiniteVector3" in block:
                guards.append("finiteVec3")
            if "targetUserId" in block:
                guards.append("targetUidGuard")
            if "IsKingInSafeVillage" in block:
                guards.append("safeVillage")
            if "HasActiveEncounter" in block or "HasActiveDuel" in block:
                guards.append("combatCtxGuard")
            handlers[rem_name] = {
                "kind": kind,
                "params": params,
                "guards": sorted(guards),
            }

    return {"created": created, "handlers": handlers}


def extract_bootstrap_wiring(files: dict[str, list[str]]) -> dict:
    boot_lines = files["src/ServerScriptService/Bootstrap.server.luau"]
    inits = []
    starts = []
    callbacks = []
    init_pat = re.compile(r"^(\w+Service\.(?:Init|InitAllPlots|InitSharedRegions))\(\)")
    start_pat = re.compile(r"^(\w+Service\.Start)\(")
    cb_pat = re.compile(
        r"^(\w+Service\.(?:Set\w*(?:Provider|Validator|Hooks|Callback|Blocker|Checker|WorldRunId|PlayerFrozen)|SetOn\w+|AddOn\w+Listener|AddActiveActivityChecker))\("
    )
    for line in boot_lines:
        s = line.strip()
        if s.startswith("--"):
            continue
        m = init_pat.match(s)
        if m:
            inits.append(m.group(1))
        m = start_pat.match(s)
        if m:
            starts.append(m.group(1))
        m = cb_pat.match(s)
        if m:
            callbacks.append(m.group(1))

    # Server loops across ServerScriptService (excluding StudioTestSuite / LegacyStudioTests)
    loops = []
    for rel, lines in sorted(files.items()):
        if not rel.startswith("src/ServerScriptService/"):
            continue
        if rel.endswith("StudioTestSuite.luau") or rel.endswith("LegacyStudioTests.luau"):
            continue
        for idx, line in enumerate(lines, 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            if "RunService.Heartbeat:Connect" in s or s == "while true do":
                # Ignore inline StudioTestHook Heartbeat if still inside Bootstrap (L>1550)
                if rel.endswith("Bootstrap.server.luau") and idx > 1550:
                    continue
                wait_val = None
                if s == "while true do":
                    for nxt in lines[idx : idx + 6]:
                        wm = re.search(r"task\.wait\(([^)]+)\)", nxt)
                        if wm:
                            wait_val = wm.group(1).strip()
                            break
                loops.append(
                    {
                        "file": Path(rel).stem,
                        "kind": "Heartbeat" if "Heartbeat" in s else "while_true",
                        "wait": wait_val,
                    }
                )

    return {
        "init_order": inits,
        "start_order": starts,
        "callbacks": callbacks,
        "server_loops": loops,
    }


def extract_test_inventory(files: dict[str, list[str]]) -> dict:
    act_pat = re.compile(r'(?:if|elseif)\s+action\s*==\s*"([^"]+)"')
    actions_by_file = {}
    all_actions = []
    legacy_test_ids = set()
    legacy_out_fields = set()

    for rel in [
        "src/ServerScriptService/Services/StudioTestSuite.luau",
        "src/ServerScriptService/Services/LegacyStudioTests.luau",
        "src/ServerScriptService/Bootstrap.server.luau",
    ]:
        if rel not in files:
            continue
        lines = files[rel]
        acts = []
        for line in lines:
            m = act_pat.search(line)
            if m:
                act = m.group(1)
                if act in ("Accept", "Decline", "Cancel"):
                    continue
                acts.append(act)
                all_actions.append(act)
        if acts:
            actions_by_file[rel] = acts

        # Extract legacy test IDs & assertion output fields (from LegacyStudioTests or Bootstrap > L1552)
        if rel.endswith("LegacyStudioTests.luau") or rel.endswith("Bootstrap.server.luau"):
            slice_lines = lines[1551:] if rel.endswith("Bootstrap.server.luau") else lines
            text = "\n".join(slice_lines)
            for m in re.finditer(r"\bP2-T\d+\b", text):
                legacy_test_ids.add(m.group(0))
            for m in re.finditer(r"\bout\.(\w+)\s*=", text):
                legacy_out_fields.add(m.group(1))

    # Check Studio-only guard for test modules
    prod_safe = True
    boot_txt = "\n".join(files["src/ServerScriptService/Bootstrap.server.luau"])
    for mod in ("StudioTestSuite", "LegacyStudioTests"):
        if mod in boot_txt:
            # Verify it only appears after `if RunService:IsStudio() then`
            idx_guard = boot_txt.find("if RunService:IsStudio() then")
            idx_mod = boot_txt.find(mod)
            if idx_guard == -1 or idx_mod < idx_guard:
                prod_safe = False
    r3_suite_rel = "src/ServerScriptService/Services/R3StudioVerifySuite.luau"
    if r3_suite_rel in files:
        r3_txt = "\n".join(files[r3_suite_rel])
        if "if not RunService:IsStudio() then" not in r3_txt:
            prod_safe = False
        if "R3StudioVerifySuite" in boot_txt:
            prod_safe = False

    return {
        "total_actions": len(all_actions),
        "all_actions_sorted": sorted(all_actions),
        "actions_by_file": actions_by_file,
        "legacy_test_ids": sorted(legacy_test_ids),
        "legacy_out_fields": sorted(legacy_out_fields),
        "studio_only_guarded": prod_safe,
    }


def extract_combat_audit(files: dict[str, list[str]]) -> dict:
    cs_rel = "src/ServerScriptService/Services/CombatService.luau"
    cs_lines = files[cs_rel]
    cs_text = "\n".join(cs_lines)

    # 1. Exact public API functions & parameter lists (handles multi-line signatures)
    api = {}
    fn_start = re.compile(r"^function CombatService\.(\w+)\s*\(")
    i = 0
    while i < len(cs_lines):
        m = fn_start.match(cs_lines[i])
        if m:
            fn_name = m.group(1)
            sig_buf = cs_lines[i]
            j = i
            depth = sig_buf.count("(") - sig_buf.count(")")
            while depth > 0 and j + 1 < len(cs_lines):
                j += 1
                sig_buf += " " + cs_lines[j].strip()
                depth = sig_buf.count("(") - sig_buf.count(")")
            # Extract parameter names (strip types & whitespace for clean comparison)
            p_start = sig_buf.find("(")
            p_depth = 0
            p_end = p_start
            for idx_c in range(p_start, len(sig_buf)):
                ch = sig_buf[idx_c]
                if ch == "(":
                    p_depth += 1
                elif ch == ")":
                    p_depth -= 1
                    if p_depth == 0:
                        p_end = idx_c
                        break
            raw_params = sig_buf[p_start + 1 : p_end].strip()
            # Split top-level commas (ignore commas inside {} or ())
            params = []
            cur, b_dep, p_dep = [], 0, 0
            for ch in raw_params:
                if ch == "{":
                    b_dep += 1
                elif ch == "}":
                    b_dep -= 1
                elif ch == "(":
                    p_dep += 1
                elif ch == ")":
                    p_dep -= 1
                if ch == "," and b_dep == 0 and p_dep == 0:
                    params.append("".join(cur).strip())
                    cur = []
                else:
                    cur.append(ch)
            if cur:
                params.append("".join(cur).strip())
            param_names = [p.split(":")[0].strip() for p in params if p]
            api[fn_name] = param_names
            i = j + 1
        else:
            i += 1

    # 2. External callers verification
    call_pat = re.compile(r"\bCombatService\.(\w+)")
    external_calls: dict[str, list[str]] = {}
    unresolved_calls = []
    for rel, lines in sorted(files.items()):
        if rel == cs_rel:
            continue
        called = set()
        for line in lines:
            if line.strip().startswith("--"):
                continue
            for m in call_pat.finditer(line):
                fn = m.group(1)
                called.add(fn)
                if fn not in api:
                    unresolved_calls.append({"file": rel, "symbol": fn})
        if called:
            external_calls[rel] = sorted(called)

    # 3. Combat sub-modules audit: Heartbeat count, reverse requires, duplicate state tables
    combat_files = [cs_rel] + [
        rel for rel in sorted(files) if rel.startswith("src/ServerScriptService/Services/Combat/")
    ]
    heartbeat_count = 0
    reverse_requires = []
    submodule_mutable_state = []
    forbidden_state_pat = re.compile(
        r"^local\s+(playerSoldiers|mobs|towerCooldowns|towerTargets|campHpByUser|campConqueredByUser|campAttackTimerByUser|frozenUsers|dismissSoldierDedupRings)\b"
    )
    for rel in combat_files:
        for idx, line in enumerate(files[rel], 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            if "RunService.Heartbeat:Connect" in s:
                heartbeat_count += 1
            if rel != cs_rel:
                if "require(" in s and "CombatService" in s:
                    reverse_requires.append(f"{rel}:{idx}")
                if forbidden_state_pat.match(line):
                    submodule_mutable_state.append(f"{rel}:{idx}: {s[:80]}")

    # 4. Key combat constants preservation across CombatService + Combat/*
    combined_combat = "\n".join("\n".join(files[rel]) for rel in combat_files)
    constants_present = {
        "WORLD_BOSS_TARGET_PREFIX": '"WorldBoss:"' in combined_combat,
        "MAX_DISMISS_SOLDIER_DEDUP_64": "MAX_DISMISS_SOLDIER_DEDUP = 64" in combined_combat,
        "MOB_SCAN_INTERVAL_0.4": "MOB_SCAN_INTERVAL = 0.4" in combined_combat,
        "TOWER_LOS_HEIGHT_7.2": ", 7.2)" in combined_combat,
        "AOE_LOS_HEIGHT_1.8": ", 1.8)" in combined_combat,
        "RANGED_LOS_TRANSPARENCY_0.85": ">= 0.85" in combined_combat,
        "AOE_TIEBREAK_1e-4": "> 1e-4" in combined_combat,
        "TOWER_IDLE_BACKOFF_0.25": "= 0.25" in combined_combat,
        "RANGED_SOLDIER_GT_10": "s.range > 10" in combined_combat,
    }

    return {
        "public_api": api,
        "public_api_count": len(api),
        "external_calls": external_calls,
        "unresolved_calls": unresolved_calls,
        "combat_files": combat_files,
        "heartbeat_count": heartbeat_count,
        "reverse_requires": reverse_requires,
        "submodule_mutable_state": submodule_mutable_state,
        "constants_present": constants_present,
    }


def extract_hud_audit(files: dict[str, list[str]], created_remotes: dict[str, str]) -> dict:
    hc_rel = "src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau"
    hud_files = [hc_rel] + [
        rel for rel in sorted(files) if rel.startswith("src/StarterPlayer/StarterPlayerScripts/HUD/")
    ]

    remote_pat = re.compile(r'Remotes:WaitForChild\("([^"]+)"\)')
    name_pat = re.compile(r'\.Name\s*=\s*"([^"]+)"')
    bindable_pat = re.compile(r'(?:WaitForChild|FindFirstChild)\("(\w+Event)"\)')
    forbidden_submod_state = re.compile(
        r"^local\s+(currentState|currentPlotId|isKingActive|currentControlMode|selectedHouseId|selectedBuildingId|selectedCampId|selectedDefenseId)\b"
    )

    remotes_ref = set()
    named_gui = set()
    bindables = set()
    on_client_event_count = 0
    on_client_event_in_submodules = []
    render_or_heartbeat_loops = []
    activated_count = 0
    reverse_requires = []
    submodule_state_dups = []

    for rel in hud_files:
        for idx, line in enumerate(files[rel], 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            for m in remote_pat.finditer(s):
                remotes_ref.add(m.group(1))
            for m in name_pat.finditer(s):
                named_gui.add(m.group(1))
            for m in bindable_pat.finditer(s):
                bindables.add(m.group(1))
            if ".OnClientEvent:Connect" in s:
                on_client_event_count += 1
                if rel != hc_rel:
                    on_client_event_in_submodules.append(f"{rel}:{idx}")
            if any(k in s for k in ("RenderStepped:Connect", "Heartbeat:Connect", "Stepped:Connect")):
                render_or_heartbeat_loops.append(f"{rel}:{idx}: {s[:80]}")
            if ".Activated:Connect" in s:
                activated_count += 1
            if rel != hc_rel:
                if "require(" in s and "HUDController" in s:
                    reverse_requires.append(f"{rel}:{idx}")
                if forbidden_submod_state.match(line):
                    submodule_state_dups.append(f"{rel}:{idx}: {s[:80]}")

    combined_hud = "\n".join("\n".join(files[rel]) for rel in hud_files)
    external_widgets = {
        "CollectionUI.Create": "CollectionUI.Create(" in combined_hud,
        "SkillTreeUI.Mount": "SkillTreeUI.Mount(" in combined_hud,
        "SharedWorldUI.Mount": "SharedWorldUI.Mount(" in combined_hud,
    }
    unresolved_remotes = sorted(r for r in remotes_ref if r not in created_remotes)

    return {
        "hud_files": hud_files,
        "remotes_referenced": sorted(remotes_ref),
        "unresolved_remotes": unresolved_remotes,
        "on_client_event_count": on_client_event_count,
        "on_client_event_in_submodules": on_client_event_in_submodules,
        "render_or_heartbeat_loops": render_or_heartbeat_loops,
        "named_gui_elements": sorted(named_gui),
        "activated_count": activated_count,
        "bindable_events": sorted(bindables),
        "external_widgets": external_widgets,
        "reverse_requires": reverse_requires,
        "submodule_state_dups": submodule_state_dups,
    }


def extract_persistence_audit(files: dict[str, list[str]]) -> dict:
    ps_rel = "src/ServerScriptService/Services/PlayerStateService.luau"
    ps_lines = files[ps_rel]

    # 1. Exact public API functions & parameter names
    api = {}
    fn_start = re.compile(r"^function PlayerStateService\.(\w+)\s*\(")
    i = 0
    while i < len(ps_lines):
        m = fn_start.match(ps_lines[i])
        if m:
            fn_name = m.group(1)
            sig_buf = ps_lines[i]
            j = i
            depth = sig_buf.count("(") - sig_buf.count(")")
            while depth > 0 and j + 1 < len(ps_lines):
                j += 1
                sig_buf += " " + ps_lines[j].strip()
                depth = sig_buf.count("(") - sig_buf.count(")")
            p_start = sig_buf.find("(")
            p_depth, p_end = 0, p_start
            for idx_c in range(p_start, len(sig_buf)):
                ch = sig_buf[idx_c]
                if ch == "(":
                    p_depth += 1
                elif ch == ")":
                    p_depth -= 1
                    if p_depth == 0:
                        p_end = idx_c
                        break
            raw_params = sig_buf[p_start + 1 : p_end].strip()
            params, cur, b_dep, p_dep = [], [], 0, 0
            for ch in raw_params:
                if ch == "{":
                    b_dep += 1
                elif ch == "}":
                    b_dep -= 1
                elif ch == "(":
                    p_dep += 1
                elif ch == ")":
                    p_dep -= 1
                if ch == "," and b_dep == 0 and p_dep == 0:
                    params.append("".join(cur).strip())
                    cur = []
                else:
                    cur.append(ch)
            if cur:
                params.append("".join(cur).strip())
            api[fn_name] = [p.split(":")[0].strip() for p in params if p]
            i = j + 1
        else:
            i += 1

    # 2. External callers verification
    call_pat = re.compile(r"\bPlayerStateService\.(\w+)")
    external_calls: dict[str, list[str]] = {}
    unresolved_calls = []
    for rel, lines in sorted(files.items()):
        if rel == ps_rel:
            continue
        called = set()
        for line in lines:
            if line.strip().startswith("--"):
                continue
            for m in call_pat.finditer(line):
                fn = m.group(1)
                called.add(fn)
                if fn not in api:
                    unresolved_calls.append({"file": rel, "symbol": fn})
        if called:
            external_calls[rel] = sorted(called)

    # 3. Sub-modules audit (active v7 runtime only; isolated v8 modules audited in extract_schema_v8_isolation)
    isolated_v8_set = {
        "src/ServerScriptService/Services/Persistence/SchemaV8.luau",
        "src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau",
        "src/ServerScriptService/Services/Persistence/DurableSettlement.luau",
        "src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau",
    }
    pers_files = [ps_rel] + [
        rel
        for rel in sorted(files)
        if rel.startswith("src/ServerScriptService/Services/Persistence/") and rel not in isolated_v8_set
    ]
    update_async_count = 0
    reverse_requires = []
    submodule_mutable_state = []
    unexpected_loops = []
    fault_ids = set()
    fault_pat = re.compile(r'checkFault\([^"]*"([^"]+)"')
    forbidden_state_pat = re.compile(
        r"^local\s+(playerAges|loadStatus|loadErrors|playerInitialized|sessionIds|sessionRevisions|persistentProfiles|activeCivMeta|lastTransitions|transitionUnknownUsers|civGenerations|testSeededUsers|saveInProgress)\b"
    )
    for rel in pers_files:
        for idx, line in enumerate(files[rel], 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            if ":UpdateAsync(" in s:
                update_async_count += 1
            for fm in fault_pat.finditer(s):
                fault_ids.add(fm.group(1))
            if "RunService.Heartbeat:Connect" in s or s == "while true do":
                unexpected_loops.append(f"{rel}:{idx}: {s[:80]}")
            if rel != ps_rel:
                if "require(" in s and "PlayerStateService" in s:
                    reverse_requires.append(f"{rel}:{idx}")
                if forbidden_state_pat.match(line):
                    submodule_mutable_state.append(f"{rel}:{idx}: {s[:80]}")

    combined = "\n".join("\n".join(files[rel]) for rel in pers_files)
    invariants = {
        "SCHEMA_VERSION_7": "SCHEMA_VERSION = 7" in combined,
        "DS_PROD_NAME": '"IdleKingdoms_V1"' in combined,
        "DS_STUDIO_NAME": '"IdleKingdoms_Studio_V1"' in combined,
        "KEY_PREFIX_PLAYER": '"player_" .. tostring(userId)' in combined,
        "SESSION_LOCK_TTL_180": "SESSION_LOCK_TTL = 180" in combined,
        "MAX_RECENT_TRANSITION_IDS_12": "MAX_RECENT_TRANSITION_IDS = 12" in combined,
        "MAX_RECENT_REWARD_IDS_32": "MAX_RECENT_REWARD_IDS = 32" in combined,
        "MAX_RECENT_DUEL_IDS_32": "MAX_RECENT_DUEL_IDS = 32" in combined,
        "OFFLINE_MIN_ELAPSED_15": "elapsed < 15" in combined,
        "OUTCOME_COMMITTED": '"Committed"' in combined,
        "OUTCOME_DEFINITIVE_FAILURE": '"DefinitiveFailure"' in combined,
        "OUTCOME_UNKNOWN": '"Unknown"' in combined,
    }

    return {
        "public_api": api,
        "public_api_count": len(api),
        "external_calls": external_calls,
        "unresolved_calls": unresolved_calls,
        "persistence_files": pers_files,
        "update_async_count": update_async_count,
        "fault_ids": sorted(fault_ids),
        "reverse_requires": reverse_requires,
        "submodule_mutable_state": submodule_mutable_state,
        "unexpected_loops": unexpected_loops,
        "invariants": invariants,
    }


def extract_schema_v8_isolation(files: dict[str, list[str]]) -> dict:
    sm_rel = "src/ServerScriptService/Services/Persistence/SchemaMigrations.luau"
    v8_rel = "src/ServerScriptService/Services/Persistence/SchemaV8.luau"
    mig_rel = "src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau"
    ds_rel = "src/ServerScriptService/Services/Persistence/DurableSettlement.luau"
    sfr_rel = "src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau"
    r4_cfg_rel = "src/ReplicatedStorage/Shared/ProgressionConfigV05.luau"
    r4_res_rel = "src/ServerScriptService/Services/Progression/ProgressionResolver.luau"
    r4_mrg_rel = "src/ServerScriptService/Services/Progression/KingdomMergeService.luau"
    r4_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/ProgressionV05PanelHelper.luau"
    r5_cfg_rel = "src/ReplicatedStorage/Shared/EconomyConfigV05.luau"
    r5_eco_rel = "src/ServerScriptService/Services/Economy/EconomyLedgerService.luau"
    r5_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/EconomyV05PanelHelper.luau"
    r6_cfg_rel = "src/ReplicatedStorage/Shared/ConstructionConfigV05.luau"
    r6_con_rel = "src/ServerScriptService/Services/Construction/ConstructionService.luau"
    r6_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/ConstructionV05PanelHelper.luau"
    r7_cfg_rel = "src/ReplicatedStorage/Shared/VillageConfigV05.luau"
    r7_vil_rel = "src/ServerScriptService/Services/Village/VillageNpcService.luau"
    r7_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/VillageV05PanelHelper.luau"
    r8_cat_rel = "src/ReplicatedStorage/Shared/CollectionCatalogV05.luau"
    r8_col_rel = "src/ServerScriptService/Services/Collection/CollectionService.luau"
    r8_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/CollectionV05PanelHelper.luau"
    r9_cfg_rel = "src/ReplicatedStorage/Shared/ModifierConfigV05.luau"
    r9_mod_rel = "src/ServerScriptService/Services/Modifiers/ModifierServiceV05.luau"
    r10_cfg_rel = "src/ReplicatedStorage/Shared/WorldConfigV05.luau"
    r10_wld_rel = "src/ServerScriptService/Services/World/DynamicWorldService.luau"
    r11_cfg_rel = "src/ReplicatedStorage/Shared/TerritoryConfigV05.luau"
    r11_ter_rel = "src/ServerScriptService/Services/Territory/TerritoryConquestService.luau"
    r12_cfg_rel = "src/ReplicatedStorage/Shared/CombatConfigV05.luau"
    r12_cmb_rel = "src/ServerScriptService/Services/Combat/ArmyCombatServiceV05.luau"
    r12_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/WorldArmyV05PanelHelper.luau"
    r13_cfg_rel = "src/ReplicatedStorage/Shared/DefenseConfigV05.luau"
    r13_def_rel = "src/ServerScriptService/Services/Defense/DefenseRaidService.luau"
    r14_cfg_rel = "src/ReplicatedStorage/Shared/KingConfigV05.luau"
    r14_kng_rel = "src/ServerScriptService/Services/King/KingServiceV05.luau"
    r15_cfg_rel = "src/ReplicatedStorage/Shared/WorldEventsConfigV05.luau"
    r15_evt_rel = "src/ServerScriptService/Services/World/WorldEventsService.luau"
    r16_cfg_rel = "src/ReplicatedStorage/Shared/DungeonConfigV05.luau"
    r16_dng_rel = "src/ServerScriptService/Services/Dungeon/DungeonService.luau"
    r17_cfg_rel = "src/ReplicatedStorage/Shared/MarketWheelConfigV05.luau"
    r17_mkt_rel = "src/ServerScriptService/Services/Economy/MarketWheelBuffService.luau"
    r18_cfg_rel = "src/ReplicatedStorage/Shared/ProgressionMetaConfigV05.luau"
    r18_prg_rel = "src/ServerScriptService/Services/Progression/ProgressionMetaService.luau"
    r19_cfg_rel = "src/ReplicatedStorage/Shared/ArenaConfigV05.luau"
    r19_arn_rel = "src/ServerScriptService/Services/Arena/ArenaDuelServiceV05.luau"
    r19_hud_rel = "src/StarterPlayer/StarterPlayerScripts/HUD/Part3V05PanelHelper.luau"
    r20a_grd_rel = "src/ServerScriptService/Services/Persistence/MutationGuardV05.luau"
    r20a_rt_rel = "src/ServerScriptService/V05Runtime/V05GameRuntime.luau"
    ps_rel = "src/ServerScriptService/Services/Persistence/ProfileSanitizer.luau"
    studio_test_files = {
        "src/ServerScriptService/Services/StudioTestSuite.luau",
        "src/ServerScriptService/Services/R3StudioVerifySuite.luau",
    }

    sm_text = "\n".join(files.get(sm_rel, []))
    v8_lines = files.get(v8_rel, [])
    v8_text = "\n".join(v8_lines)
    mig_lines = files.get(mig_rel, [])
    mig_text = "\n".join(mig_lines)
    ds_lines = files.get(ds_rel, [])
    ds_text = "\n".join(ds_lines)
    sfr_lines = files.get(sfr_rel, [])
    sfr_text = "\n".join(sfr_lines)
    r4_cfg_text = "\n".join(files.get(r4_cfg_rel, []))
    r4_res_lines = files.get(r4_res_rel, [])
    r4_mrg_lines = files.get(r4_mrg_rel, [])
    r5_cfg_text = "\n".join(files.get(r5_cfg_rel, []))
    r5_eco_lines = files.get(r5_eco_rel, [])
    r6_cfg_text = "\n".join(files.get(r6_cfg_rel, []))
    r6_con_lines = files.get(r6_con_rel, [])
    r7_cfg_text = "\n".join(files.get(r7_cfg_rel, []))
    r7_vil_lines = files.get(r7_vil_rel, [])
    r8_cat_text = "\n".join(files.get(r8_cat_rel, []))
    r8_col_lines = files.get(r8_col_rel, [])
    r9_cfg_text = "\n".join(files.get(r9_cfg_rel, []))
    r9_mod_lines = files.get(r9_mod_rel, [])
    r10_cfg_text = "\n".join(files.get(r10_cfg_rel, []))
    r10_wld_lines = files.get(r10_wld_rel, [])
    r11_cfg_text = "\n".join(files.get(r11_cfg_rel, []))
    r11_ter_lines = files.get(r11_ter_rel, [])
    r12_cfg_text = "\n".join(files.get(r12_cfg_rel, []))
    r12_cmb_lines = files.get(r12_cmb_rel, [])
    r13_cfg_text = "\n".join(files.get(r13_cfg_rel, []))
    r13_def_lines = files.get(r13_def_rel, [])
    r14_cfg_text = "\n".join(files.get(r14_cfg_rel, []))
    r14_kng_lines = files.get(r14_kng_rel, [])
    r15_cfg_text = "\n".join(files.get(r15_cfg_rel, []))
    r15_evt_lines = files.get(r15_evt_rel, [])
    r16_cfg_text = "\n".join(files.get(r16_cfg_rel, []))
    r16_dng_lines = files.get(r16_dng_rel, [])
    r17_cfg_text = "\n".join(files.get(r17_cfg_rel, []))
    r17_mkt_lines = files.get(r17_mkt_rel, [])
    r18_cfg_text = "\n".join(files.get(r18_cfg_rel, []))
    r18_prg_lines = files.get(r18_prg_rel, [])
    r19_cfg_text = "\n".join(files.get(r19_cfg_rel, []))
    r19_arn_lines = files.get(r19_arn_rel, [])
    r20a_grd_lines = files.get(r20a_grd_rel, [])
    r20a_rt_lines = files.get(r20a_rt_rel, [])
    ps_text = "\n".join(files.get(ps_rel, []))

    active_v7 = "SchemaMigrations.SCHEMA_VERSION = 7" in sm_text
    v8_defined = v8_rel in files and "SchemaV8.SCHEMA_VERSION = 8" in v8_text
    mig_defined = mig_rel in files and "SchemaV8Migration.TARGET_SCHEMA_VERSION = 8" in mig_text
    ds_defined = ds_rel in files and "DurableSettlement.TARGET_SCHEMA_VERSION = 8" in ds_text
    sfr_defined = (
        sfr_rel in files
        and "SessionFenceRejoin.TARGET_SCHEMA_VERSION = 8" in sfr_text
        and "SESSION_LOCK_TTL_SECONDS = 180" in sfr_text
        and "REJOIN_RESERVE_TTL_SECONDS = 300" in sfr_text
    )
    r4_defined = (
        r4_cfg_rel in files
        and r4_res_rel in files
        and r4_mrg_rel in files
        and r4_hud_rel in files
        and "PROVISIONAL_UNAPPROVED = true" in r4_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r4_cfg_text
    )
    r5_defined = (
        r5_cfg_rel in files
        and r5_eco_rel in files
        and r5_hud_rel in files
        and "PROVISIONAL_UNAPPROVED = true" in r5_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r5_cfg_text
    )
    r6_defined = (
        r6_cfg_rel in files
        and r6_con_rel in files
        and r6_hud_rel in files
        and "PROVISIONAL_UNAPPROVED = true" in r6_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r6_cfg_text
    )
    r7_defined = (
        r7_cfg_rel in files
        and r7_vil_rel in files
        and r7_hud_rel in files
        and "PROVISIONAL_UNAPPROVED = true" in r7_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r7_cfg_text
    )
    r8_r12_defined = (
        r8_cat_rel in files
        and r8_col_rel in files
        and r8_hud_rel in files
        and r9_cfg_rel in files
        and r9_mod_rel in files
        and r10_cfg_rel in files
        and r10_wld_rel in files
        and r11_cfg_rel in files
        and r11_ter_rel in files
        and r12_cfg_rel in files
        and r12_cmb_rel in files
        and r12_hud_rel in files
        and "PROVISIONAL_UNAPPROVED = true" in r8_cat_text
        and "ENABLED_IN_PRODUCTION = false" in r8_cat_text
        and "PROVISIONAL_UNAPPROVED = true" in r9_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r9_cfg_text
        and "PROVISIONAL_UNAPPROVED = true" in r10_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r10_cfg_text
        and "PROVISIONAL_UNAPPROVED = true" in r11_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r11_cfg_text
        and "PROVISIONAL_UNAPPROVED = true" in r12_cfg_text
        and "ENABLED_IN_PRODUCTION = false" in r12_cfg_text
    )
    r13_r19_defined = (
        all(
            rel in files
            for rel in (
                r13_cfg_rel, r13_def_rel, r14_cfg_rel, r14_kng_rel,
                r15_cfg_rel, r15_evt_rel, r16_cfg_rel, r16_dng_rel,
                r17_cfg_rel, r17_mkt_rel, r18_cfg_rel, r18_prg_rel,
                r19_cfg_rel, r19_arn_rel, r19_hud_rel,
            )
        )
        and all(
            "PROVISIONAL_UNAPPROVED = true" in txt and "ENABLED_IN_PRODUCTION = false" in txt
            for txt in (
                r13_cfg_text, r14_cfg_text, r15_cfg_text, r16_cfg_text,
                r17_cfg_text, r18_cfg_text, r19_cfg_text,
            )
        )
    )
    r20a_defined = r20a_grd_rel in files and r20a_rt_rel in files

    runtime_importers = []
    studio_test_importers = []
    isolated_v8_all = {
        v8_rel, mig_rel, ds_rel, sfr_rel,
        r4_cfg_rel, r4_res_rel, r4_mrg_rel, r4_hud_rel,
        r5_cfg_rel, r5_eco_rel, r5_hud_rel,
        r6_cfg_rel, r6_con_rel, r6_hud_rel,
        r7_cfg_rel, r7_vil_rel, r7_hud_rel,
        r8_cat_rel, r8_col_rel, r8_hud_rel,
        r9_cfg_rel, r9_mod_rel,
        r10_cfg_rel, r10_wld_rel,
        r11_cfg_rel, r11_ter_rel,
        r12_cfg_rel, r12_cmb_rel, r12_hud_rel,
        r13_cfg_rel, r13_def_rel,
        r14_cfg_rel, r14_kng_rel,
        r15_cfg_rel, r15_evt_rel,
        r16_cfg_rel, r16_dng_rel,
        r17_cfg_rel, r17_mkt_rel,
        r18_cfg_rel, r18_prg_rel,
        r19_cfg_rel, r19_arn_rel, r19_hud_rel,
        r20a_grd_rel, r20a_rt_rel,
    }
    v8_tokens = (
        "SchemaV8",
        "SchemaV8Migration",
        "DurableSettlement",
        "SessionFenceRejoin",
        "ProgressionConfigV05",
        "ProgressionResolver",
        "KingdomMergeService",
        "ProgressionV05PanelHelper",
        "EconomyConfigV05",
        "EconomyLedgerService",
        "EconomyV05PanelHelper",
        "ConstructionConfigV05",
        "ConstructionService",
        "ConstructionV05PanelHelper",
        "VillageConfigV05",
        "VillageNpcService",
        "VillageV05PanelHelper",
        "CollectionCatalogV05",
        "CollectionService",
        "CollectionV05PanelHelper",
        "ModifierConfigV05",
        "ModifierServiceV05",
        "WorldConfigV05",
        "DynamicWorldService",
        "TerritoryConfigV05",
        "TerritoryConquestService",
        "CombatConfigV05",
        "ArmyCombatServiceV05",
        "WorldArmyV05PanelHelper",
        "DefenseConfigV05",
        "DefenseRaidService",
        "KingConfigV05",
        "KingServiceV05",
        "WorldEventsConfigV05",
        "WorldEventsService",
        "DungeonConfigV05",
        "DungeonService",
        "MarketWheelConfigV05",
        "MarketWheelBuffService",
        "ProgressionMetaConfigV05",
        "ProgressionMetaService",
        "ArenaConfigV05",
        "ArenaDuelServiceV05",
        "Part3V05PanelHelper",
        "MutationGuardV05",
        "V05GameRuntime",
    )
    for rel, lines in sorted(files.items()):
        if rel in isolated_v8_all:
            continue
        for idx, line in enumerate(lines, 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            if "require(" in s and any(tok in s for tok in v8_tokens):
                if rel in studio_test_files:
                    studio_test_importers.append(f"{rel}:{idx}")
                else:
                    runtime_importers.append(f"{rel}:{idx}")

    datastore_calls = []
    hardcoded_starters = []
    nondeterministic_mig_calls = []
    for rel, lines in ((v8_rel, v8_lines), (mig_rel, mig_lines)):
        for idx, line in enumerate(lines, 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            if any(tok in s for tok in ("DataStoreService", ":UpdateAsync(", ":GetAsync(", ":SetAsync(")):
                datastore_calls.append(f"{rel}:{idx}")
            if any(tok in s for tok in ('"StandardArcher"', '"StandardMage"', '"WoodenSword"', '"LeatherArmor"')):
                if rel == v8_rel:
                    hardcoded_starters.append(f"{rel}:{idx}")
            if rel == mig_rel and any(tok in s for tok in ("os.time(", "GenerateGUID(")):
                nondeterministic_mig_calls.append(f"{rel}:{idx}")

    ds_update_async_count = 0
    ds_forbidden_bindings = []
    for rel, lines in (
        (ds_rel, ds_lines),
        (sfr_rel, sfr_lines),
        (r4_res_rel, r4_res_lines),
        (r4_mrg_rel, r4_mrg_lines),
        (r5_eco_rel, r5_eco_lines),
        (r6_con_rel, r6_con_lines),
        (r7_vil_rel, r7_vil_lines),
        (r8_col_rel, r8_col_lines),
        (r9_mod_rel, r9_mod_lines),
        (r10_wld_rel, r10_wld_lines),
        (r11_ter_rel, r11_ter_lines),
        (r12_cmb_rel, r12_cmb_lines),
        (r13_def_rel, r13_def_lines),
        (r14_kng_rel, r14_kng_lines),
        (r15_evt_rel, r15_evt_lines),
        (r16_dng_rel, r16_dng_lines),
        (r17_mkt_rel, r17_mkt_lines),
        (r18_prg_rel, r18_prg_lines),
        (r19_arn_rel, r19_arn_lines),
        (r20a_grd_rel, r20a_grd_lines),
        (r20a_rt_rel, r20a_rt_lines),
    ):
        for idx, line in enumerate(lines, 1):
            s = line.strip()
            if s.startswith("--"):
                continue
            if rel == ds_rel and ":UpdateAsync(" in s:
                ds_update_async_count += 1
            if any(tok in s for tok in ("DataStoreService", "MarketplaceService", "ProcessReceipt", "require(")):
                ds_forbidden_bindings.append(f"{rel}:{idx}")

    starter_dups_removed = (
        "BASE_STARTER_IDS" not in ps_text
        and "FALLBACK_DEFAULT_VARIANT_IDS" not in ps_text
    )

    isolated = (
        active_v7
        and v8_defined
        and mig_defined
        and ds_defined
        and sfr_defined
        and r4_defined
        and r5_defined
        and r6_defined
        and r7_defined
        and r8_r12_defined
        and r13_r19_defined
        and r20a_defined
        and not runtime_importers
        and not datastore_calls
        and not ds_forbidden_bindings
        and not hardcoded_starters
        and not nondeterministic_mig_calls
        and starter_dups_removed
    )
    return {
        "active_v7": active_v7,
        "v8_defined": v8_defined,
        "mig_defined": mig_defined,
        "ds_defined": ds_defined,
        "sfr_defined": sfr_defined,
        "r4_defined": r4_defined,
        "r5_defined": r5_defined,
        "r6_defined": r6_defined,
        "r7_defined": r7_defined,
        "r8_r12_defined": r8_r12_defined,
        "r13_r19_defined": r13_r19_defined,
        "r20a_defined": r20a_defined,
        "ds_update_async_count": ds_update_async_count,
        "ds_forbidden_bindings": ds_forbidden_bindings,
        "runtime_importers": runtime_importers,
        "studio_test_importers": studio_test_importers,
        "datastore_calls": datastore_calls,
        "hardcoded_starters": hardcoded_starters,
        "nondeterministic_mig_calls": nondeterministic_mig_calls,
        "starter_dups_removed": starter_dups_removed,
        "isolated": isolated,
    }


def build_snapshot(skip_rojo: bool = False) -> dict:
    files = collect_files()
    rojo = {"exit_code": 0, "skipped": True} if skip_rojo else run_rojo_build()
    remotes = extract_remotes(files)
    return {
        "rojo": rojo,
        "requires": check_requires_and_cycles(files),
        "duplicate_functions": check_duplicate_functions(files),
        "safety_flags": check_safety_flags(files),
        "remotes": remotes,
        "bootstrap_wiring": extract_bootstrap_wiring(files),
        "tests": extract_test_inventory(files),
        "combat": extract_combat_audit(files),
        "hud": extract_hud_audit(files, remotes["created"]),
        "persistence": extract_persistence_audit(files),
        "schema_v8_isolation": extract_schema_v8_isolation(files),
        "line_counts": {k: len(v) for k, v in files.items()},
    }


def compare_snapshots(before: dict, after: dict) -> list[str]:
    diffs = []
    if before["remotes"]["created"] != after["remotes"]["created"]:
        diffs.append(
            f"Remotes created mismatch: before={len(before['remotes']['created'])} after={len(after['remotes']['created'])}"
        )
    if before["remotes"]["handlers"] != after["remotes"]["handlers"]:
        b_h, a_h = before["remotes"]["handlers"], after["remotes"]["handlers"]
        for k in sorted(set(b_h) | set(a_h)):
            if b_h.get(k) != a_h.get(k):
                diffs.append(f"Handler diff [{k}]: before={b_h.get(k)} vs after={a_h.get(k)}")
    if before["bootstrap_wiring"]["init_order"] != after["bootstrap_wiring"]["init_order"]:
        diffs.append(
            f"Init order diff: {before['bootstrap_wiring']['init_order']} vs {after['bootstrap_wiring']['init_order']}"
        )
    if before["bootstrap_wiring"]["start_order"] != after["bootstrap_wiring"]["start_order"]:
        diffs.append(
            f"Start order diff: {before['bootstrap_wiring']['start_order']} vs {after['bootstrap_wiring']['start_order']}"
        )
    if before["bootstrap_wiring"]["callbacks"] != after["bootstrap_wiring"]["callbacks"]:
        diffs.append(
            f"Callbacks diff:\n  before={before['bootstrap_wiring']['callbacks']}\n  after={after['bootstrap_wiring']['callbacks']}"
        )
    if before["bootstrap_wiring"]["server_loops"] != after["bootstrap_wiring"]["server_loops"]:
        diffs.append(
            f"Server loops diff:\n  before={before['bootstrap_wiring']['server_loops']}\n  after={after['bootstrap_wiring']['server_loops']}"
        )
    if before["tests"]["all_actions_sorted"] != after["tests"]["all_actions_sorted"]:
        diffs.append("Studio test action set changed!")
    if before["tests"]["legacy_test_ids"] != after["tests"]["legacy_test_ids"]:
        diffs.append("Legacy test IDs changed!")
    if before["tests"]["legacy_out_fields"] != after["tests"]["legacy_out_fields"]:
        diffs.append("Legacy test assertion output fields changed!")
    if "combat" in before and "combat" in after:
        bc, ac = before["combat"], after["combat"]
        if bc["public_api"] != ac["public_api"]:
            b_api, a_api = bc["public_api"], ac["public_api"]
            for k in sorted(set(b_api) | set(a_api)):
                if b_api.get(k) != a_api.get(k):
                    diffs.append(f"CombatService API diff [{k}]: before={b_api.get(k)} vs after={a_api.get(k)}")
        if bc["external_calls"] != ac["external_calls"]:
            diffs.append("CombatService external call surface changed!")
        if ac["unresolved_calls"]:
            diffs.append(f"CombatService unresolved external calls: {ac['unresolved_calls']}")
        if bc["heartbeat_count"] != ac["heartbeat_count"]:
            diffs.append(f"Combat Heartbeat count diff: before={bc['heartbeat_count']} vs after={ac['heartbeat_count']}")
        if ac["reverse_requires"]:
            diffs.append(f"Combat submodule reverse requires CombatService: {ac['reverse_requires']}")
        if ac["submodule_mutable_state"]:
            diffs.append(f"Combat submodule duplicated mutable state: {ac['submodule_mutable_state']}")
        if bc["constants_present"] != ac["constants_present"]:
            diffs.append(f"Combat constants diff: before={bc['constants_present']} vs after={ac['constants_present']}")
    if "hud" in before and "hud" in after:
        bh, ah = before["hud"], after["hud"]
        if bh["remotes_referenced"] != ah["remotes_referenced"]:
            diffs.append(
                f"HUD remotes_referenced diff: missing={sorted(set(bh['remotes_referenced']) - set(ah['remotes_referenced']))}, "
                f"added={sorted(set(ah['remotes_referenced']) - set(bh['remotes_referenced']))}"
            )
        if ah["unresolved_remotes"]:
            diffs.append(f"HUD unresolved remotes: {ah['unresolved_remotes']}")
        if bh["on_client_event_count"] != ah["on_client_event_count"]:
            diffs.append(
                f"HUD OnClientEvent count diff: before={bh['on_client_event_count']} vs after={ah['on_client_event_count']}"
            )
        if ah["on_client_event_in_submodules"]:
            diffs.append(f"HUD submodule OnClientEvent listeners: {ah['on_client_event_in_submodules']}")
        if ah["render_or_heartbeat_loops"]:
            diffs.append(f"HUD unexpected RenderStepped/Heartbeat loops: {ah['render_or_heartbeat_loops']}")
        if bh["named_gui_elements"] != ah["named_gui_elements"]:
            diffs.append(
                f"HUD named_gui_elements diff: missing={sorted(set(bh['named_gui_elements']) - set(ah['named_gui_elements']))}, "
                f"added={sorted(set(ah['named_gui_elements']) - set(bh['named_gui_elements']))}"
            )
        if bh["bindable_events"] != ah["bindable_events"]:
            diffs.append(f"HUD bindable_events diff: before={bh['bindable_events']} vs after={ah['bindable_events']}")
        if bh["external_widgets"] != ah["external_widgets"]:
            diffs.append(f"HUD external_widgets diff: before={bh['external_widgets']} vs after={ah['external_widgets']}")
        if ah["reverse_requires"]:
            diffs.append(f"HUD submodule reverse requires HUDController: {ah['reverse_requires']}")
        if ah["submodule_state_dups"]:
            diffs.append(f"HUD submodule duplicated state: {ah['submodule_state_dups']}")
    if "persistence" in before and "persistence" in after:
        bp, ap = before["persistence"], after["persistence"]
        if bp["public_api"] != ap["public_api"]:
            b_api, a_api = bp["public_api"], ap["public_api"]
            for k in sorted(set(b_api) | set(a_api)):
                if b_api.get(k) != a_api.get(k):
                    diffs.append(f"PlayerStateService API diff [{k}]: before={b_api.get(k)} vs after={a_api.get(k)}")
        if bp["external_calls"] != ap["external_calls"]:
            diffs.append("PlayerStateService external call surface changed!")
        if ap["unresolved_calls"]:
            diffs.append(f"PlayerStateService unresolved calls: {ap['unresolved_calls']}")
        if bp["update_async_count"] != ap["update_async_count"]:
            diffs.append(f"UpdateAsync call site count diff: before={bp['update_async_count']} vs after={ap['update_async_count']}")
        if bp["fault_ids"] != ap["fault_ids"]:
            diffs.append(f"Fault injection IDs diff: before={bp['fault_ids']} vs after={ap['fault_ids']}")
        if ap["reverse_requires"]:
            diffs.append(f"Persistence submodule reverse requires PlayerStateService: {ap['reverse_requires']}")
        if ap["submodule_mutable_state"]:
            diffs.append(f"Persistence submodule duplicated state: {ap['submodule_mutable_state']}")
        if ap["unexpected_loops"]:
            diffs.append(f"Persistence unexpected loops: {ap['unexpected_loops']}")
        if bp["invariants"] != ap["invariants"]:
            diffs.append(f"Persistence invariants diff: before={bp['invariants']} vs after={ap['invariants']}")
    return diffs


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--save", help="Save JSON snapshot to path")
    ap.add_argument("--compare", help="Compare current state against saved baseline JSON")
    ap.add_argument("--skip-rojo", action="store_true")
    args = ap.parse_args()

    snap = build_snapshot(skip_rojo=args.skip_rojo)
    if args.save:
        Path(args.save).write_text(json.dumps(snap, indent=2), encoding="utf-8")

    ok = True
    print(f"Rojo build exit={snap['rojo']['exit_code']}")
    if snap["rojo"]["exit_code"] != 0:
        print("  ROJO STDERR:", snap["rojo"].get("stderr"))
        ok = False

    print(
        f"Luau files={snap['requires']['file_count']}, require edges={snap['requires']['edge_count']}, cycles={len(snap['requires']['cycles'])}"
    )
    if snap["requires"]["cycles"]:
        print("  CYCLES:", snap["requires"]["cycles"])
        ok = False

    print(f"Duplicate functions={len(snap['duplicate_functions'])}")
    if snap["duplicate_functions"]:
        print("  DUPLICATES:", snap["duplicate_functions"])
        ok = False

    print(f"Safety flags all_false={snap['safety_flags']['all_false']} ({len(snap['safety_flags']['flags'])}/9)")
    if not snap["safety_flags"]["all_false"]:
        print("  FLAGS:", snap["safety_flags"]["flags"])
        ok = False

    print(
        f"Remotes created={len(snap['remotes']['created'])}, handlers={len(snap['remotes']['handlers'])}"
    )
    print(
        f"Init order ({len(snap['bootstrap_wiring']['init_order'])}): {snap['bootstrap_wiring']['init_order']}"
    )
    print(
        f"Start order ({len(snap['bootstrap_wiring']['start_order'])}): {snap['bootstrap_wiring']['start_order']}"
    )
    print(
        f"Callbacks ({len(snap['bootstrap_wiring']['callbacks'])}), Server loops ({len(snap['bootstrap_wiring']['server_loops'])})"
    )
    print(
        f"Test actions={snap['tests']['total_actions']}, legacy_test_ids={len(snap['tests']['legacy_test_ids'])}, "
        f"legacy_out_fields={len(snap['tests']['legacy_out_fields'])}, studio_only_guarded={snap['tests']['studio_only_guarded']}"
    )
    if not snap["tests"]["studio_only_guarded"]:
        ok = False

    c = snap["combat"]
    print(
        f"CombatService API={c['public_api_count']}, unresolved_calls={len(c['unresolved_calls'])}, "
        f"heartbeats={c['heartbeat_count']}, reverse_reqs={len(c['reverse_requires'])}, "
        f"submod_state_dups={len(c['submodule_mutable_state'])}, constants_ok={all(c['constants_present'].values())}"
    )
    if (
        c["unresolved_calls"]
        or c["heartbeat_count"] != 1
        or c["reverse_requires"]
        or c["submodule_mutable_state"]
        or not all(c["constants_present"].values())
    ):
        ok = False

    h = snap["hud"]
    print(
        f"HUD remotes={len(h['remotes_referenced'])}, unresolved={len(h['unresolved_remotes'])}, "
        f"on_client_events={h['on_client_event_count']}, loops={len(h['render_or_heartbeat_loops'])}, "
        f"named_gui={len(h['named_gui_elements'])}, activated={h['activated_count']}, "
        f"bindables={len(h['bindable_events'])}, reverse_reqs={len(h['reverse_requires'])}, "
        f"submod_state_dups={len(h['submodule_state_dups'])}"
    )
    if (
        h["unresolved_remotes"]
        or h["on_client_event_count"] != 4
        or h["on_client_event_in_submodules"]
        or h["render_or_heartbeat_loops"]
        or h["reverse_requires"]
        or h["submodule_state_dups"]
        or not all(h["external_widgets"].values())
    ):
        ok = False

    p = snap["persistence"]
    print(
        f"PlayerStateService API={p['public_api_count']}, unresolved_calls={len(p['unresolved_calls'])}, "
        f"update_async={p['update_async_count']}, faults={len(p['fault_ids'])}, "
        f"reverse_reqs={len(p['reverse_requires'])}, submod_state_dups={len(p['submodule_mutable_state'])}, "
        f"loops={len(p['unexpected_loops'])}, invariants_ok={all(p['invariants'].values())}"
    )
    if (
        p["unresolved_calls"]
        or p["update_async_count"] != 5
        or p["reverse_requires"]
        or p["submodule_mutable_state"]
        or p["unexpected_loops"]
        or not all(p["invariants"].values())
    ):
        ok = False

    v8i = snap["schema_v8_isolation"]
    print(
        f"Schema v8 isolation: active_v7={v8i['active_v7']}, v8_defined={v8i['v8_defined']}, "
        f"mig_defined={v8i['mig_defined']}, ds_defined={v8i['ds_defined']}, sfr_defined={v8i['sfr_defined']}, "
        f"r8_r12_defined={v8i['r8_r12_defined']}, r13_r19_defined={v8i['r13_r19_defined']}, r20a_defined={v8i['r20a_defined']}, "
        f"ds_update_async={v8i['ds_update_async_count']}, ds_forbidden={len(v8i['ds_forbidden_bindings'])}, "
        f"runtime_importers={len(v8i['runtime_importers'])}, studio_test_importers={len(v8i['studio_test_importers'])}, "
        f"datastore_calls={len(v8i['datastore_calls'])}, hardcoded_starters={len(v8i['hardcoded_starters'])}, "
        f"nondet_mig={len(v8i['nondeterministic_mig_calls'])}, starter_dups_removed={v8i['starter_dups_removed']}, "
        f"isolated={v8i['isolated']}"
    )
    if not v8i["isolated"]:
        ok = False

    if args.compare:
        before = json.loads(Path(args.compare).read_text(encoding="utf-8"))
        diffs = compare_snapshots(before, snap)
        print(f"Baseline comparison diffs={len(diffs)}")
        for d in diffs:
            print("  [DIFF]", d)
        if diffs:
            ok = False

    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
