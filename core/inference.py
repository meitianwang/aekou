"""纯本地推理引擎核心。

设计原则：
  * 重型 import（torch/transformers/...）全在方法内部，便于本地状态检查
  * 构造时只接受参数（model_dir / device / fp16），真正的模型加载延迟到 load_models()
  * voice_conversion 是同步生成器，调用方负责调度（线程 / 异步队列）
"""


def adjust_f0_semitones(f0_sequence, n_semitones):
    factor = 2 ** (n_semitones / 12)
    return f0_sequence * factor


def crossfade(chunk1, chunk2, overlap):
    import numpy as np

    fade_out = np.cos(np.linspace(0, np.pi / 2, overlap)) ** 2
    fade_in = np.cos(np.linspace(np.pi / 2, 0, overlap)) ** 2
    chunk2[:overlap] = chunk2[:overlap] * fade_in + chunk1[-overlap:] * fade_out
    return chunk2


def _verify_whisper_encoder(whisper_model, whisper_path):
    """检测 safetensors 零洞损坏（文件大小不变但权重块全为 0 或 NaN）。"""
    import os
    import torch

    corrupt_tensors = []
    for name, param in whisper_model.encoder.named_parameters():
        data = param.detach()
        if not torch.isfinite(data).all():
            corrupt_tensors.append(f"{name}(non-finite)")
            continue
        if data.numel() >= 512 and ("weight" in name):
            zero_ratio = float((data == 0).float().mean().item())
            if zero_ratio > 0.25:
                corrupt_tensors.append(f"{name}(zero={zero_ratio:.0%})")
    if corrupt_tensors:
        safetensors_file = os.path.join(whisper_path, "model.safetensors")
        try:
            if os.path.isfile(safetensors_file):
                os.remove(safetensors_file)
        except OSError:
            pass
        sample = ", ".join(corrupt_tensors[:4])
        raise RuntimeError(
            f"Corrupted whisper-small model detected ({sample}); "
            "removed damaged weight file so engine repair can re-download it."
        )


def _select_prompt_audio(ref_audio_np, sr, max_prompt_sec=10.0):
    """从参考干声中挑选最稳定活跃的 <=10s 片段作为 DiT 上下文声学提示，
    将 30s 训练上下文中的目标生成窗口从 ~5s 扩大到 ~20s，减少句中切分接缝并提速。"""
    import librosa
    import numpy as np

    max_len = int(sr * max_prompt_sec)
    if len(ref_audio_np) <= max_len:
        return ref_audio_np

    trimmed, _ = librosa.effects.trim(ref_audio_np, top_db=32)
    if len(trimmed) >= int(sr * 3.0):
        ref_audio_np = trimmed
    if len(ref_audio_np) <= max_len:
        return ref_audio_np

    frame_len = max(1, int(sr * 0.05))
    n_frames = len(ref_audio_np) // frame_len
    win_frames = max(1, int(max_prompt_sec / 0.05))
    if n_frames <= win_frames:
        return ref_audio_np[:max_len]

    frames = ref_audio_np[:n_frames * frame_len].reshape(n_frames, frame_len)
    f_rms = np.sqrt(np.mean(frames.astype(np.float64) ** 2, axis=1) + 1e-12)
    f_db = 20.0 * np.log10(f_rms)
    active_thresh = float(np.percentile(f_db, 75)) - 18.0
    active_vals = f_db[f_db > active_thresh]
    target_med_db = float(np.median(active_vals)) if len(active_vals) > 0 else float(np.median(f_db))

    best_score = -1e9
    best_start = 0
    for s in range(0, n_frames - win_frames + 1, 5):
        w = f_db[s:s + win_frames]
        active_ratio = float(np.mean(w > active_thresh))
        w_active = w[w > active_thresh]
        med = float(np.median(w_active)) if len(w_active) > 0 else float(np.median(w))
        level_penalty = abs(med - target_med_db)
        edge_db = 0.5 * float(np.mean(w[:4]) + np.mean(w[-4:]))
        score = active_ratio * 24.0 - level_penalty * 0.8 + 0.1 * edge_db
        if score > best_score:
            best_score = score
            best_start = s * frame_len

    seg = ref_audio_np[best_start:best_start + max_len].copy()
    fade = int(sr * 0.015)
    if len(seg) > 2 * fade and fade > 0:
        seg[:fade] *= np.linspace(0.0, 1.0, fade, dtype=seg.dtype)
        seg[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=seg.dtype)
    return seg


def _apply_source_envelope(src_audio_np, out_audio_np, sr):
    """按源干声的音节级能量包络抑制换气口、弱音尾音与停顿间隙里的幻听杂音，
    同时保持正常演唱字头与辅音（rel_src >= -10 dB）零衰减。"""
    import numpy as np

    if len(out_audio_np) == 0 or len(src_audio_np) == 0:
        return out_audio_np

    hop = 256
    win = max(512, int(round(sr * 0.046)))  # ~46ms 音节窗，不吞短促辅音

    def _rms_db(x):
        pad = np.pad(x.astype(np.float64), (win // 2, win // 2), mode="reflect")
        csum = np.cumsum(np.insert(pad * pad, 0, 0.0))
        starts = np.arange(0, len(x), hop)
        ends = np.minimum(starts + win, len(pad))
        means = (csum[ends] - csum[starts]) / np.maximum(1, ends - starts)
        return 10.0 * np.log10(np.maximum(means, 1e-12))

    src_db_raw = _rms_db(src_audio_np)
    out_db = _rms_db(out_audio_np)
    if len(src_db_raw) < 2 or len(out_db) < 2:
        return out_audio_np

    src_db = np.interp(
        np.linspace(0.0, 1.0, len(out_db)),
        np.linspace(0.0, 1.0, len(src_db_raw)),
        src_db_raw,
    )

    src_ref = float(np.percentile(src_db, 85))
    out_ref = float(np.percentile(out_db, 85))
    rel_src = src_db - src_ref
    rel_out = out_db - out_ref

    gain_db = np.zeros_like(out_db)
    quiet_mask = rel_src < -6.0
    if np.any(quiet_mask):
        allowed_rel_out = rel_src + 1.5
        excess = np.maximum(0.0, rel_out - allowed_rel_out)
        blend = np.clip((-6.0 - rel_src) / 8.0, 0.0, 1.0)
        gain_db -= blend * excess

    deep_blend = np.maximum(
        np.clip((-28.0 - rel_src) / 8.0, 0.0, 1.0),
        np.clip((-46.0 - src_db) / 8.0, 0.0, 1.0),
    )
    gain_db -= deep_blend * 18.0
    gain_db = np.clip(gain_db, -48.0, 0.0)

    # ~30ms 高斯平滑，避免包络调制产生咔哒声或颤音感
    sigma = 5.0
    radius = int(3 * sigma)
    kx = np.arange(-radius, radius + 1, dtype=np.float64)
    kernel = np.exp(-0.5 * (kx / sigma) ** 2)
    kernel /= np.sum(kernel)
    padded_gain = np.pad(gain_db, (radius, radius), mode="edge")
    gain_db_smooth = np.convolve(padded_gain, kernel, mode="valid")

    gain_frames = 10.0 ** (gain_db_smooth / 20.0)
    sample_gain = np.interp(
        np.arange(len(out_audio_np)),
        np.arange(len(gain_frames)) * hop,
        gain_frames,
    ).astype(np.float32)

    out = (out_audio_np * sample_gain).astype(np.float32)
    peak = float(np.max(np.abs(out)))
    if peak > 0.98:
        out = out * (0.98 / peak)
    return out


def _encode_mp3_bytes(wave_np, sr):
    import numpy as np
    from pydub import AudioSegment

    clipped = np.clip(wave_np, -1.0, 1.0)
    wave_int16 = (clipped * 32767.0).astype(np.int16)
    return AudioSegment(
        wave_int16.tobytes(),
        frame_rate=sr,
        sample_width=wave_int16.dtype.itemsize,
        channels=1,
    ).export(format="mp3", bitrate="320k").read()


class Inference:
    """语音转换推理引擎。

    用法::

        import torch
        inf = Inference(
            model_dir="/path/to/models",
            device=torch.device("cuda"),  # 或 mps / cpu
            fp16=True,
        )
        inf.load_models()
        for mp3_bytes, final in inf.voice_conversion(src, tgt, ...):
            ...
    """

    def __init__(
        self,
        model_dir,
        device,
        fp16=True,
        overlap_frame_len=16,
        app_dir="/app",
    ):
        self.model_dir = model_dir
        self.device = device  # torch.device
        self.fp16 = fp16
        self.overlap_frame_len = overlap_frame_len
        self.app_dir = app_dir

    # ── 模型加载 ──────────────────────────────────────────────────────────────

    def load_models(self):
        import sys, os, yaml, torch

        sys.path.insert(0, self.app_dir)
        os.chdir(self.app_dir)

        # DiT
        from modules.commons import build_model, load_checkpoint, recursive_munch

        dit_config_path = os.path.join(
            self.model_dir, "seed-vc", "config_dit_mel_seed_uvit_whisper_base_f0_44k.yml"
        )
        dit_ckpt_path = os.path.join(
            self.model_dir,
            "seed-vc",
            "DiT_seed_v2_uvit_whisper_base_f0_44k_bigvgan_pruned_ft_ema_v2.pth",
        )

        config = yaml.safe_load(open(dit_config_path))
        params = recursive_munch(config["model_params"])
        params.dit_type = "DiT"
        model = build_model(params, stage="DiT")

        self.hop_length = config["preprocess_params"]["spect_params"]["hop_length"]
        self.sr = config["preprocess_params"]["sr"]

        model, _, _, _ = load_checkpoint(
            model, None, dit_ckpt_path, load_only_params=True, ignore_modules=[], is_distributed=False
        )
        for key in model:
            model[key].eval().to(self.device)
        model.cfm.estimator.setup_caches(max_batch_size=1, max_seq_length=8192)
        self.model_f0 = model

        # CAMPPlus
        from modules.campplus.DTDNN import CAMPPlus

        self.campplus_model = CAMPPlus(feat_dim=80, embedding_size=192)
        self.campplus_model.load_state_dict(
            torch.load(os.path.join(self.model_dir, "campplus", "campplus_cn_common.bin"), map_location="cpu")
        )
        self.campplus_model.eval().to(self.device)

        # BigVGAN
        from modules.bigvgan import bigvgan

        vocoder = bigvgan.BigVGAN.from_pretrained(
            os.path.join(self.model_dir, "bigvgan"), use_cuda_kernel=False,
            local_files_only=True,
        )
        vocoder.remove_weight_norm()
        self.vocoder_fn = vocoder.eval().to(self.device)

        # Whisper
        from transformers import AutoFeatureExtractor, WhisperModel

        whisper_path = os.path.join(self.model_dir, "whisper-small")
        # MPS 上 fp16 attention 在某些 sequence 上出 NaN，CFM 下游放大成静音；
        # cuda 上 fp16 一直没事，所以仅 cuda 走 fp16，其他走 fp32。
        whisper_dtype = torch.float16 if self.device.type == "cuda" else torch.float32
        whisper_model = WhisperModel.from_pretrained(
            whisper_path, torch_dtype=whisper_dtype,
            local_files_only=True,
        ).to(self.device)
        _verify_whisper_encoder(whisper_model, whisper_path)
        del whisper_model.decoder
        whisper_feature_extractor = AutoFeatureExtractor.from_pretrained(
            whisper_path, local_files_only=True)

        def semantic_fn(waves_16k):
            ori_inputs = whisper_feature_extractor(
                [waves_16k.squeeze(0).cpu().numpy()],
                return_tensors="pt", return_attention_mask=True
            )
            ori_input_features = whisper_model._mask_input_features(
                ori_inputs.input_features, attention_mask=ori_inputs.attention_mask
            ).to(self.device)
            with torch.no_grad():
                ori_outputs = whisper_model.encoder(
                    ori_input_features.to(whisper_model.encoder.dtype),
                    head_mask=None, output_attentions=False,
                    output_hidden_states=False, return_dict=True)
            S_ori = ori_outputs.last_hidden_state.to(torch.float32)
            S_ori = S_ori[:, :waves_16k.size(-1) // 320 + 1]
            return S_ori

        self.semantic_fn = semantic_fn

        # Mel spectrogram
        from modules.audio import mel_spectrogram

        spect = config["preprocess_params"]["spect_params"]
        self.mel_fn_args = {
            "n_fft": spect["n_fft"],
            "win_size": spect["win_length"],
            "hop_size": spect["hop_length"],
            "num_mels": spect["n_mels"],
            "sampling_rate": self.sr,
            "fmin": spect.get("fmin", 0),
            "fmax": None if spect.get("fmax", "None") == "None" else 8000,
            "center": False,
        }
        self.to_mel = lambda x: mel_spectrogram(x, **self.mel_fn_args)

        # RMVPE
        from modules.rmvpe import RMVPE

        rmvpe = RMVPE(os.path.join(self.model_dir, "rmvpe", "rmvpe.pt"), is_half=False, device=self.device)
        self.f0_fn = rmvpe.infer_from_audio

        self.max_context_window = self.sr // self.hop_length * 30
        self.overlap_wave_len = self.overlap_frame_len * self.hop_length

        print(f"All models loaded. device={self.device}, sr={self.sr}")

    # ── 音色转换推理 ──────────────────────────────────────────────────────────

    def voice_conversion(self, source, target, diffusion_steps, length_adjust,
                         inference_cfg_rate, auto_f0_adjust, pitch_shift,
                         use_fp16=None):
        import torch, torchaudio, librosa, numpy as np

        torch.set_grad_enabled(False)

        inference_module = self.model_f0
        mel_fn = self.to_mel
        requested_amp = self.fp16 if use_fp16 is None else bool(use_fp16)
        use_amp = requested_amp and self.device.type == "cuda"

        source_np = librosa.load(source, sr=self.sr)[0]
        ref_full_np = librosa.load(target, sr=self.sr)[0][:self.sr * 25]
        ref_prompt_np = _select_prompt_audio(ref_full_np, self.sr, max_prompt_sec=10.0)

        source_audio = torch.tensor(source_np).unsqueeze(0).float().to(self.device)
        ref_full_audio = torch.tensor(ref_full_np).unsqueeze(0).float().to(self.device)
        ref_prompt_audio = torch.tensor(ref_prompt_np).unsqueeze(0).float().to(self.device)

        ref_full_waves_16k = torchaudio.functional.resample(ref_full_audio, self.sr, 16000)
        ori_waves_16k = torchaudio.functional.resample(ref_prompt_audio, self.sr, 16000)
        converted_waves_16k = torchaudio.functional.resample(source_audio, self.sr, 16000)

        # Semantic features: >30s 时每段取完整 30s 上下文窗口，避免短尾段被大量零填充拉偏注意力与音量
        win_16k = 16000 * 30
        total_16k = converted_waves_16k.size(-1)
        if total_16k <= win_16k:
            S_alt = self.semantic_fn(converted_waves_16k)
        else:
            overlapping_time = 5
            step_16k = 16000 * (30 - overlapping_time)
            S_alt_list = []
            traversed_samples = 0
            traversed_frames = 0
            while traversed_samples < total_16k:
                if traversed_samples == 0:
                    chunk = converted_waves_16k[:, :win_16k]
                    S_chunk = self.semantic_fn(chunk)
                    S_alt_list.append(S_chunk)
                    traversed_samples = win_16k
                    traversed_frames += S_chunk.size(1)
                else:
                    chunk_end = min(total_16k, traversed_samples + step_16k)
                    raw_start = max(0, chunk_end - win_16k)
                    chunk_start = (raw_start // 320) * 320
                    chunk = converted_waves_16k[:, chunk_start:chunk_end]
                    S_chunk = self.semantic_fn(chunk)
                    skip_frames = max(0, traversed_frames - (chunk_start // 320))
                    S_tail = S_chunk[:, skip_frames:]
                    S_alt_list.append(S_tail)
                    traversed_samples = chunk_end
                    traversed_frames += S_tail.size(1)
            S_alt = torch.cat(S_alt_list, dim=1)
            expected_frames = total_16k // 320 + 1
            if S_alt.size(1) > expected_frames:
                S_alt = S_alt[:, :expected_frames]

        S_ori = self.semantic_fn(ori_waves_16k)

        mel = mel_fn(source_audio.to(self.device).float())
        mel2 = mel_fn(ref_prompt_audio.to(self.device).float())

        target_lengths = torch.LongTensor([int(mel.size(2) * length_adjust)]).to(mel.device)
        target2_lengths = torch.LongTensor([mel2.size(2)]).to(mel2.device)

        # 全局音色向量使用完整 <=25s 参考音频，更稳定
        feat2 = torchaudio.compliance.kaldi.fbank(
            ref_full_waves_16k, num_mel_bins=80, dither=0, sample_frequency=16000)
        feat2 = feat2 - feat2.mean(dim=0, keepdim=True)
        style2 = self.campplus_model(feat2.unsqueeze(0))

        F0_full_ori = self.f0_fn(ref_full_waves_16k[0], thred=0.05)
        F0_ori = self.f0_fn(ori_waves_16k[0], thred=0.05)
        F0_alt_np = self.f0_fn(converted_waves_16k[0], thred=0.05)

        # 对深静音/底噪帧清零虚假基频，防止无声换气间隙被赋予音高唱出怪声
        src16_np = converted_waves_16k[0].detach().cpu().numpy()
        hop16 = 160
        win16 = 480
        pad16 = np.pad(src16_np.astype(np.float64), (win16 // 2, win16 // 2), mode="reflect")
        csum16 = np.cumsum(np.insert(pad16 * pad16, 0, 0.0))
        starts16 = np.arange(len(F0_alt_np)) * hop16
        ends16 = np.minimum(starts16 + win16, len(pad16))
        f_rms16 = np.sqrt((csum16[ends16] - csum16[starts16]) / np.maximum(1, ends16 - starts16) + 1e-12)
        if len(f_rms16) > 0:
            f_db16 = 20.0 * np.log10(f_rms16)
            f0_floor_db = min(-45.0, float(np.percentile(f_db16, 90)) - 30.0)
            F0_alt_np = F0_alt_np.copy()
            F0_alt_np[f_db16 < f0_floor_db] = 0.0

        # RMVPE 返回 numpy float64；MPS 不支持 float64，必须显式转 float32
        F0_full_ori_t = torch.from_numpy(F0_full_ori).float().to(self.device)[None]
        F0_ori = torch.from_numpy(F0_ori).float().to(self.device)[None]
        F0_alt = torch.from_numpy(F0_alt_np).float().to(self.device)[None]

        voiced_F0_ori = F0_full_ori_t[F0_full_ori_t > 1]
        voiced_F0_alt = F0_alt[F0_alt > 1]

        log_f0_alt = torch.log(F0_alt + 1e-5)
        shifted_log_f0_alt = log_f0_alt.clone()
        if auto_f0_adjust and voiced_F0_ori.numel() > 0 and voiced_F0_alt.numel() > 0:
            median_log_f0_ori = torch.median(torch.log(voiced_F0_ori + 1e-5))
            median_log_f0_alt = torch.median(torch.log(voiced_F0_alt + 1e-5))
            shifted_log_f0_alt[F0_alt > 1] = log_f0_alt[F0_alt > 1] - median_log_f0_alt + median_log_f0_ori
        shifted_f0_alt = torch.exp(shifted_log_f0_alt)
        if pitch_shift != 0:
            shifted_f0_alt[F0_alt > 1] = adjust_f0_semitones(shifted_f0_alt[F0_alt > 1], pitch_shift)

        cond, _, codes, commitment_loss, codebook_loss = inference_module.length_regulator(
            S_alt, ylens=target_lengths, n_quantizers=3, f0=shifted_f0_alt)
        prompt_condition, _, codes, commitment_loss, codebook_loss = inference_module.length_regulator(
            S_ori, ylens=target2_lengths, n_quantizers=3, f0=F0_ori)

        max_source_window = max(64, self.max_context_window - mel2.size(2))
        overlap_frames = max(self.overlap_frame_len, 24) if max_source_window > 96 else self.overlap_frame_len
        overlap_wave_len = overlap_frames * self.hop_length

        if len(f_rms16) > 1 and cond.size(1) > 1:
            cond_energy = np.interp(
                np.linspace(0.0, 1.0, cond.size(1)),
                np.linspace(0.0, 1.0, len(f_rms16)),
                f_rms16,
            )
        else:
            cond_energy = np.zeros(cond.size(1), dtype=np.float64)

        processed_frames = 0
        generated_wave_chunks = []
        previous_chunk = None

        while processed_frames < cond.size(1):
            rem_frames = cond.size(1) - processed_frames
            if rem_frames <= max_source_window:
                cur_window = rem_frames
                is_last_chunk = True
            else:
                is_last_chunk = False
                # 在窗口后 40% 区间寻找气口/停顿低能量处切分，避免在拖长音字腹硬切
                min_win = max(overlap_frames * 3, int(max_source_window * 0.60))
                if min_win < max_source_window:
                    csum_e = np.cumsum(np.insert(cond_energy, 0, 0.0))
                    cand_ends = np.arange(min_win, max_source_window + 1)
                    ov_ends = processed_frames + cand_ends
                    ov_starts = ov_ends - overlap_frames
                    win_energies = csum_e[ov_ends] - csum_e[ov_starts]
                    cur_window = int(cand_ends[int(np.argmin(win_energies))])
                else:
                    cur_window = max_source_window

            chunk_cond = cond[:, processed_frames:processed_frames + cur_window]
            cat_condition = torch.cat([prompt_condition, chunk_cond], dim=1)

            if use_amp:
                with torch.autocast(device_type="cuda", dtype=torch.float16):
                    vc_target = inference_module.cfm.inference(
                        cat_condition,
                        torch.LongTensor([cat_condition.size(1)]).to(mel2.device),
                        mel2, style2, None, diffusion_steps,
                        inference_cfg_rate=inference_cfg_rate)
                    vc_target = vc_target[:, :, mel2.size(-1):]
            else:
                vc_target = inference_module.cfm.inference(
                    cat_condition,
                    torch.LongTensor([cat_condition.size(1)]).to(mel2.device),
                    mel2, style2, None, diffusion_steps,
                    inference_cfg_rate=inference_cfg_rate)
                vc_target = vc_target[:, :, mel2.size(-1):]

            vc_wave = self.vocoder_fn(vc_target.float().clone()).squeeze().cpu()
            if vc_wave.ndim == 1:
                vc_wave = vc_wave.unsqueeze(0)

            if previous_chunk is None:
                if is_last_chunk:
                    output_wave = vc_wave[0].cpu().numpy()
                    generated_wave_chunks.append(output_wave)
                    final_wave = _apply_source_envelope(source_np, np.concatenate(generated_wave_chunks), self.sr)
                    mp3_bytes = _encode_mp3_bytes(final_wave, self.sr)
                    yield mp3_bytes, (self.sr, final_wave)
                    break
                output_wave = vc_wave[0, :-overlap_wave_len].cpu().numpy()
                generated_wave_chunks.append(output_wave)
                previous_chunk = vc_wave[0, -overlap_wave_len:]
                processed_frames += vc_target.size(2) - overlap_frames
                mp3_bytes = _encode_mp3_bytes(output_wave, self.sr)
                yield mp3_bytes, None
            elif is_last_chunk:
                output_wave = crossfade(previous_chunk.cpu().numpy(), vc_wave[0].cpu().numpy(), overlap_wave_len)
                generated_wave_chunks.append(output_wave)
                final_wave = _apply_source_envelope(source_np, np.concatenate(generated_wave_chunks), self.sr)
                last_len = len(output_wave)
                mp3_bytes = _encode_mp3_bytes(final_wave[-last_len:] if last_len > 0 else final_wave, self.sr)
                yield mp3_bytes, (self.sr, final_wave)
                break
            else:
                output_wave = crossfade(previous_chunk.cpu().numpy(), vc_wave[0, :-overlap_wave_len].cpu().numpy(), overlap_wave_len)
                generated_wave_chunks.append(output_wave)
                previous_chunk = vc_wave[0, -overlap_wave_len:]
                processed_frames += vc_target.size(2) - overlap_frames
                mp3_bytes = _encode_mp3_bytes(output_wave, self.sr)
                yield mp3_bytes, None
