"""单元测试：离线歌词时间戳解析、幻听过滤、重叠去重与静音分块。"""

import numpy as np

from embedded_engine import (
    _dedupe_segments,
    _is_hallucination,
    _parse_whisper_timestamped_text,
    _split_audio_chunks,
)


def test_parse_whisper_paired_timestamps():
    decoded = (
        "<|startofprev|> 以下是简体中文歌词"
        "<|startoftranscript|><|zh|><|transcribe|>"
        "<|0.00|>还记得多年前 跟你手牵手<|3.32|>"
        "<|3.32|>你都害羞得不敢抬头<|6.44|>"
        "<|6.80|>只是傻傻地看着天上的星星<|9.76|>"
    )
    segs = _parse_whisper_timestamped_text(decoded, offset_sec=10.0, chunk_dur_sec=12.0)
    assert segs == [
        {"start_ms": 10000, "end_ms": 13320, "text": "还记得多年前 跟你手牵手"},
        {"start_ms": 13320, "end_ms": 16440, "text": "你都害羞得不敢抬头"},
        {"start_ms": 16800, "end_ms": 19760, "text": "只是傻傻地看着天上的星星"},
    ]


def test_parse_whisper_single_boundary_timestamps():
    decoded = "<|startoftranscript|><|zh|><|transcribe|><|0.00|>第一句<|4.00|>第二句<|8.50|>"
    segs = _parse_whisper_timestamped_text(decoded, offset_sec=0.0, chunk_dur_sec=10.0)
    assert segs == [
        {"start_ms": 0, "end_ms": 4000, "text": "第一句"},
        {"start_ms": 4000, "end_ms": 8500, "text": "第二句"},
    ]


def test_parse_whisper_filters_hallucinations():
    assert _is_hallucination("Thanks for watching!")
    assert _is_hallucination("Thank you for watching.")
    assert _is_hallucination("字幕由Amara.org社区提供")
    assert _is_hallucination("♪ ♪")
    assert not _is_hallucination("还记得多年前")

    decoded = "<|startoftranscript|><|en|><|transcribe|><|0.00|> Thanks for watching!<|14.32|>"
    assert _parse_whisper_timestamped_text(decoded, chunk_dur_sec=14.32) == []


def test_dedupe_segments_drops_duplicates_and_clamps_overlap():
    segs = [
        {"start_ms": 0, "end_ms": 5000, "text": "第一句"},
        {"start_ms": 1200, "end_ms": 5200, "text": "第一句"},
        {"start_ms": 4500, "end_ms": 8000, "text": "第二句"},
    ]
    deduped = _dedupe_segments(segs)
    assert deduped == [
        {"start_ms": 0, "end_ms": 4500, "text": "第一句"},
        {"start_ms": 4500, "end_ms": 8000, "text": "第二句"},
    ]


def test_split_audio_chunks_prefers_quiet_tail():
    sr = 16000
    # 40s audio with a quiet gap around 25s
    audio = np.ones(40 * sr, dtype=np.float32) * 0.5
    audio[int(24.8 * sr) : int(25.4 * sr)] = 0.001
    chunks = _split_audio_chunks(audio, sr, max_sec=28.0, min_sec=12.0, search_tail_sec=5.0)
    assert len(chunks) == 2
    assert chunks[0][0] == 0.0
    cut_sec = chunks[1][0]
    assert 24.7 <= cut_sec <= 25.5
