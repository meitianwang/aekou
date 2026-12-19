"""一键发布：把 manifest.json 声明的全部产物推到 R2，并发布 manifest 自身。

取代 migrate_to_r2.py 的日常发布职责（该脚本保留作历史迁移记录）。
schema 2.0 的三类产物来源不同，本脚本统一解析：

  category      manifest path 示例                      本地源
  ─────────     ─────────────────────────────────────   ─────────────────────────────
  模型(默认)     seed-vc/DiT_....pth                     <model_dir>/<path>
  engine        engine/local_server.py                  <core_dir>/<path 去掉 engine/ 前缀>
  env           env/aekou-env-macos-arm64-<tag>.tar.gz  <core_dir>/build/env/<platform>/<basename>

凭据走环境变量（不留 transcript）：
    R2_ACCOUNT_ID  Cloudflare account id
    R2_ACCESS_KEY  R2 API token access key id
    R2_SECRET_KEY  R2 API token secret access key
    R2_BUCKET      默认 "aekou"
    AEKOU_MODEL_DIR  默认 ~/Library/Application Support/Aekou/models

跑:
    # 1) 构建 env 快照（见 build-env.sh），2) 重新生成 manifest：
    python gen_manifest.py --env-info build/env/macos-arm64/env-info.json ...
    # 3) 发布：
    R2_ACCOUNT_ID=... R2_ACCESS_KEY=... R2_SECRET_KEY=... \\
        .venv/bin/python publish_release.py [--dry-run]

幂等：远端已存在且 size 一致则跳过，中断重跑即断点续传。
engine / env 产物上传前复核 sha256（与 manifest 严格一致才发布）；
模型只核 size（几 GB 全量 hash 交给 verify_models.py）。
manifest.json 最后上传（原子发布语义：产物全部就位后清单才更新）。
"""

import argparse
import hashlib
import json
import os
import sys
import threading
import time


def _human_speed(bytes_, secs):
    if secs <= 0:
        return "—"
    return f"{bytes_ / secs / 1e6:.1f} MB/s"


class Progress:
    def __init__(self, total, label):
        self.total = total
        self.label = label
        self.seen = 0
        self.start = time.time()
        self._lock = threading.Lock()

    def __call__(self, n):
        with self._lock:
            self.seen += n
            elapsed = time.time() - self.start
            pct = self.seen / self.total * 100 if self.total else 0
            sys.stdout.write(
                f"\r    {self.label}: {pct:5.1f}%  {self.seen/1e6:7.1f}/{self.total/1e6:.1f} MB  "
                f"{_human_speed(self.seen, elapsed)}    "
            )
            sys.stdout.flush()


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def resolve_local_source(entry, core_dir, model_dir):
    """manifest 条目 → 本地源文件路径。"""
    rel = entry["path"]
    category = entry.get("category", "")
    if category == "engine":
        # engine/<rel> → core/<rel>
        return os.path.join(core_dir, rel[len("engine/"):])
    if category == "env":
        # env/<tarball> → core/build/env/<platform>/<tarball>
        platform = entry.get("platform", "")
        return os.path.join(core_dir, "build", "env", platform, os.path.basename(rel))
    return os.path.join(model_dir, rel)


def main():
    parser = argparse.ArgumentParser(description="Publish Aekou engine release to R2")
    parser.add_argument("--manifest", default=None, help="manifest.json 路径（默认脚本旁）")
    parser.add_argument("--dry-run", action="store_true",
                        help="只解析并核对本地产物，不连 R2、不上传")
    args = parser.parse_args()

    here = os.path.dirname(os.path.abspath(__file__))
    manifest_path = args.manifest or os.path.join(here, "manifest.json")
    with open(manifest_path) as f:
        manifest = json.load(f)
    files = manifest["files"]

    model_dir = os.environ.get(
        "AEKOU_MODEL_DIR",
        os.path.expanduser("~/Library/Application Support/Aekou/models"),
    )

    print(f"[publish] manifest = {manifest_path} (schema {manifest.get('schema_version')})")
    print(f"[publish] files    = {len(files)}")
    print(f"[publish] model_dir= {model_dir}")

    # ── 阶段 1：本地产物核对（dry-run 到此为止）──────────────────────────
    plan = []             # (entry, local_path) —— 本地就绪，候选上传
    remote_required = []  # entry —— 本地缺失，必须远端已有（如模型已在 R2）
    problems = []
    for entry in files:
        local = resolve_local_source(entry, here, model_dir)
        rel = entry["path"]
        if not os.path.isfile(local):
            remote_required.append(entry)
            continue
        size = os.path.getsize(local)
        if size != entry["size"]:
            problems.append(f"SIZE  {rel}  local {size} != manifest {entry['size']}")
            continue
        # engine/env 严格 sha256 复核；模型只核 size（全量 hash 交给 verify_models.py）
        if entry.get("category") in ("engine", "env"):
            digest = sha256_of(local)
            if digest != entry["sha256"]:
                problems.append(f"SHA   {rel}  local {digest[:12]}... != manifest {entry['sha256'][:12]}...")
                continue
        plan.append((entry, local))

    print(f"[publish] local artifacts    : {len(plan)}")
    print(f"[publish] remote-only (check): {len(remote_required)}")
    if problems:
        print(f"\n[publish] {len(problems)} problem(s):", file=sys.stderr)
        for p in problems:
            print(f"  {p}", file=sys.stderr)
        print("\n[publish] refusing to publish an incomplete release", file=sys.stderr)
        sys.exit(1)

    if args.dry_run:
        total = sum(e["size"] for e, _ in plan)
        print(f"[publish] dry-run OK: {len(plan)} local files ({total/1e9:.2f} GB)")
        if remote_required:
            print(f"[publish] note: {len(remote_required)} entries have no local copy;")
            print("          real publish will verify they already exist on R2:")
            for e in remote_required[:8]:
                print(f"            {e['path']}")
            if len(remote_required) > 8:
                print(f"            ... and {len(remote_required) - 8} more")
        return

    # ── 阶段 2：上传 ─────────────────────────────────────────────────────
    account_id = os.environ.get("R2_ACCOUNT_ID")
    access_key = os.environ.get("R2_ACCESS_KEY")
    secret_key = os.environ.get("R2_SECRET_KEY")
    bucket = os.environ.get("R2_BUCKET", "aekou")
    if not (account_id and access_key and secret_key):
        print("[ERROR] 必须设环境变量 R2_ACCOUNT_ID / R2_ACCESS_KEY / R2_SECRET_KEY",
              file=sys.stderr)
        sys.exit(2)

    import boto3
    import botocore.config
    import botocore.exceptions

    endpoint = f"https://{account_id}.r2.cloudflarestorage.com"
    s3 = boto3.client(
        "s3",
        endpoint_url=endpoint,
        aws_access_key_id=access_key,
        aws_secret_access_key=secret_key,
        config=botocore.config.Config(
            signature_version="s3v4",
            retries={"max_attempts": 5, "mode": "adaptive"},
        ),
        region_name="auto",
    )

    try:
        s3.head_bucket(Bucket=bucket)
    except botocore.exceptions.ClientError as e:
        code = e.response.get("Error", {}).get("Code")
        print(f"[ERROR] head_bucket failed: {code} {e}", file=sys.stderr)
        sys.exit(3)
    print(f"[publish] bucket {bucket} @ {endpoint} OK\n")

    # ── 阶段 2a：本地缺失的条目必须远端已就位 ──────────────────────
    remote_missing = []
    for entry in remote_required:
        rel = entry["path"]
        try:
            head = s3.head_object(Bucket=bucket, Key=rel)
            if head["ContentLength"] != entry["size"]:
                remote_missing.append(
                    f"{rel}  remote size {head['ContentLength']} != manifest {entry['size']}")
        except botocore.exceptions.ClientError:
            remote_missing.append(f"{rel}  absent locally AND remotely")
    if remote_missing:
        print(f"[publish] {len(remote_missing)} artifact(s) unavailable:", file=sys.stderr)
        for m in remote_missing:
            print(f"  {m}", file=sys.stderr)
        print("\n[publish] refusing to publish an incomplete release", file=sys.stderr)
        sys.exit(1)
    if remote_required:
        print(f"[publish] {len(remote_required)} remote-only artifacts confirmed on R2\n")

    uploaded = skipped = 0
    bytes_uploaded = 0
    for i, (entry, local) in enumerate(plan, start=1):
        rel = entry["path"]
        expected = entry["size"]
        prefix = f"[{i:>3}/{len(plan)}]"

        try:
            head = s3.head_object(Bucket=bucket, Key=rel)
            if head["ContentLength"] == expected:
                print(f"  {prefix} SKIP  {expected/1e6:>9.1f} MB  {rel}")
                skipped += 1
                continue
        except botocore.exceptions.ClientError:
            pass  # 不存在 → 上传

        print(f"  {prefix} UP    {expected/1e6:>9.1f} MB  {rel}")
        cb = Progress(expected, label="    ")
        t0 = time.time()
        s3.upload_file(local, bucket, rel, Callback=cb)
        elapsed = time.time() - t0
        sys.stdout.write(
            f"\r    done in {elapsed:.1f}s  {_human_speed(expected, elapsed)}            \n")
        sys.stdout.flush()
        uploaded += 1
        bytes_uploaded += expected

    # ── 阶段 3：产物全部就位后发布 manifest（原子发布语义）────────────────
    print("\n[publish] uploading manifest.json")
    s3.upload_file(
        manifest_path, bucket, "manifest.json",
        ExtraArgs={
            "ContentType": "application/json",
            # 客户端 5 分钟内可能拿到旧 manifest，产物只增不删所以安全
            "CacheControl": "public, max-age=300",
        },
    )

    print(f"\n=== 发布完成 ===")
    print(f"上传: {uploaded} 个文件 ({bytes_uploaded/1e9:.2f} GB)")
    print(f"跳过: {skipped} 个文件（远端已有）")


if __name__ == "__main__":
    main()
