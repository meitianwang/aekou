"""[P2] x-api-key 强制校验回归。

验证 endpoints.build_app 的鉴权行为：
  - api_key 非空时：
      * /status 豁免（版本握手端点，旧客户端需能探到 protocol_version）
      * 业务端点（如 /separation_models）无头 / 错头 → 401，正确头 → 放行
  - api_key 为 None 时：全部放行（key 文件不可写等降级场景）

运行（在 core/ 的 venv 内，需 fastapi + httpx + pytest）：
    .venv/bin/pip install pytest httpx
    .venv/bin/python -m pytest tests/ -q
"""

from fastapi.testclient import TestClient


class _FakeInference:
    """/status 端点需要的最小 inference 桩。"""

    class _Dev:
        type = "cpu"

    def __init__(self):
        self.model_dir = "/tmp/aekou-test-models"
        self.device = self._Dev()
        self.sr = 44100
        self.fp16 = False


def _client(api_key):
    from endpoints import build_app

    app = build_app(
        _FakeInference(),
        sep_model_dir="/tmp/aekou-test-sep",
        api_key=api_key,
    )
    return TestClient(app)


def test_status_is_exempt_from_auth():
    """/status 是握手端点：即使配置了 key，无头也放行并返回协议版本。"""
    c = _client("secret")
    r = c.get("/status")
    assert r.status_code == 200
    assert r.json()["protocol_version"] >= 2


def test_protected_endpoint_missing_key_returns_401():
    c = _client("secret")
    assert c.get("/separation_models").status_code == 401


def test_protected_endpoint_wrong_key_returns_401():
    c = _client("secret")
    assert c.get("/separation_models", headers={"x-api-key": "nope"}).status_code == 401


def test_protected_endpoint_correct_key_passes_auth():
    c = _client("secret")
    r = c.get("/separation_models", headers={"x-api-key": "secret"})
    assert r.status_code == 200
    assert "models" in r.json()


def test_no_key_configured_is_open():
    c = _client(None)
    assert c.get("/status").status_code == 200
    assert c.get("/separation_models").status_code == 200
