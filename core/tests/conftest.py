import os
import sys

# 让测试能 `from endpoints import build_app`（endpoints.py 在 core/ 根）。
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
