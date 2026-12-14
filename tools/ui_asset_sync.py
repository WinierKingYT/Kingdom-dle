#!/usr/bin/env python3
"""
tools/ui_asset_sync.py
R21.3 Roblox Studio UI Asset Preflight Verifier, Bulk Import Stager, and ID Binder.

Subcommands:
  verify             Validate all 86 production PNGs, SHA-256, RGBA alpha, dimensions,
                     9-Slice bounds, AssetRegistry parity, and lifecycle states.
  stage-bulk-import  Prepare clean gitignored flat folder assets/ui/.bulk_import_stage/
                     containing ONLY the 86 verified production PNGs (excludes source/,
                     screens/, preview_sheet.jpg) + uploaded_ids_template.json.
  apply-ids <file>   Validate & bind real rbxassetid://<id> mappings into manifest.json
                     and regenerate v05_test_src/Client/CrownwoodUI/UploadedAssetIds.luau.
  status             Print lifecycle breakdown across all 6 states.

Zero fabricated IDs, zero unofficial APIs, zero credentials saved in Git.
"""

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = ROOT / "assets" / "ui" / "manifest.json"
REGISTRY_PATH = ROOT / "v05_test_src" / "Client" / "CrownwoodUI" / "AssetRegistry.luau"
UPLOADED_IDS_LUAU = ROOT / "v05_test_src" / "Client" / "CrownwoodUI" / "UploadedAssetIds.luau"
STAGE_DIR = ROOT / "assets" / "ui" / ".bulk_import_stage"

RBX_ID_RE = re.compile(r"^rbxassetid://([1-9][0-9]*)$")
EXCLUDED_PREFIXES = ("assets/ui/source/", "assets/ui/screens/")


def load_manifest() -> dict:
    return json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))


def save_manifest(data: dict) -> None:
    MANIFEST_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")


def parse_registry_keys() -> set[str]:
    text = REGISTRY_PATH.read_text(encoding="utf-8")
    return set(re.findall(r'^\t([a-z0-9_]+)\s*=\s*entry\("([a-z0-9_]+)"', text, flags=re.MULTILINE) and
               [m.group(1) for m in re.finditer(r'^\t([a-z0-9_]+)\s*=\s*entry\("', text, flags=re.MULTILINE)])


def classify_state(entry: dict, disk_sha: str | None) -> str:
    rbx_id = entry.get("robloxAssetId", "")
    up_status = entry.get("uploadStatus", "")
    up_sha = entry.get("uploadedSha256", "")

    if up_status == "UploadFailed" or entry.get("uploadError"):
        return "UploadFailed"
    if rbx_id != "" and not RBX_ID_RE.match(str(rbx_id)):
        return "InvalidMapping"
    if rbx_id == "":
        return "NotUploaded"
    if up_status == "PendingModeration":
        return "PendingModeration"
    if disk_sha is None or (up_sha != "" and disk_sha != up_sha):
        return "LocalFileChanged"
    return "UploadedUnchanged"


def cmd_verify(_args) -> int:
    m = load_manifest()
    assets = m.get("assets", [])
    reg_keys = parse_registry_keys()
    errors: list[str] = []
    seen_keys: set[str] = set()
    seen_rbx_ids: dict[str, str] = {}
    counts: dict[str, int] = {
        "NotUploaded": 0,
        "UploadedUnchanged": 0,
        "LocalFileChanged": 0,
        "UploadFailed": 0,
        "PendingModeration": 0,
        "InvalidMapping": 0,
    }

    for item in assets:
        aid = item.get("assetId", "")
        rel = item.get("sourcePath", "")
        if not aid or aid in seen_keys:
            errors.append(f"DuplicateOrEmptyAssetId: {aid}")
            continue
        seen_keys.add(aid)

        if rel.startswith(EXCLUDED_PREFIXES) or rel.endswith("preview_sheet.jpg"):
            errors.append(f"NonProductionAssetInManifest: {aid} -> {rel}")
            continue

        p = ROOT / rel
        if not p.is_file():
            errors.append(f"MissingFile: {aid} -> {rel}")
            continue
        if p.stem != aid:
            errors.append(f"FilenameMismatch: {aid} != {p.stem}")

        raw = p.read_bytes()
        disk_sha = hashlib.sha256(raw).hexdigest()
        if disk_sha != item.get("sha256"):
            errors.append(f"ManifestShaMismatch: {aid} disk={disk_sha[:12]} manifest={str(item.get('sha256'))[:12]}")
        if len(raw) != item.get("bytes"):
            errors.append(f"ManifestBytesMismatch: {aid} disk={len(raw)} manifest={item.get('bytes')}")

        try:
            with Image.open(p) as im:
                im.load()
                if im.format != "PNG":
                    errors.append(f"NotPNG: {aid} format={im.format}")
                if im.mode != "RGBA":
                    errors.append(f"NotRGBA: {aid} mode={im.mode}")
                if im.size != (item.get("width"), item.get("height")):
                    errors.append(f"DimMismatch: {aid} disk={im.size} manifest={(item.get('width'), item.get('height'))}")
                # Ensure image has non-empty alpha channel (real transparency)
                alpha_min, alpha_max = im.getchannel("A").getextrema()
                if alpha_max == 0:
                    errors.append(f"CompletelyTransparent: {aid}")
                if alpha_min == 255 and not item.get("isNineSlice"):
                    errors.append(f"OpaqueIconNoTransparency: {aid}")
        except Exception as exc:
            errors.append(f"CorruptPNG: {aid} ({exc})")

        if item.get("isNineSlice"):
            sc = item.get("sliceCenter")
            w, h = item.get("width", 0), item.get("height", 0)
            if not (isinstance(sc, list) and len(sc) == 4 and 0 < sc[0] < sc[2] < w and 0 < sc[1] < sc[3] < h):
                errors.append(f"InvalidNineSlice: {aid} sliceCenter={sc} size=({w},{h})")

        rbx_id = item.get("robloxAssetId", "")
        if rbx_id:
            if not RBX_ID_RE.match(str(rbx_id)):
                errors.append(f"InvalidRobloxId: {aid} -> {rbx_id}")
            elif rbx_id in seen_rbx_ids:
                errors.append(f"DuplicateRobloxId: {rbx_id} used by {seen_rbx_ids[rbx_id]} and {aid}")
            else:
                seen_rbx_ids[rbx_id] = aid

        state = classify_state(item, disk_sha)
        counts[state] = counts.get(state, 0) + 1

    missing_in_reg = sorted(seen_keys - reg_keys)
    extra_in_reg = sorted(reg_keys - seen_keys)
    if missing_in_reg:
        errors.append(f"MissingInAssetRegistry: {missing_in_reg}")
    if extra_in_reg:
        errors.append(f"ExtraInAssetRegistry: {extra_in_reg}")

    print(f"UI_ASSET_PREFLIGHT: total={len(assets)} errors={len(errors)} states={json.dumps(counts)}")
    for e in errors:
        print("  ERROR:", e)
    return 0 if not errors else 1


def cmd_stage_bulk_import(_args) -> int:
    rc = cmd_verify(_args)
    if rc != 0:
        print("Aborted stage-bulk-import: preflight verification failed.", file=sys.stderr)
        return rc

    m = load_manifest()
    if STAGE_DIR.exists():
        shutil.rmtree(STAGE_DIR)
    STAGE_DIR.mkdir(parents=True, exist_ok=True)

    template_ids: dict[str, str] = {}
    lines: list[str] = []
    staged = 0
    for item in m["assets"]:
        aid = item["assetId"]
        src = ROOT / item["sourcePath"]
        disk_sha = hashlib.sha256(src.read_bytes()).hexdigest()
        state = classify_state(item, disk_sha)
        # Skip already-uploaded unchanged assets to prevent redundant re-uploads!
        if state == "UploadedUnchanged":
            template_ids[aid] = item["robloxAssetId"]
            continue
        dst = STAGE_DIR / f"{aid}.png"
        shutil.copy2(src, dst)
        template_ids[aid] = item.get("robloxAssetId", "")
        lines.append(f"{aid}.png\t{item['category']}\t{item['width']}x{item['height']}\t{item['sha256'][:12]}")
        staged += 1

    (STAGE_DIR / "uploaded_ids_template.json").write_text(
        json.dumps(template_ids, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    (STAGE_DIR / "bulk_import_manifest.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"BULK_IMPORT_STAGED: count={staged} dir={STAGE_DIR.relative_to(ROOT)}")
    return 0


def generate_uploaded_ids_luau(manifest_data: dict) -> None:
    lines = [
        "--!strict",
        "-- UploadedAssetIds.luau",
        "-- Auto-generated by tools/ui_asset_sync.py apply-ids (DO NOT insert fake IDs manually).",
        "-- Empty table while status is AssetUploadPending; real rbxassetid://<id> entries appear after upload.",
        "",
        "local UploadedAssetIds: { [string]: string } = {",
    ]
    for item in sorted(manifest_data.get("assets", []), key=lambda x: x["assetId"]):
        rbx_id = item.get("robloxAssetId", "")
        if rbx_id and RBX_ID_RE.match(str(rbx_id)) and item.get("uploadStatus") in ("UploadedToRoblox", "PendingModeration"):
            lines.append(f'\t{item["assetId"]} = "{rbx_id}",')
    lines.append("}")
    lines.append("")
    lines.append("return UploadedAssetIds")
    UPLOADED_IDS_LUAU.write_text("\n".join(lines) + "\n", encoding="utf-8")


def cmd_apply_ids(args) -> int:
    id_file = Path(args.id_map)
    raw_map = json.loads(id_file.read_text(encoding="utf-8"))
    if not isinstance(raw_map, dict):
        print("ERROR: id_map JSON must be an object mapping assetId -> rbxassetid://<digits>", file=sys.stderr)
        return 1

    m = load_manifest()
    by_id = {a["assetId"]: a for a in m["assets"]}
    used_rbx: dict[str, str] = {
        a["robloxAssetId"]: a["assetId"]
        for a in m["assets"]
        if a.get("robloxAssetId") and RBX_ID_RE.match(str(a["robloxAssetId"]))
    }

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    applied = 0
    skipped_empty = 0
    rejected: list[str] = []

    for aid, rbx_id in raw_map.items():
        if aid not in by_id:
            rejected.append(f"UnknownAssetKey: {aid}")
            continue
        if rbx_id is None or str(rbx_id).strip() == "":
            skipped_empty += 1
            continue
        rbx_str = str(rbx_id).strip()
        if not RBX_ID_RE.match(rbx_str):
            by_id[aid]["uploadError"] = f"InvalidRobloxId:{rbx_str}"
            by_id[aid]["lastVerificationStatus"] = "InvalidMapping"
            rejected.append(f"InvalidId: {aid} -> {rbx_str}")
            continue
        if rbx_str in used_rbx and used_rbx[rbx_str] != aid:
            by_id[aid]["uploadError"] = f"DuplicateRobloxId:{rbx_str}:ownedBy:{used_rbx[rbx_str]}"
            by_id[aid]["lastVerificationStatus"] = "InvalidMapping"
            rejected.append(f"DuplicateId: {aid} -> {rbx_str} (already mapped to {used_rbx[rbx_str]})")
            continue

        entry = by_id[aid]
        disk_sha = hashlib.sha256((ROOT / entry["sourcePath"]).read_bytes()).hexdigest()
        entry["robloxAssetId"] = rbx_str
        entry["uploadedSha256"] = disk_sha
        entry["uploadStatus"] = args.status
        entry["ownership"] = args.owner
        entry["lastVerificationStatus"] = "BoundAndVerifiedOffline"
        entry["lastVerifiedAt"] = now_iso
        entry["uploadError"] = None
        used_rbx[rbx_str] = aid
        applied += 1

    uploaded_count = sum(1 for a in m["assets"] if a.get("robloxAssetId") and RBX_ID_RE.match(str(a["robloxAssetId"])))
    m["uploadedCount"] = uploaded_count
    m["integrationState"] = "Uploaded" if uploaded_count == len(m["assets"]) else "AssetUploadPending"
    save_manifest(m)
    generate_uploaded_ids_luau(m)

    print(f"APPLY_IDS_RESULT: applied={applied} skipped_empty={skipped_empty} rejected={len(rejected)} total_uploaded={uploaded_count}/{len(m['assets'])}")
    for r in rejected:
        print("  REJECTED:", r)
    return 0 if not rejected else 2


def cmd_status(_args) -> int:
    m = load_manifest()
    counts: dict[str, int] = {
        "NotUploaded": 0,
        "UploadedUnchanged": 0,
        "LocalFileChanged": 0,
        "UploadFailed": 0,
        "PendingModeration": 0,
        "InvalidMapping": 0,
    }
    for item in m["assets"]:
        p = ROOT / item["sourcePath"]
        disk_sha = hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else None
        st = classify_state(item, disk_sha)
        counts[st] = counts.get(st, 0) + 1
    print(f"INTEGRATION_STATE: {m.get('integrationState', 'AssetUploadPending')} | total={len(m['assets'])} | states={json.dumps(counts)}")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("verify")
    sub.add_parser("stage-bulk-import")
    sub.add_parser("status")
    p_apply = sub.add_parser("apply-ids")
    p_apply.add_argument("id_map", help="Path to JSON file mapping assetId -> rbxassetid://<digits>")
    p_apply.add_argument("--owner", default="CreatorApproved", help="Asset ownership tag (userId/groupId)")
    p_apply.add_argument("--status", default="UploadedToRoblox", choices=["UploadedToRoblox", "PendingModeration"])
    args = ap.parse_args()
    if args.cmd == "verify":
        return cmd_verify(args)
    if args.cmd == "stage-bulk-import":
        return cmd_stage_bulk_import(args)
    if args.cmd == "apply-ids":
        return cmd_apply_ids(args)
    if args.cmd == "status":
        return cmd_status(args)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
