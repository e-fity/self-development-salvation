# 本地账号服务

《Self-Development Salvation》的本地开发账号服务。首次验证邮箱验证码会创建账号，之后用同一个邮箱登录会得到同一个用户 ID。Better Auth 负责认证和会话，SQLite 保存账号。服务监听 `127.0.0.1:8787`，验证码保存在本机测试收件箱。

## 启动与验收

使用 Node.js 24.15 或更新版本。在仓库根目录运行：

```powershell
npm.cmd --prefix server/accounts ci --ignore-scripts
npm.cmd --prefix server/accounts start
```

账号库、会话密钥和测试邮件保存在 `server/accounts/.data/`，随服务重启保留。收到验证码请求后，在 `server/accounts/.data/mailbox/` 找新增的 JSON。文件内的 `email` 与 `otp` 分别是测试邮箱和验证码。

用独立临时库跑 HTTP 回归：

```powershell
npm.cmd --prefix server/accounts test
```

## HTTP 接口

基址为 `http://127.0.0.1:8787/api/auth`。POST 请求带 `Origin: http://127.0.0.1:8787`。有请求体时使用 `Content-Type: application/json`。

| 操作 | 请求 | 参数与返回 |
| --- | --- | --- |
| 申请登录码 | `POST /email-otp/send-verification-otp` | `{"email":"player@example.test","type":"sign-in"}`。成功返回 `{"success":true}`，验证码在测试收件箱 |
| 验证登录码 | `POST /sign-in/email-otp` | 提交 `email` 和 6 位字符串 `otp`，成功返回用户信息和响应头 `set-auth-token` |
| 查询会话 | `GET /get-session` | 请求头 `Authorization: Bearer <set-auth-token 的值>`，返回当前用户和会话。匿名或已注销会话返回 `null` |
| 退出 | `POST /sign-out` | 带同样的 `Authorization` 请求头，撤销当前会话 |

验证码有效期 5 分钟，每个验证码允许 3 次验证尝试。请求触发限流时返回 `429`，客户端可按 `X-Retry-After` 指定的秒数等待。生产部署需要真实邮件投递和 HTTPS。
