"""生成 manifest.json：扫描本地模型目录与 core 引擎源码，算每个文件 sha256 + size，按 category 输出。

用法:
    python gen_manifest.py \
        --models-dir "$HOME/Library/Application Support/Aekou/models" \
        --base-url   "https://cdn.aekou.site" \
        --env-info   build/env/macos-arm64/env-info.json \
        --output     manifest.json

同时兼容两种安装方式：
  1. 在线安装：客户端拉取 https://cdn.aekou.site/manifest.json，按每个文件的 url 字段（或 base_url + path）
     执行 HTTP(S) 断点续传下载 + SHA-256 校验 + 解压；
  2. 本地离线包兜底：用户在无网环境选择本机 manifest.json，客户端按相对 path 从同级目录复制校验。
"""

import argparse
import hashlib
import json
import os
import sys
from datetime import datetime, timezone


WHITELIST = [
    # ── Convert：DiT + 组件模型 + Whisper tokenizer 全套 ───────────────────────
    ("seed-vc/DiT_seed_v2_uvit_whisper_base_f0_44k_bigvgan_pruned_ft_ema_v2.pth", "convert", False),
    ("seed-vc/config_dit_mel_seed_uvit_whisper_base_f0_44k.yml",                  "convert", False),
    ("campplus/campplus_cn_common.bin",                                            "convert", False),
    ("rmvpe/rmvpe.pt",                                                             "convert", False),
    ("bigvgan/bigvgan_generator.pt",                                               "convert", False),
    ("bigvgan/config.json",                                                        "convert", False),
    ("whisper-small/model.safetensors",                                            "convert", False),
    ("whisper-small/config.json",                                                  "convert", False),
    ("whisper-small/generation_config.json",                                       "convert", False),
    ("whisper-small/preprocessor_config.json",                                     "convert", False),
    ("whisper-small/normalizer.json",                                              "convert", False),
    ("whisper-small/tokenizer.json",                                               "convert", False),
    ("whisper-small/tokenizer_config.json",                                        "convert", False),
    ("whisper-small/vocab.json",                                                   "convert", False),
    ("whisper-small/merges.txt",                                                   "convert", False),
    ("whisper-small/special_tokens_map.json",                                      "convert", False),
    ("whisper-small/added_tokens.json",                                            "convert", False),

    # ── Separate：UVR-MDX-NET 默认 + 2 个 postprocess + audio-separator 元数据 ─
    ("uvr5_models/UVR-MDX-NET-Inst_HQ_3.onnx",                                     "separate", False),
    ("uvr5_models/UVR-DeNoise.pth",                                                "separate", False),
    ("uvr5_models/UVR-De-Echo-Aggressive.pth",                                     "separate", False),
    ("uvr5_models/mdx_model_data.json",                                            "separate", False),
    ("uvr5_models/vr_model_data.json",                                             "separate", False),
    ("uvr5_models/download_checks.json",                                           "separate", False),

    # ── Separate-alt：BS-Roformer + Demucs（可选高质量分离模型） ────────────────
    ("uvr5_models/model_bs_roformer_ep_368_sdr_12.9628.ckpt",                     "separate-alt", True),
    ("uvr5_models/model_bs_roformer_ep_368_sdr_12.9628.yaml",                     "separate-alt", True),
    ("uvr5_models/htdemucs_ft.yaml",                                              "separate-alt", True),
    ("uvr5_models/04573f0d-f3cf25b2.th",                                          "separate-alt", True),
    ("uvr5_models/92cfc3b6-ef3bcb9c.th",                                          "separate-alt", True),
    ("uvr5_models/d12395a8-e57c48e6.th",                                          "separate-alt", True),
    ("uvr5_models/f7e0c4bc-ba3fe64a.th",                                          "separate-alt", True),
]

ENGINE_FILES = [
    "embedded_engine.py",
    "endpoints.py",
    "inference.py",
]
ENGINE_DIRS = ["modules", "configs"]
ENGINE_EXCLUDE_SUFFIXES = (".pyc", ".pyo", ".DS_Store")


def collect_engine_files(core_dir):
    rel_paths = []
    for name in ENGINE_FILES:
        if os.path.isfile(os.path.join(core_dir, name)):
            rel_paths.append(name)
        else:
            print(f"  [WARN] engine file missing: {name}", file=sys.stderr)
    for d in ENGINE_DIRS:
        for root, dirs, names in os.walk(os.path.join(core_dir, d)):
            dirs[:] = [x for x in dirs if x != "__pycache__"]
            for n in names:
                if n.endswith(ENGINE_EXCLUDE_SUFFIXES):
                    continue
                full = os.path.join(root, n)
                rel_paths.append(os.path.relpath(full, core_dir))
    return sorted(rel_paths)


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def assert_model_integrity(path, digest):
    from verify_models import check_binary_integrity

    ok, reason = check_binary_integrity(path, digest)
    if not ok:
        print(f"[ERROR] corrupt model file refused: {path} ({reason})", file=sys.stderr)
        sys.exit(3)


def main():
    parser = argparse.ArgumentParser(description="Generate Aekou engine manifest")
    parser.add_argument(
        "--models-dir",
        default=os.path.expanduser("~/Library/Application Support/Aekou/models"),
        help="本地模型目录",
    )
    parser.add_argument(
        "--base-url",
        default="https://cdn.aekou.site",
        help="资源 URL 根（每个文件 url = base-url + path）",
    )
    parser.add_argument("--output", default="manifest.json", help="输出文件路径")
    parser.add_argument(
        "--core-dir",
        default=os.path.dirname(os.path.abspath(__file__)),
        help="engine 源码目录（默认本脚本所在目录）",
    )
    parser.add_argument(
        "--env-info",
        action="append",
        default=[],
        help="build-env 产出的 env-info.json，可多次传入（每平台一个）",
    )
    parser.add_argument(
        "--reuse-models",
        metavar="MANIFEST",
        default=None,
        help="从现有 manifest 复用模型类目条目（engine/env 除外）",
    )
    parser.add_argument(
        "--reuse-env",
        metavar="MANIFEST",
        default=None,
        help="未传 --env-info 时从现有 manifest 复用 env 条目",
    )
    args = parser.parse_args()
    base_url = args.base_url.rstrip("/")

    files = []
    total_size = 0

    if args.reuse_models:
        with open(args.reuse_models) as f:
            prev = json.load(f)
        reused = [e for e in prev["files"] if e.get("category") not in ("engine", "env")]
        for e in reused:
            entry = dict(e)
            entry["url"] = f"{base_url}/{entry['path']}"
            files.append(entry)
            total_size += entry["size"]
        print(f"Reused {len(reused)} model entries from {args.reuse_models}", file=sys.stderr)
    else:
        if not os.path.isdir(args.models_dir):
            print(f"[ERROR] models dir not found: {args.models_dir}", file=sys.stderr)
            sys.exit(2)

        print(f"Scanning {args.models_dir} ...", file=sys.stderr)
        for rel_path, category, optional in WHITELIST:
            local = os.path.join(args.models_dir, rel_path)
            if not os.path.isfile(local):
                print(f"  [WARN] missing: {rel_path}", file=sys.stderr)
                continue
            size = os.path.getsize(local)
            if size == 0:
                print(f"  [WARN] empty: {rel_path}", file=sys.stderr)
                continue
            digest = sha256_of(local)
            assert_model_integrity(local, digest)
            files.append({
                "path": rel_path,
                "url": f"{base_url}/{rel_path}",
                "size": size,
                "sha256": digest,
                "category": category,
                "optional": optional,
            })
            total_size += size
            print(f"  [{category:13s}] {size/1e6:>8.2f} MB  {rel_path}", file=sys.stderr)

    print(f"Scanning engine sources in {args.core_dir} ...", file=sys.stderr)
    for rel_path in collect_engine_files(args.core_dir):
        local = os.path.join(args.core_dir, rel_path)
        size = os.path.getsize(local)
        if size == 0:
            continue
        files.append({
            "path": f"engine/{rel_path}",
            "url": f"{base_url}/engine/{rel_path}",
            "size": size,
            "sha256": sha256_of(local),
            "category": "engine",
            "optional": False,
            "install_root": "aekou",
        })
        total_size += size

    if args.env_info:
        for info_path in args.env_info:
            with open(info_path) as f:
                entry = json.load(f)
            for key in ("path", "size", "sha256", "platform"):
                if key not in entry:
                    print(f"[ERROR] env-info missing '{key}': {info_path}", file=sys.stderr)
                    sys.exit(2)
            entry.setdefault("category", "env")
            entry.setdefault("optional", False)
            entry.setdefault("install_root", "aekou")
            entry.setdefault("extract", True)
            entry["url"] = f"{base_url}/{entry['path']}"
            files.append(entry)
            total_size += entry["size"]
    elif args.reuse_env:
        with open(args.reuse_env) as f:
            prev = json.load(f)
        for e in prev["files"]:
            if e.get("category") == "env":
                entry = dict(e)
                entry["url"] = f"{base_url}/{entry['path']}"
                files.append(entry)
                total_size += entry["size"]

    manifest = {
        "schema_version": "2.0",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z"),
        "files": files,
    }

    with open(args.output, "w") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)
        f.write("\n")

    print(f"\nWrote {args.output}: {len(files)} files ({total_size/1e9:.2f} GB)", file=sys.stderr)


if __name__ == "__main__":
    main()
