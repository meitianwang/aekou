"""[P2] SSE 协议版本回归锚点。

protocol_version 是 app 端版本握手的依据（app 侧
InferenceApi.minProtocolVersion 与此对齐），不允许静默回退。
"""

from fastapi.testclient import TestClient


class _FakeInference:
    class _Dev:
        type = "cpu"

    def __init__(self):
        self.model_dir = "/tmp/aekou-test-models"
        self.device = self._Dev()
        self.sr = 44100
        self.fp16 = False


def test_status_reports_current_protocol_version():
    from endpoints import build_app, PROTOCOL_VERSION

    assert PROTOCOL_VERSION >= 3, "v3 = 支持路径交付，禁止回退"
    app = build_app(_FakeInference(), sep_model_dir="/tmp/aekou-test-sep")
    c = TestClient(app)
    assert c.get("/status").json()["protocol_version"] == PROTOCOL_VERSION
