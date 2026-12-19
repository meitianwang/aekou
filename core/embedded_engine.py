"""In-process entry point for the Aekou inference engine.

Dart loads this module through an embedded CPython interpreter.  The
existing FastAPI application is exercised through TestClient, so no TCP
listener or HTTP port is involved.
"""

import json
import os
import sys
import traceback

_client = None
_engine_dir = None
_model_dir = None


def _initialize(engine_dir, model_dir):
    global _client, _engine_dir, _model_dir
    if _client is not None:
        return

    engine_dir = os.path.abspath(engine_dir)
    model_dir = os.path.abspath(model_dir)
    if engine_dir not in sys.path:
        sys.path.insert(0, engine_dir)

    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ.setdefault("PYTORCH_ENABLE_MPS_FALLBACK", "1")

    import torch
    from endpoints import build_app
    from fastapi.testclient import TestClient
    from inference import Inference

    if torch.cuda.is_available():
        device = torch.device("cuda")
    elif hasattr(torch.backends, "mps") and torch.backends.mps.is_available():
        device = torch.device("mps")
    else:
        device = torch.device("cpu")

    inference = Inference(
        model_dir=model_dir,
        device=device,
        fp16=device.type == "cuda",
        app_dir=engine_dir,
    )
    inference.load_models()
    app = build_app(inference, allow_path_output=True)
    _client = TestClient(app, raise_server_exceptions=False)
    _engine_dir = engine_dir
    _model_dir = model_dir


def _events(response):
    if response.status_code >= 400:
        return {"error": response.text}
    result = []
    for line in response.text.splitlines():
        if line.startswith("data: "):
            result.append(json.loads(line[6:]))
    return {"events": result}


def _post_file(path, field, data):
    with open(path, "rb") as file:
        return _client.post(
            field["url"],
            files={field["name"]: (os.path.basename(path), file)},
            data=data,
            headers={"x-api-key": getattr(_client, "_aekou_key", "")},
        )


def handle(request_path, result_path):
    try:
        with open(request_path, "r", encoding="utf-8") as file:
            request = json.load(file)
        _initialize(request["engine_dir"], request["model_dir"])
        op = request["op"]
        args = request.get("args", {})

        if op == "status":
            response = _client.get("/status")
            if response.status_code >= 400:
                result = {"error": response.text}
            else:
                result = {"status": response.json()}
        elif op == "separate":
            output_dir = args["output_dir"]
            os.makedirs(output_dir, exist_ok=True)
            with open(args["audio_path"], "rb") as file:
                response = _client.post(
                    "/separate",
                    files={"audio_file": (os.path.basename(args["audio_path"]), file)},
                    data={
                        "model": args["model"],
                        "output_format": "wav",
                        "postprocess": args.get("postprocess", ""),
                        "output_mode": "path",
                        "output_dir": output_dir,
                    },
                )
            result = _events(response)
        elif op == "convert":
            output_dir = args["output_dir"]
            os.makedirs(output_dir, exist_ok=True)
            with open(args["source_path"], "rb") as source, open(
                args["target_path"], "rb"
            ) as target:
                response = _client.post(
                    "/convert",
                    files={
                        "source_file": (os.path.basename(args["source_path"]), source),
                        "target_file": (os.path.basename(args["target_path"]), target),
                    },
                    data={
                        "diffusion_steps": args["diffusion_steps"],
                        "length_adjust": args["length_adjust"],
                        "inference_cfg_rate": args["inference_cfg_rate"],
                        "auto_f0_adjust": args["auto_f0_adjust"],
                        "pitch_shift": args["pitch_shift"],
                        "output_mode": "path",
                        "output_dir": output_dir,
                    },
                )
            result = _events(response)
        elif op == "extract":
            output_dir = args["output_dir"]
            os.makedirs(output_dir, exist_ok=True)
            with open(args["source_path"], "rb") as source:
                response = _client.post(
                    "/extract",
                    files={
                        "source_file": (
                            os.path.basename(args["source_path"]),
                            source,
                        )
                    },
                    data={
                        "title": args.get("title", ""),
                        "output_mode": "path",
                        "output_dir": output_dir,
                    },
                )
            result = _events(response)
        else:
            result = {"error": f"unknown operation: {op}"}
    except Exception:
        result = {"error": traceback.format_exc()}

    with open(result_path, "w", encoding="utf-8") as file:
        json.dump(result, file, ensure_ascii=False)
