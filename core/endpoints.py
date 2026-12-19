"""FastAPI 端点构造 — 接受 Inference 实例返回 ASGI app。

由 embedded_engine.py 在 Flutter 进程内调用。
"""

# SSE 协议版本。客户端据此判断本机引擎是否需要更新：
#   v1: error/progress 事件仅有 message
#   v2: error/progress 事件附带稳定 code（客户端据此本地化文案）
#   v3: 支持路径交付（回环场景零拷贝）：请求带 output_mode=path +
#       output_dir 时，done/stem 事件返回 path 而非 base64 audio
PROTOCOL_VERSION = 3


def build_app(inference, sep_model_dir=None, api_key=None, allow_path_output=False):
    """构造 FastAPI app。

    Args:
        inference: 已经 load_models 完成的 Inference 实例
        sep_model_dir: 分离模型目录，默认 inference.model_dir/uvr5_models
        api_key: 若非空，则强制校验每个请求的 `x-api-key` 头。
        allow_path_output: 是否允许客户端请求路径交付（output_mode=path）。
            仅进程内调用时开启。
    """
    import os
    import json
    import hmac
    import base64
    import asyncio
    import tempfile
    import shutil
    from typing import Optional

    from fastapi import (FastAPI, APIRouter, UploadFile, File, Form, Header,
                         HTTPException, Depends)
    from fastapi.middleware.cors import CORSMiddleware
    from fastapi.responses import StreamingResponse
    import soundfile as sf

    if sep_model_dir is None:
        sep_model_dir = os.path.join(inference.model_dir, "uvr5_models")

    async def require_api_key(x_api_key: Optional[str] = Header(default=None)):
        """强制校验 `x-api-key`。api_key 为 None 时放行（本机回环）；
        非空时缺头或不匹配一律 401。用 hmac.compare_digest 做恒时间比较。"""
        if api_key is None:
            return
        if not x_api_key or not hmac.compare_digest(x_api_key, api_key):
            raise HTTPException(status_code=401, detail="Invalid or missing API key")

    # /status 是版本握手端点，豁免鉴权（不泄露敏感信息，且旧客户端
    # 需要能探到 protocol_version 才能被引导升级）；其余业务端点统一
    # 挂在受保护 router 上，避免新增端点时漏挂鉴权。
    api = FastAPI(title="Aekou Core")
    protected = APIRouter(dependencies=[Depends(require_api_key)])
    # 客户端为同机 Flutter App；鉴权由上方 x-api-key 提供。
    api.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

    # ── SSE 事件辅助 ──────────────────────────────────────────────────
    # 协议：error/progress 事件附带稳定 `code`，客户端据此本地化文案；
    # `message` 保留原始详情，供调试和未知 code 时兑底展示。

    def _sse(payload):
        return f"data: {json.dumps(payload)}\n\n"

    def _is_corrupt_model_error(exc):
        text = (str(exc) or repr(exc)).lower()
        markers = [
            "pytorchstreamreader failed",
            "invalid header or archive is corrupted",
            "failed finding central directory",
            "ran out of input",
            "invalid protobuf",
            "corrupt",
            "incomplete",
        ]
        return any(m in text for m in markers)

    def _error_event(exc, fallback_code, message=None):
        """把异常归类为稳定错误码。只做高置信度判定，否则用调用方提供的兑底码。"""
        text = (str(exc) or repr(exc)).lower()
        if "out of memory" in text or "cuda oom" in text:
            code = "cuda_oom"
        elif isinstance(exc, FileNotFoundError) or _is_corrupt_model_error(exc):
            code = "model_missing"
        else:
            code = fallback_code
        return _sse({"type": "error", "code": code,
                     "message": message or (str(exc) or repr(exc))})

    def _use_path_output(output_mode, output_dir):
        """路径交付开关：需服务端允许 + 客户端请求 + 绝对路径。"""
        return (allow_path_output and output_mode == "path"
                and bool(output_dir) and os.path.isabs(output_dir))

    def _deliver(src_path, output_dir):
        """把产物从临时目录移交到客户端指定目录，返回最终路径。

        文件名加 uuid 前缀防覆盖；同卷时 move 即 rename，零拷贝。
        """
        import uuid
        os.makedirs(output_dir, exist_ok=True)
        fname = f"{uuid.uuid4().hex[:12]}_{os.path.basename(src_path)}"
        dst = os.path.join(output_dir, fname)
        shutil.move(src_path, dst)
        return dst

    @api.get("/status")
    def status():
        return {
            "loaded": True,
            "error": None,
            "device": inference.device.type,
            "sr": inference.sr,
            "fp16": inference.fp16,
            "protocol_version": PROTOCOL_VERSION,
        }

    @protected.post("/convert")
    async def convert(
        source_file: UploadFile = File(...),
        target_file: UploadFile = File(...),
        diffusion_steps: int = Form(40),
        length_adjust: float = Form(1.0),
        inference_cfg_rate: float = Form(0.7),
        auto_f0_adjust: bool = Form(False),
        pitch_shift: int = Form(0),
        use_fp16: Optional[bool] = Form(None),
        output_mode: str = Form(""),
        output_dir: str = Form(""),
    ):
        use_path = _use_path_output(output_mode, output_dir)
        tmp_dir = tempfile.mkdtemp()
        try:
            source_ext = os.path.splitext(source_file.filename)[1] or ".wav"
            target_ext = os.path.splitext(target_file.filename)[1] or ".wav"
            source_path = os.path.join(tmp_dir, f"source{source_ext}")
            target_path = os.path.join(tmp_dir, f"target{target_ext}")

            with open(source_path, "wb") as f:
                f.write(await source_file.read())
            with open(target_path, "wb") as f:
                f.write(await target_file.read())

            async def stream():
                import queue as _queue
                import threading
                try:
                    # Yield a ping immediately so HTTP headers are flushed to the proxy
                    # before the long-running GPU computation starts.
                    yield f"data: {json.dumps({'type': 'ping'})}\n\n"

                    q: _queue.Queue = _queue.Queue()

                    def _run_gen():
                        try:
                            for item in inference.voice_conversion(
                                    source_path, target_path,
                                    diffusion_steps, length_adjust, inference_cfg_rate,
                                    auto_f0_adjust, pitch_shift, use_fp16):
                                q.put(item)
                        except Exception as exc:
                            q.put(exc)
                        finally:
                            q.put(None)  # sentinel

                    threading.Thread(target=_run_gen, daemon=True).start()

                    loop = asyncio.get_event_loop()
                    while True:
                        # 心跳：内部分离与扩散推理可能数分钟无输出，
                        # 周期 progress 事件防止客户端 receive timeout 掐掉正常任务。
                        get_task = asyncio.ensure_future(
                            loop.run_in_executor(None, q.get))
                        while not get_task.done():
                            done, _ = await asyncio.wait({get_task}, timeout=15)
                            if not done:
                                yield _sse({"type": "progress", "code": "converting",
                                            "message": "Converting..."})
                        item = get_task.result()
                        if item is None:
                            break
                        if isinstance(item, Exception):
                            yield _error_event(item, "conversion_failed")
                            break
                        mp3_bytes, final = item
                        if final is not None:
                            sample_rate, waveform = final
                            wav_path = os.path.join(tmp_dir, "output.wav")
                            sf.write(wav_path, waveform, sample_rate)
                            if use_path:
                                # 路径交付：产物移交到客户端目录，不走 base64
                                yield _sse({"type": "chunk"})
                                dst = _deliver(wav_path, output_dir)
                                yield _sse({"type": "done", "path": dst})
                            else:
                                audio_b64 = base64.b64encode(mp3_bytes).decode()
                                with open(wav_path, "rb") as wf:
                                    wav_b64 = base64.b64encode(wf.read()).decode()
                                yield f"data: {json.dumps({'type': 'chunk', 'audio': audio_b64})}\n\n"
                                yield f"data: {json.dumps({'type': 'done', 'audio': wav_b64})}\n\n"
                        else:
                            if use_path:
                                # 中间 chunk 仅作进度心跳，省掉编码与传输
                                yield _sse({"type": "chunk"})
                            else:
                                audio_b64 = base64.b64encode(mp3_bytes).decode()
                                yield f"data: {json.dumps({'type': 'chunk', 'audio': audio_b64})}\n\n"
                except Exception as e:
                    yield _error_event(e, "conversion_failed")
                finally:
                    shutil.rmtree(tmp_dir, ignore_errors=True)

            return StreamingResponse(stream(), media_type="text/event-stream",
                                     headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})
        except Exception as e:
            shutil.rmtree(tmp_dir, ignore_errors=True)
            async def error_stream():
                yield _error_event(e, "conversion_failed")
            return StreamingResponse(error_stream(), media_type="text/event-stream")

    # ── 音频分离 ──────────────────────────────────────────────────────────

    SEPARATION_MODELS = {
        "UVR-MDX-NET-Inst_HQ_3.onnx": "MDX-Net (fast)",
        "model_bs_roformer_ep_368_sdr_12.9628.ckpt": "BS-Roformer (high quality)",
        "htdemucs_ft.yaml": "Demucs 4-stem",
    }

    POSTPROCESS_MODELS = {
        "denoise": "UVR-DeNoise.pth",
        "deecho": "UVR-De-Echo-Aggressive.pth",
    }

    _RESIDUAL_KEYWORDS = {"noise", "echo", "reverb", "other"}

    def _safe_remove_file(path):
        try:
            if os.path.exists(path):
                os.remove(path)
        except OSError:
            pass

    def _stem_display_name(filename):
        # 形如 "input_(Instrumental)_UVR-MDX-NET-Inst_HQ_3.wav" → "Instrumental"
        # 旧实现 rsplit("_(") + rstrip(")") 在括号后还有后缀时会保留尾巴
        # （e.g. "Instrumental)_UVR-MDX-NET-Inst_HQ_3"），因为 rstrip 不递归。
        import re
        name = os.path.splitext(os.path.basename(filename))[0]
        m = re.search(r'\(([^)]+)\)', name)
        if m:
            return m.group(1)
        parts = name.rsplit("_", 1)
        return parts[-1] if len(parts) > 1 else name

    def _pick_clean_stem(files):
        for f in files:
            name_lower = os.path.basename(f).lower()
            is_residual = any(
                kw in name_lower and f"no {kw}" not in name_lower
                for kw in _RESIDUAL_KEYWORDS)
            if not is_residual:
                return f
        return max(files, key=lambda f: os.path.getsize(f))

    def _resolve_paths(files, output_dir):
        return [f if os.path.isabs(f) else os.path.join(output_dir, os.path.basename(f)) for f in files]

    def _run_postprocess(vocals_path, pp_type, pp_dir, output_format):
        from audio_separator.separator import Separator
        current = vocals_path
        steps = []
        if pp_type in ("denoise", "both"):
            steps.append("denoise")
        if pp_type in ("deecho", "both"):
            steps.append("deecho")
        for step in steps:
            pp_model_name = POSTPROCESS_MODELS[step]
            pp_model_path = os.path.join(sep_model_dir, pp_model_name)
            if not os.path.isfile(pp_model_path):
                print(f"[POSTPROCESS WARN] skipping {step}: missing {pp_model_name}", flush=True)
                continue
            step_dir = os.path.join(pp_dir, step)
            os.makedirs(step_dir, exist_ok=True)
            try:
                sep = Separator(log_level=30, model_file_dir=sep_model_dir,
                                output_dir=step_dir, output_format=output_format)
                sep.load_model(model_filename=pp_model_name)
                out_files = sep.separate(current)
                resolved = _resolve_paths(out_files, step_dir)
                current = _pick_clean_stem(resolved)
            except Exception as exc:
                if isinstance(exc, FileNotFoundError) or _is_corrupt_model_error(exc):
                    print(f"[POSTPROCESS WARN] skipping corrupt/missing {pp_model_name}: {exc}", flush=True)
                    if _is_corrupt_model_error(exc):
                        _safe_remove_file(pp_model_path)
                    continue
                raise
        return current

    @protected.get("/separation_models")
    def separation_models():
        return {"models": [{"value": k, "label": v} for k, v in SEPARATION_MODELS.items()]}

    @protected.post("/separate")
    async def separate(
        audio_file: UploadFile = File(...),
        model: str = Form("UVR-MDX-NET-Inst_HQ_3.onnx"),
        output_format: str = Form("wav"),
        postprocess: str = Form(""),
        single_stem: str = Form(""),
        output_mode: str = Form(""),
        output_dir: str = Form(""),
    ):
        use_path = _use_path_output(output_mode, output_dir)
        tmp_dir = tempfile.mkdtemp()
        stems_dir = os.path.join(tmp_dir, "stems")
        os.makedirs(stems_dir, exist_ok=True)
        os.makedirs(sep_model_dir, exist_ok=True)

        audio_ext = os.path.splitext(audio_file.filename)[1] or ".wav"
        audio_path = os.path.join(tmp_dir, f"input{audio_ext}")
        with open(audio_path, "wb") as f:
            f.write(await audio_file.read())

        async def stream():
            try:
                from audio_separator.separator import Separator
                loop = asyncio.get_event_loop()

                def run_separation():
                    sep_kwargs = dict(
                        log_level=30, model_file_dir=sep_model_dir,
                        output_dir=stems_dir, output_format=output_format)
                    if single_stem:
                        sep_kwargs["output_single_stem"] = single_stem
                    model_path = os.path.join(sep_model_dir, model)

                    def separate_once():
                        separator = Separator(**sep_kwargs)
                        separator.load_model(model_filename=model)
                        return separator.separate(audio_path)

                    if not os.path.isfile(model_path):
                        raise FileNotFoundError(
                            f"Local separation model is missing: {model}."
                        )
                    try:
                        return separate_once()
                    except Exception as exc:
                        if _is_corrupt_model_error(exc):
                            _safe_remove_file(model_path)
                        raise

                sep_task = asyncio.ensure_future(
                    loop.run_in_executor(None, run_separation))
                # 心跳：分离可能长时间无任何输出，
                # 没有周期性事件的话客户端 receive timeout 会掐掉正常任务。
                while not sep_task.done():
                    done, _ = await asyncio.wait({sep_task}, timeout=15)
                    if not done:
                        yield _sse({"type": "progress", "code": "separating",
                                    "message": "Separating stems..."})
                output_files = sep_task.result()
                output_files = _resolve_paths(output_files, stems_dir)

                vocals_file = None
                other_files = []
                for fpath in output_files:
                    if "vocal" in os.path.basename(fpath).lower():
                        vocals_file = fpath
                    else:
                        other_files.append(fpath)

                if postprocess and vocals_file:
                    yield _sse({"type": "progress", "code": "postprocessing",
                                "message": "Post-processing vocals..."})
                    pp_dir = os.path.join(tmp_dir, "pp")
                    pp_task = asyncio.ensure_future(loop.run_in_executor(
                        None, _run_postprocess, vocals_file, postprocess,
                        pp_dir, output_format))
                    while not pp_task.done():
                        done, _ = await asyncio.wait({pp_task}, timeout=15)
                        if not done:
                            yield _sse({"type": "progress", "code": "postprocessing",
                                        "message": "Post-processing vocals..."})
                    vocals_file = pp_task.result()
                    final_files = other_files + [vocals_file]
                else:
                    final_files = output_files

                if single_stem:
                    key = single_stem.lower()
                    filtered = [f for f in final_files
                                if key in _stem_display_name(f).lower() or key in os.path.basename(f).lower()]
                    if filtered:
                        final_files = filtered

                for fpath in final_files:
                    # After postprocess, vocals filename changes (e.g. "No Echo_UVR-De-Echo-Aggressive")
                    # Force the name to "Vocals" so clients can identify it
                    if vocals_file and os.path.abspath(fpath) == os.path.abspath(vocals_file):
                        stem_name = "Vocals"
                    else:
                        stem_name = _stem_display_name(fpath)
                    fname = os.path.basename(fpath)
                    if use_path:
                        dst = _deliver(fpath, output_dir)
                        yield _sse({"type": "stem", "name": stem_name,
                                    "filename": fname, "path": dst})
                    else:
                        with open(fpath, "rb") as sf_:
                            audio_b64 = base64.b64encode(sf_.read()).decode()
                        yield f"data: {json.dumps({'type': 'stem', 'name': stem_name, 'filename': fname, 'audio': audio_b64})}\n\n"

                yield f"data: {json.dumps({'type': 'done'})}\n\n"
            except BaseException as e:
                import traceback
                tb_str = traceback.format_exc()
                err_msg = str(e) or repr(e)
                print(f"[SEPARATE ERROR] {tb_str}", flush=True)
                yield _error_event(e, "separation_failed",
                                   message=f"{type(e).__name__}: {err_msg}")
            finally:
                shutil.rmtree(tmp_dir, ignore_errors=True)

        return StreamingResponse(stream(), media_type="text/event-stream",
                                 headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})

    # ── 音频混合 ──────────────────────────────────────────────────────────

    @protected.post("/mix")
    async def mix(
        vocals_file: UploadFile = File(...),
        instrumental_file: UploadFile = File(...),
    ):
        """Mix vocals + instrumental into a single track.

        Returns JSON with three base64-encoded MP3 strings:
        mixed, vocals, instrumental.
        """
        from pydub import AudioSegment
        import io

        mix_dir = tempfile.mkdtemp()
        try:
            v_ext = os.path.splitext(vocals_file.filename)[1] or ".wav"
            i_ext = os.path.splitext(instrumental_file.filename)[1] or ".wav"
            v_path = os.path.join(mix_dir, f"vocals{v_ext}")
            i_path = os.path.join(mix_dir, f"instrumental{i_ext}")

            with open(v_path, "wb") as f:
                f.write(await vocals_file.read())
            with open(i_path, "wb") as f:
                f.write(await instrumental_file.read())

            vocals_audio = AudioSegment.from_file(v_path)
            instrumental_audio = AudioSegment.from_file(i_path)
            mixed_audio = instrumental_audio.overlay(vocals_audio)

            def to_mp3_b64(segment: AudioSegment) -> str:
                buf = io.BytesIO()
                segment.export(buf, format="mp3", bitrate="192k")
                return base64.b64encode(buf.getvalue()).decode()

            return {
                "mixed": to_mp3_b64(mixed_audio),
                "vocals": to_mp3_b64(vocals_audio),
                "instrumental": to_mp3_b64(instrumental_audio),
                "duration_seconds": int(len(mixed_audio) / 1000),
            }
        except Exception as e:
            from fastapi.responses import JSONResponse
            return JSONResponse({"error": str(e)}, status_code=500)
        finally:
            shutil.rmtree(mix_dir, ignore_errors=True)

    # ── 本地音视频音频提取 ──────────────────────────────────────────────

    @protected.post("/extract")
    async def extract_audio(
        source_file: UploadFile = File(...),
        title: str = Form(""),
        output_mode: str = Form(""),
        output_dir: str = Form(""),
    ):
        use_path = _use_path_output(output_mode, output_dir)
        tmp_dir = tempfile.mkdtemp()
        source_ext = os.path.splitext(source_file.filename or "")[1] or ".wav"
        source_path = os.path.join(tmp_dir, f"source{source_ext}")
        audio_path = os.path.join(tmp_dir, "output.wav")
        with open(source_path, "wb") as f:
            f.write(await source_file.read())
        display_title = title or os.path.splitext(source_file.filename or "Local audio")[0]

        async def stream():
            try:
                yield f"data: {json.dumps({'type': 'ping'})}\n\n"
                yield _sse({"type": "progress", "code": "extracting_audio",
                            "message": "正在提取音频..."})

                loop = asyncio.get_event_loop()
                result = await loop.run_in_executor(None, lambda: __import__("subprocess").run(
                    ["ffmpeg", "-y", "-i", source_path, "-vn", "-acodec", "pcm_s16le", audio_path],
                    capture_output=True, text=True,
                ))
                if result.returncode != 0:
                    yield _sse({"type": "error", "code": "audio_extract_failed",
                                "message": result.stderr[-2000:]})
                    return

                if use_path:
                    dst = _deliver(audio_path, output_dir)
                    yield _sse({"type": "done", "path": dst,
                                "title": display_title, "author": "Local import"})
                else:
                    with open(audio_path, "rb") as f:
                        audio_b64 = base64.b64encode(f.read()).decode()
                    yield f"data: {json.dumps({'type': 'done', 'audio': audio_b64, 'title': display_title, 'author': 'Local import'})}\n\n"

            except Exception as e:
                yield _error_event(e, "audio_extract_failed")
            finally:
                shutil.rmtree(tmp_dir, ignore_errors=True)

        return StreamingResponse(stream(), media_type="text/event-stream",
                                 headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})

    api.include_router(protected)
    return api
