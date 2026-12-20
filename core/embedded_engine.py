"""In-process entry point for the Aekou inference engine.

Dart loads this module through an embedded CPython interpreter.  The
existing FastAPI application is exercised through TestClient, so no TCP
listener or HTTP port is involved.
"""

import json
import os
import re
import sys
import traceback

_client = None
_engine_dir = None
_model_dir = None
_whisper_asr = None

_WHISPER_TOKEN_RE = re.compile(r"<\|(\d+(?:\.\d+)?)\|>")
_WHISPER_TAG_RE = re.compile(r"<\|[^|]+\|>")
_WHISPER_HALLUCINATION_RE = re.compile(
    r"^(?:"
    r"thanks?\s+for\s+watching[.!！。]*|"
    r"thank\s+you\s+(?:so\s+much\s+)?for\s+watching[.!！。]*|"
    r"please\s+(?:like\s+and\s+)?subscribe[.!！。]*|"
    r"subtitles?\s+by\b.*|"
    r"amara\.org\b.*|"
    r"music|"
    r"\[music\]|"
    r"\(music\)|"
    r"♪+|"
    r"谢谢观看[.!！。]*|"
    r"感谢观看[.!！。]*|"
    r"感谢收听[.!！。]*|"
    r"请不吝点赞.*|"
    r"字幕由.*|"
    r"优优独播剧场.*|"
    r"纯音乐[.!！。]*"
    r")$",
    re.IGNORECASE,
)


def _is_hallucination(text):
    cleaned = text.strip().strip(".,!?。，！？、♪♫-~— ")
    if not cleaned:
        return True
    if _WHISPER_HALLUCINATION_RE.match(text.strip()) or _WHISPER_HALLUCINATION_RE.match(cleaned):
        return True
    return False


def _parse_whisper_timestamped_text(decoded_text, offset_sec=0.0, chunk_dur_sec=30.0):
    """Parse Whisper decoded text with <|sec|> timestamp tokens into lyric segments."""
    stripped = decoded_text
    # Remove prompt prefix up to <|startoftranscript|> if present.
    sot_idx = stripped.find("<|startoftranscript|>")
    if sot_idx >= 0:
        stripped = stripped[sot_idx + len("<|startoftranscript|>"):]

    matches = list(_WHISPER_TOKEN_RE.finditer(stripped))
    segments = []
    if not matches:
        plain = _WHISPER_TAG_RE.sub("", stripped).strip()
        if plain and not _is_hallucination(plain):
            segments.append({
                "start_ms": int(round(offset_sec * 1000)),
                "end_ms": int(round((offset_sec + chunk_dur_sec) * 1000)),
                "text": plain,
            })
        return segments

    idx = 0
    while idx < len(matches):
        start_match = matches[idx]
        start_t = float(start_match.group(1))
        if idx + 1 < len(matches):
            end_match = matches[idx + 1]
            raw_text = stripped[start_match.end():end_match.start()]
            end_t = float(end_match.group(1))
        else:
            raw_text = stripped[start_match.end():]
            end_t = max(start_t + 1.0, chunk_dur_sec)

        text = _WHISPER_TAG_RE.sub("", raw_text).strip()
        if text and not _is_hallucination(text):
            start_ms = int(round((offset_sec + max(0.0, start_t)) * 1000))
            end_ms = int(round((offset_sec + max(start_t + 0.1, end_t)) * 1000))
            segments.append({
                "start_ms": start_ms,
                "end_ms": end_ms,
                "text": text,
            })
        # Advance past paired closing token when the next segment starts immediately.
        if idx + 1 < len(matches):
            if idx + 2 < len(matches) and not stripped[matches[idx + 1].end():matches[idx + 2].start()].strip():
                idx += 2
            else:
                idx += 1
        else:
            break

    return segments


def _dedupe_segments(segments):
    """Merge/drop consecutive exact duplicates produced across overlapping windows."""
    result = []
    for seg in segments:
        text = seg["text"].strip()
        if not text or _is_hallucination(text):
            continue
        if result:
            prev = result[-1]
            if prev["text"] == text and abs(seg["start_ms"] - prev["start_ms"]) < 2500:
                continue
            if seg["start_ms"] < prev["start_ms"]:
                continue
            if prev["end_ms"] > seg["start_ms"]:
                prev["end_ms"] = max(prev["start_ms"] + 100, seg["start_ms"])
        result.append({
            "start_ms": seg["start_ms"],
            "end_ms": max(seg["start_ms"] + 100, seg["end_ms"]),
            "text": text,
        })
    return result


def _split_audio_chunks(audio, sr, max_sec=28.0, min_sec=12.0, search_tail_sec=5.0):
    """Split audio into <=max_sec chunks, cutting at the quietest point near the end."""
    import numpy as np

    total = len(audio)
    max_len = int(round(sr * max_sec))
    if total <= max_len:
        return [(0.0, audio)]

    min_len = int(round(sr * min_sec))
    tail_len = int(round(sr * search_tail_sec))
    win = max(1, int(round(sr * 0.2)))
    chunks = []
    pos = 0
    while pos < total:
        end = min(total, pos + max_len)
        if end < total and (end - pos) > min_len:
            search_start = max(pos + min_len, end - tail_len)
            region = audio[search_start:end]
            if len(region) >= win * 2:
                n_frames = len(region) // win
                frames = region[: n_frames * win].reshape(n_frames, win)
                rms = np.sqrt(np.mean(frames.astype(np.float64) ** 2, axis=1))
                quiet_idx = int(np.argmin(rms))
                end = search_start + quiet_idx * win + win // 2
        chunks.append((pos / float(sr), audio[pos:end]))
        pos = end
    return chunks


def _load_whisper_asr(model_dir):
    global _whisper_asr
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ.setdefault("PYTORCH_ENABLE_MPS_FALLBACK", "1")

    whisper_path = os.path.join(os.path.abspath(model_dir), "whisper-small")
    if not os.path.isdir(whisper_path):
        raise FileNotFoundError(f"whisper-small model directory not found: {whisper_path}")

    if _whisper_asr is not None and _whisper_asr[0] == whisper_path:
        return _whisper_asr

    import torch
    from transformers import WhisperForConditionalGeneration, WhisperProcessor

    if torch.cuda.is_available():
        device = torch.device("cuda")
    elif hasattr(torch.backends, "mps") and torch.backends.mps.is_available():
        device = torch.device("mps")
    else:
        device = torch.device("cpu")

    dtype = torch.float16 if device.type == "cuda" else torch.float32
    processor = WhisperProcessor.from_pretrained(whisper_path, local_files_only=True)
    model = WhisperForConditionalGeneration.from_pretrained(
        whisper_path,
        torch_dtype=dtype,
        local_files_only=True,
    ).to(device)
    model.eval()
    _whisper_asr = (whisper_path, device, dtype, processor, model)
    return _whisper_asr


def _detect_whisper_language(model, processor, input_features, device):
    import torch

    tokenizer = processor.tokenizer
    sot_id = tokenizer.convert_tokens_to_ids("<|startoftranscript|>")
    lang_tokens = {}
    for code in ("zh", "en", "ja", "ko", "yue", "fr", "de", "es", "ru"):
        tid = tokenizer.convert_tokens_to_ids(f"<|{code}|>")
        if isinstance(tid, int) and tid >= 0 and tid != tokenizer.unk_token_id:
            lang_tokens[code] = tid
    if not lang_tokens or not isinstance(sot_id, int) or sot_id < 0:
        return "zh"

    decoder_input_ids = torch.tensor([[sot_id]], device=device, dtype=torch.long)
    with torch.no_grad():
        logits = model(
            input_features=input_features,
            decoder_input_ids=decoder_input_ids,
        ).logits[0, -1]
    best_code = max(lang_tokens, key=lambda c: float(logits[lang_tokens[c]].item()))
    return best_code


def transcribe_lyrics(audio_path, model_dir, language=None):
    """Offline timestamped lyric transcription using the bundled whisper-small model."""
    import librosa
    import numpy as np
    import torch

    if not os.path.isfile(audio_path):
        raise FileNotFoundError(f"audio file not found: {audio_path}")

    _, device, dtype, processor, model = _load_whisper_asr(model_dir)
    audio, _ = librosa.load(audio_path, sr=16000, mono=True)
    if len(audio) == 0:
        return {"segments": [], "language": language or ""}

    chunks = _split_audio_chunks(audio, 16000)
    resolved_lang = (language or "").strip().lower() or None
    all_segments = []

    for offset_sec, chunk in chunks:
        chunk_dur = len(chunk) / 16000.0
        if chunk_dur < 0.35:
            continue
        rms = float(np.sqrt(np.mean(chunk.astype(np.float64) ** 2)))
        if rms < 1e-4:
            continue

        inputs = processor(chunk, sampling_rate=16000, return_tensors="pt")
        input_features = inputs.input_features.to(device=device, dtype=dtype)

        if resolved_lang is None:
            resolved_lang = _detect_whisper_language(model, processor, input_features, device)

        gen_kwargs = {
            "language": resolved_lang,
            "task": "transcribe",
            "return_timestamps": True,
            "no_repeat_ngram_size": 3,
        }
        if resolved_lang == "zh":
            gen_kwargs["prompt_ids"] = processor.get_prompt_ids(
                "以下是简体中文歌词", return_tensors="pt"
            ).to(device)

        with torch.no_grad():
            generated = model.generate(input_features, **gen_kwargs)

        decoded = processor.batch_decode(
            generated,
            skip_special_tokens=False,
            decode_with_timestamps=True,
        )[0]
        all_segments.extend(
            _parse_whisper_timestamped_text(
                decoded,
                offset_sec=offset_sec,
                chunk_dur_sec=chunk_dur,
            )
        )

    return {
        "segments": _dedupe_segments(all_segments),
        "language": resolved_lang or "",
    }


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
        op = request["op"]
        args = request.get("args", {})

        if op == "transcribe":
            result = transcribe_lyrics(
                audio_path=args["audio_path"],
                model_dir=request["model_dir"],
                language=args.get("language"),
            )
            with open(result_path, "w", encoding="utf-8") as file:
                json.dump(result, file, ensure_ascii=False)
            return

        _initialize(request["engine_dir"], request["model_dir"])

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
