# 离线包清单

`manifest.json` 描述离线安装包的文件及校验值。清单与所有文件放在同一目录，客户端只读取本机文件。

```json
{
  "schema_version": "3.0",
  "generated_at": "2026-11-04T00:00:00Z",
  "files": [
    {
      "path": "models/example.bin",
      "size": 123,
      "sha256": "...",
      "category": "convert",
      "install_root": "models"
    }
  ]
}
```

字段：

- `path`：相对于离线包目录的文件路径。
- `size` / `sha256`：复制前后验证文件完整性。
- `category`：`convert`、`separate`、`engine` 或 `env`。
- `install_root`：`models` 安装到模型目录；`aekou` 安装到 Aekou 根目录。
- `platform`：可选平台限制，如 `macos-arm64`、`windows-x64`。
- `extract`：为 `true` 时复制后作为 tar.gz 解压，并写入校验戳。

清单不包含 URL、账户、令牌或远程存储配置。
