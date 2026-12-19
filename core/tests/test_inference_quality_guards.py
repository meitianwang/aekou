"""回归守护测试：模型二进制零洞检测、Whisper 编码器权重自检、参考提示窗选择与换气静音包络抑制。"""

import json
import os
import struct

import numpy as np
import pytest
import torch

from inference import _apply_source_envelope, _select_prompt_audio, _verify_whisper_encoder
from verify_models import check_binary_integrity


def _write_fake_safetensors(path, tensor_bytes, tensor_name="encoder.layers.4.self_attn.q_proj.weight"):
    header = {
        tensor_name: {
            "dtype": "F32",
            "shape": [len(tensor_bytes) // 4],
            "data_offsets": [0, len(tensor_bytes)],
        }
    }
    hdr_bytes = json.dumps(header).encode("utf-8")
    with open(path, "wb") as f:
        f.write(struct.pack("<Q", len(hdr_bytes)))
        f.write(hdr_bytes)
        f.write(tensor_bytes)


def test_check_binary_integrity_rejects_zero_holed_safetensors(tmp_path):
    bad = tmp_path / "model.safetensors"
    # 3 blocks of 64KB: 2 blocks zeroed (66% zero holes)
    payload = os.urandom(65536) + (b"\x00" * 65536 * 2)
    _write_fake_safetensors(bad, payload)
    ok, reason = check_binary_integrity(str(bad), "deadbeef")
    assert not ok
    assert "zero-filled" in reason

    good = tmp_path / "good.safetensors"
    rng = np.random.default_rng(42)
    good_payload = rng.standard_normal(65536, dtype=np.float32).tobytes()
    _write_fake_safetensors(good, good_payload)
    ok2, reason2 = check_binary_integrity(str(good), "deadbeef")
    assert ok2, reason2


def test_check_binary_integrity_validates_demucs_hash_prefix(tmp_path):
    th = tmp_path / "04573f0d-f3cf25b2.th"
    th.write_bytes(b"not-a-zip-just-raw")
    ok, reason = check_binary_integrity(str(th), "cef7ea9aa7740b55")
    assert not ok
    assert "f3cf25b2" in reason

    ok2, _ = check_binary_integrity(str(th), "f3cf25b222c4eed7")
    assert ok2


def test_verify_whisper_encoder_removes_corrupt_safetensors(tmp_path):
    st_file = tmp_path / "model.safetensors"
    st_file.write_bytes(b"corrupt")

    class DummyEncoder(torch.nn.Module):
        def __init__(self):
            super().__init__()
            self.proj = torch.nn.Linear(64, 64)
            with torch.no_grad():
                self.proj.weight.zero_()

    class DummyWhisper:
        def __init__(self):
            self.encoder = DummyEncoder()

    with pytest.raises(RuntimeError, match="Corrupted whisper-small"):
        _verify_whisper_encoder(DummyWhisper(), str(tmp_path))
    assert not st_file.exists()


def test_select_prompt_audio_caps_to_10s_and_skips_silence():
    sr = 16000
    rng = np.random.default_rng(7)
    silence = np.zeros(sr * 6, dtype=np.float32)
    singing = (0.15 * np.sin(2 * np.pi * 220 * np.arange(sr * 14) / sr)
               + 0.01 * rng.standard_normal(sr * 14)).astype(np.float32)
    full = np.concatenate([silence, singing, silence])
    seg = _select_prompt_audio(full, sr, max_prompt_sec=10.0)
    assert len(seg) == sr * 10
    assert float(np.sqrt(np.mean(seg ** 2))) > 0.08


def test_apply_source_envelope_suppresses_phantom_gap_noise_without_eating_singing():
    sr = 44100
    t = np.arange(sr * 3, dtype=np.float32) / sr
    # 0..1s active singing (-14 dB), 1..2s quiet breath gap (-42 dB), 2..3s active singing
    src = np.sin(2 * np.pi * 220 * t).astype(np.float32) * 0.25
    src[sr:2 * sr] *= 0.03  # quiet gap

    # Simulated DiT output with loud phantom vocalization during 1..2s gap
    out = np.sin(2 * np.pi * 150 * t).astype(np.float32) * 0.25
    cleaned = _apply_source_envelope(src, out, sr)

    active_before = float(np.sqrt(np.mean(out[int(0.2 * sr):int(0.8 * sr)] ** 2)))
    active_after = float(np.sqrt(np.mean(cleaned[int(0.2 * sr):int(0.8 * sr)] ** 2)))
    gap_before = float(np.sqrt(np.mean(out[int(1.2 * sr):int(1.8 * sr)] ** 2)))
    gap_after = float(np.sqrt(np.mean(cleaned[int(1.2 * sr):int(1.8 * sr)] ** 2)))

    # Active singing remains untouched
    assert abs(active_after - active_before) / active_before < 0.02
    # Phantom gap burst is attenuated by > 20 dB (10x)
    assert gap_after < gap_before * 0.10
