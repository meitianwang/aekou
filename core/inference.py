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
        from pydub import AudioSegment

        torch.set_grad_enabled(False)

        inference_module = self.model_f0
        mel_fn = self.to_mel
        requested_amp = self.fp16 if use_fp16 is None else bool(use_fp16)
        use_amp = requested_amp and self.device.type == "cuda"

        source_audio = librosa.load(source, sr=self.sr)[0]
        ref_audio = librosa.load(target, sr=self.sr)[0]

        source_audio = torch.tensor(source_audio).unsqueeze(0).float().to(self.device)
        ref_audio = torch.tensor(ref_audio[:self.sr * 25]).unsqueeze(0).float().to(self.device)

        ref_waves_16k = torchaudio.functional.resample(ref_audio, self.sr, 16000)
        converted_waves_16k = torchaudio.functional.resample(source_audio, self.sr, 16000)

        # Semantic features (chunked for long audio)
        if converted_waves_16k.size(-1) <= 16000 * 30:
            S_alt = self.semantic_fn(converted_waves_16k)
        else:
            overlapping_time = 5
            S_alt_list = []
            buffer = None
            traversed_time = 0
            while traversed_time < converted_waves_16k.size(-1):
                if buffer is None:
                    chunk = converted_waves_16k[:, traversed_time:traversed_time + 16000 * 30]
                else:
                    chunk = torch.cat([buffer, converted_waves_16k[:, traversed_time:traversed_time + 16000 * (30 - overlapping_time)]], dim=-1)
                S_alt = self.semantic_fn(chunk)
                if traversed_time == 0:
                    S_alt_list.append(S_alt)
                else:
                    S_alt_list.append(S_alt[:, 50 * overlapping_time:])
                buffer = chunk[:, -16000 * overlapping_time:]
                traversed_time += 30 * 16000 if traversed_time == 0 else chunk.size(-1) - 16000 * overlapping_time
            S_alt = torch.cat(S_alt_list, dim=1)

        ori_waves_16k = torchaudio.functional.resample(ref_audio, self.sr, 16000)
        S_ori = self.semantic_fn(ori_waves_16k)

        mel = mel_fn(source_audio.to(self.device).float())
        mel2 = mel_fn(ref_audio.to(self.device).float())

        target_lengths = torch.LongTensor([int(mel.size(2) * length_adjust)]).to(mel.device)
        target2_lengths = torch.LongTensor([mel2.size(2)]).to(mel2.device)

        feat2 = torchaudio.compliance.kaldi.fbank(
            ref_waves_16k, num_mel_bins=80, dither=0, sample_frequency=16000)
        feat2 = feat2 - feat2.mean(dim=0, keepdim=True)
        style2 = self.campplus_model(feat2.unsqueeze(0))

        F0_ori = self.f0_fn(ref_waves_16k[0], thred=0.03)
        F0_alt = self.f0_fn(converted_waves_16k[0], thred=0.03)

        # RMVPE 返回 numpy float64；MPS 不支持 float64，必须显式转 float32
        # 显式使用 float32，避免非 CUDA 设备上的隐式 float64。
        F0_ori = torch.from_numpy(F0_ori).float().to(self.device)[None]
        F0_alt = torch.from_numpy(F0_alt).float().to(self.device)[None]

        voiced_F0_ori = F0_ori[F0_ori > 1]
        voiced_F0_alt = F0_alt[F0_alt > 1]

        log_f0_alt = torch.log(F0_alt + 1e-5)
        voiced_log_f0_ori = torch.log(voiced_F0_ori + 1e-5)
        voiced_log_f0_alt = torch.log(voiced_F0_alt + 1e-5)
        median_log_f0_ori = torch.median(voiced_log_f0_ori)
        median_log_f0_alt = torch.median(voiced_log_f0_alt)

        shifted_log_f0_alt = log_f0_alt.clone()
        if auto_f0_adjust:
            shifted_log_f0_alt[F0_alt > 1] = log_f0_alt[F0_alt > 1] - median_log_f0_alt + median_log_f0_ori
        shifted_f0_alt = torch.exp(shifted_log_f0_alt)
        if pitch_shift != 0:
            shifted_f0_alt[F0_alt > 1] = adjust_f0_semitones(shifted_f0_alt[F0_alt > 1], pitch_shift)

        cond, _, codes, commitment_loss, codebook_loss = inference_module.length_regulator(
            S_alt, ylens=target_lengths, n_quantizers=3, f0=shifted_f0_alt)
        prompt_condition, _, codes, commitment_loss, codebook_loss = inference_module.length_regulator(
            S_ori, ylens=target2_lengths, n_quantizers=3, f0=F0_ori)

        max_source_window = self.max_context_window - mel2.size(2)
        processed_frames = 0
        generated_wave_chunks = []
        previous_chunk = None

        while processed_frames < cond.size(1):
            chunk_cond = cond[:, processed_frames:processed_frames + max_source_window]
            is_last_chunk = processed_frames + max_source_window >= cond.size(1)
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

            vc_wave = self.vocoder_fn(vc_target.float()).squeeze().cpu()
            if vc_wave.ndim == 1:
                vc_wave = vc_wave.unsqueeze(0)

            if processed_frames == 0:
                if is_last_chunk:
                    output_wave = vc_wave[0].cpu().numpy()
                    generated_wave_chunks.append(output_wave)
                    output_wave_int16 = (output_wave * 32768.0).astype(np.int16)
                    mp3_bytes = AudioSegment(
                        output_wave_int16.tobytes(), frame_rate=self.sr,
                        sample_width=output_wave_int16.dtype.itemsize, channels=1
                    ).export(format="mp3", bitrate="320k").read()
                    yield mp3_bytes, (self.sr, np.concatenate(generated_wave_chunks))
                    break
                output_wave = vc_wave[0, :-self.overlap_wave_len].cpu().numpy()
                generated_wave_chunks.append(output_wave)
                previous_chunk = vc_wave[0, -self.overlap_wave_len:]
                processed_frames += vc_target.size(2) - self.overlap_frame_len
                output_wave_int16 = (output_wave * 32768.0).astype(np.int16)
                mp3_bytes = AudioSegment(
                    output_wave_int16.tobytes(), frame_rate=self.sr,
                    sample_width=output_wave_int16.dtype.itemsize, channels=1
                ).export(format="mp3", bitrate="320k").read()
                yield mp3_bytes, None
            elif is_last_chunk:
                output_wave = crossfade(previous_chunk.cpu().numpy(), vc_wave[0].cpu().numpy(), self.overlap_wave_len)
                generated_wave_chunks.append(output_wave)
                output_wave_int16 = (output_wave * 32768.0).astype(np.int16)
                mp3_bytes = AudioSegment(
                    output_wave_int16.tobytes(), frame_rate=self.sr,
                    sample_width=output_wave_int16.dtype.itemsize, channels=1
                ).export(format="mp3", bitrate="320k").read()
                yield mp3_bytes, (self.sr, np.concatenate(generated_wave_chunks))
                break
            else:
                output_wave = crossfade(previous_chunk.cpu().numpy(), vc_wave[0, :-self.overlap_wave_len].cpu().numpy(), self.overlap_wave_len)
                generated_wave_chunks.append(output_wave)
                previous_chunk = vc_wave[0, -self.overlap_wave_len:]
                processed_frames += vc_target.size(2) - self.overlap_frame_len
                output_wave_int16 = (output_wave * 32768.0).astype(np.int16)
                mp3_bytes = AudioSegment(
                    output_wave_int16.tobytes(), frame_rate=self.sr,
                    sample_width=output_wave_int16.dtype.itemsize, channels=1
                ).export(format="mp3", bitrate="320k").read()
                yield mp3_bytes, None
