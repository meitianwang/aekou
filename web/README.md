# Aekou Web

静态 Web 门户，不包含 API 路由、服务端中间件、数据库或远程认证。

## 开发

```bash
pnpm install
pnpm dev
```

## 检查与构建

```bash
pnpm test
pnpm typecheck
pnpm lint
pnpm build
```

`pnpm build` 通过 Next.js 静态导出将站点生成到 `out/`，可由任意静态文件托管服务直接发布。
