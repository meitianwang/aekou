"""按本地 manifest 校验模型文件，不访问网络或远程存储。"""

import argparse
import hashlib
import json
import os
import re
import struct
import sys
import zipfile


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        for chunk in iter(lambda: file.read(8 * 1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def check_binary_integrity(path, digest):
    """校验 PyTorch zip CRC32、Demucs 文件名哈希前缀与 safetensors 零洞损坏。"""
    base = os.path.basename(path)
    m = re.match(r"^[0-9a-f]{8}-([0-9a-f]{8})\.th$", base)
    if m and not digest.startswith(m.group(1)):
        return False, f"sha256 prefix mismatch (expected {m.group(1)})"

    if path.endswith((".pt", ".pth", ".ckpt", ".th", ".bin")) and zipfile.is_zipfile(path):
        try:
            with zipfile.ZipFile(path, "r") as zf:
                bad_member = zf.testzip()
                if bad_member is not None:
                    return False, f"corrupt zip member {bad_member}"
        except Exception as exc:
            return False, f"zip error: {exc}"

    if path.endswith(".safetensors"):
        try:
            with open(path, "rb") as f:
                hdr_raw = f.read(8)
                if len(hdr_raw) < 8:
                    return False, "truncated safetensors header"
                hdr_len = struct.unpack("<Q", hdr_raw)[0]
                header = json.loads(f.read(hdr_len).decode("utf-8"))
                data_base = 8 + hdr_len
                zero_block = b"\x00" * 65536
                for tname, meta in header.items():
                    if tname == "__metadata__" or "data_offsets" not in meta:
                        continue
                    s_off, e_off = meta["data_offsets"]
                    span = e_off - s_off
                    if span < 65536 or "weight" not in tname:
                        continue
                    f.seek(data_base + s_off)
                    n_blocks = span // 65536
                    zero_blocks = 0
                    for _ in range(n_blocks):
                        if f.read(65536) == zero_block:
                            zero_blocks += 1
                    if n_blocks > 0 and (zero_blocks / n_blocks) > 0.25:
                        return False, f"zero-filled blocks in {tname}"
        except Exception as exc:
            return False, f"safetensors error: {exc}"

    return True, ""


def main():
    parser = argparse.ArgumentParser(description="Verify Aekou local model files")
    parser.add_argument("--model-dir", required=True)
    parser.add_argument("--manifest", default="manifest.json")
    args = parser.parse_args()

    with open(args.manifest, encoding="utf-8") as file:
        manifest = json.load(file)
    files = [
        item for item in manifest["files"]
        if item["category"] in {"convert", "separate"}
        or (
            item["category"] == "separate-alt"
            and os.path.exists(os.path.join(args.model_dir, item["path"]))
        )
    ]
    failed = []
    for item in files:
        path = os.path.join(args.model_dir, item["path"])
        ok = False
        reason = ""
        if os.path.isfile(path) and os.path.getsize(path) == item["size"]:
            digest = sha256(path)
            if digest == item["sha256"]:
                ok, reason = check_binary_integrity(path, digest)
            else:
                reason = "sha256 mismatch"
        else:
            reason = "missing or size mismatch"
        suffix = f" ({reason})" if (not ok and reason) else ""
        print(f"[{'OK' if ok else 'BAD'}] {item['path']}{suffix}")
        if not ok:
            failed.append(item["path"])
    print("ALL OK" if not failed else f"{len(failed)} FILES NEED REPLACEMENT")
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
