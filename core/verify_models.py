"""按本地 manifest 校验模型文件，不访问网络或远程存储。"""

import argparse
import hashlib
import json
import os
import sys


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        for chunk in iter(lambda: file.read(8 * 1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description="Verify Aekou local model files")
    parser.add_argument("--model-dir", required=True)
    parser.add_argument("--manifest", default="manifest.json")
    args = parser.parse_args()

    with open(args.manifest, encoding="utf-8") as file:
        manifest = json.load(file)
    files = [item for item in manifest["files"]
             if item["category"] in {"convert", "separate"}]
    failed = []
    for item in files:
        path = os.path.join(args.model_dir, item["path"])
        ok = (os.path.isfile(path)
              and os.path.getsize(path) == item["size"]
              and sha256(path) == item["sha256"])
        print(f"[{'OK' if ok else 'BAD'}] {item['path']}")
        if not ok:
            failed.append(item["path"])
    print("ALL OK" if not failed else f"{len(failed)} FILES NEED REPLACEMENT")
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
