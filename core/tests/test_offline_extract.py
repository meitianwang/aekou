import json

from fastapi.testclient import TestClient


class _FakeInference:
    class _Device:
        type = "cpu"

    def __init__(self):
        self.model_dir = "/tmp/aekou-test-models"
        self.device = self._Device()
        self.sr = 44100
        self.fp16 = False


def test_local_media_extract_uses_ffmpeg_without_network(tmp_path):
    import numpy as np
    import soundfile as sf
    from endpoints import build_app

    source = tmp_path / "source.wav"
    output_dir = tmp_path / "output"
    sf.write(source, np.zeros(4410, dtype=np.float32), 44100)
    app = build_app(_FakeInference(), allow_path_output=True)

    with TestClient(app) as client:
        with source.open("rb") as file:
            response = client.post(
                "/extract",
                files={"source_file": ("source.wav", file, "audio/wav")},
                data={"title": "Local fixture", "output_mode": "path",
                      "output_dir": str(output_dir)},
            )
    assert response.status_code == 200
    events = [json.loads(line[6:]) for line in response.text.splitlines()
              if line.startswith("data: ")]
    done = next(event for event in events if event.get("type") == "done")
    assert done["title"] == "Local fixture"
    assert done["author"] == "Local import"
    assert (output_dir / done["path"].split("/")[-1]).is_file()
