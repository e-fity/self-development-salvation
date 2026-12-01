import { randomBytes, randomUUID } from "node:crypto";
import { mkdir, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { join, resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";

import { betterAuth } from "better-auth";
import { APIError, createAuthMiddleware } from "better-auth/api";
import { getMigrations } from "better-auth/db/migration";
import { toNodeHandler } from "better-auth/node";
import { bearer, emailOTP } from "better-auth/plugins";

const HOST = process.env.SALVATION_ACCOUNTS_HOST?.trim() || "127.0.0.1";
const PORT = Number.parseInt(process.env.SALVATION_ACCOUNTS_PORT || "8787", 10);
const DATA_DIR = process.env.SALVATION_ACCOUNTS_DATA
    ? resolve(process.env.SALVATION_ACCOUNTS_DATA)
    : fileURLToPath(new URL("./.data/", import.meta.url));
const PUBLIC_URL = (process.env.SALVATION_ACCOUNTS_URL || "").replace(/\/+$/, "");
const TRUSTED_ORIGINS = (process.env.SALVATION_ACCOUNTS_ORIGINS || "")
    .split(",")
    .map((item) => item.trim())
    .filter(Boolean);
const TRUST_PROXY = process.env.SALVATION_ACCOUNTS_TRUST_PROXY === "1";
const MAIL_WEBHOOK = process.env.SALVATION_ACCOUNTS_MAIL_WEBHOOK || "";
const RESEND_API_KEY = process.env.RESEND_API_KEY || "";
const MAIL_FROM = process.env.SALVATION_ACCOUNTS_MAIL_FROM || "Salvation <no-reply@localhost>";
const PRODUCTION = process.env.SALVATION_ACCOUNTS_ENV === "production";
const ROUTES = new Set([
    "POST /api/auth/email-otp/send-verification-otp",
    "POST /api/auth/sign-in/email-otp",
    "GET /api/auth/get-session",
    "POST /api/auth/sign-out",
    "POST /api/auth/delete-user",
]);

async function loadSecret(directory) {
    const path = join(directory, "session.key");
    try {
        await writeFile(path, randomBytes(32).toString("hex"), { flag: "wx", mode: 0o600 });
    } catch (error) {
        if (error.code !== "EEXIST") {
            throw error;
        }
    }
    const secret = await readFile(path, "utf8");
    if (!/^[a-f0-9]{64}$/.test(secret)) {
        throw new Error("Invalid account service session key");
    }
    return secret;
}

export async function startAccountServer({
    directory = DATA_DIR,
    port = PORT,
    host = HOST,
    publicUrl = PUBLIC_URL,
    trustedOrigins = TRUSTED_ORIGINS,
} = {}) {
    if (PRODUCTION) {
        if (!publicUrl.startsWith("https://")) {
            throw new Error("Production requires SALVATION_ACCOUNTS_URL with https://");
        }
        if (trustedOrigins.length === 0) {
            throw new Error("Production requires SALVATION_ACCOUNTS_ORIGINS");
        }
        if (!MAIL_WEBHOOK && !RESEND_API_KEY) {
            throw new Error("Production requires SALVATION_ACCOUNTS_MAIL_WEBHOOK or RESEND_API_KEY");
        }
    }
    const starting = (_request, response) => response.writeHead(503).end();
    const server = createServer(starting);
    let database;
    try {
        await new Promise((resolve, reject) => {
            server.once("error", reject);
            server.listen(port, host, resolve);
        });
        const localHost = (host === "0.0.0.0" ? "127.0.0.1" : host) + ":" + server.address().port;
        const origin = publicUrl || "http://" + localHost;
        const allowedHosts = new Set([localHost, new URL(origin).host]);
        const allowedOrigins = new Set([origin, ...trustedOrigins]);
        for (const item of trustedOrigins) {
            allowedHosts.add(new URL(item).host);
        }
        const inbox = join(directory, "mailbox");
        await mkdir(directory, { recursive: true, mode: 0o700 });
        await mkdir(inbox, { recursive: true, mode: 0o700 });
        const secret = await loadSecret(directory);
        database = new DatabaseSync(join(directory, "accounts.sqlite"));

        const deliverMail = async (email, otp) => {
            const subject = "自我开发——拯救 登录验证码";
            const text = "你的验证码是 " + otp + "，5 分钟内有效。";
            if (MAIL_WEBHOOK) {
                const response = await fetch(MAIL_WEBHOOK, {
                    method: "POST",
                    headers: { "content-type": "application/json" },
                    body: JSON.stringify({ to: email, subject, text }),
                    signal: AbortSignal.timeout(10_000),
                });
                if (!response.ok) {
                    throw new Error("Mail webhook failed: " + response.status);
                }
                return;
            }
            if (RESEND_API_KEY) {
                const response = await fetch("https://api.resend.com/emails", {
                    method: "POST",
                    headers: {
                        authorization: "Bearer " + RESEND_API_KEY,
                        "content-type": "application/json",
                    },
                    body: JSON.stringify({ from: MAIL_FROM, to: email, subject, text }),
                    signal: AbortSignal.timeout(10_000),
                });
                if (!response.ok) {
                    throw new Error("Resend failed: " + response.status);
                }
                return;
            }
        };

        const auth = betterAuth({
            appName: "Salvation Accounts",
            baseURL: origin,
            trustedOrigins: [...allowedOrigins],
            secret,
            database,
            telemetry: { enabled: false },
            rateLimit: { enabled: true, storage: "database" },
            user: {
                deleteUser: {
                    enabled: true,
                    async afterDelete(user) {
                        const names = await readdir(inbox).catch(() => []);
                        for (const name of names) {
                            const path = join(inbox, name);
                            try {
                                const message = JSON.parse(await readFile(path, "utf8"));
                                if (message.email === user.email) {
                                    await rm(path, { force: true });
                                }
                            } catch {
                                // 忽略无法解析的测试邮件，删除账号本身已完成
                            }
                        }
                    },
                },
            },
            advanced: { ipAddress: { ipAddressHeaders: ["x-salvation-client-ip"] } },
            hooks: {
                before: createAuthMiddleware(async (context) => {
                    if (context.path === "/email-otp/send-verification-otp"
                        && context.body?.type !== "sign-in") {
                        throw new APIError("BAD_REQUEST", { message: "Use a sign-in code" });
                    }
                }),
            },
            plugins: [
                emailOTP({
                    expiresIn: 300,
                    allowedAttempts: 3,
                    storeOTP: "encrypted",
                    async sendVerificationOTP({ email, otp }) {
                        if (MAIL_WEBHOOK || RESEND_API_KEY) {
                            await deliverMail(email, otp);
                            return;
                        }
                        if (PRODUCTION) {
                            throw new Error("No mail provider configured");
                        }
                        const message = JSON.stringify({ email, otp }, null, 2) + "\n";
                        await writeFile(join(inbox, randomUUID() + ".json"), message, {
                            flag: "wx",
                            mode: 0o600,
                        });
                    },
                }),
                bearer({ requireSignature: true }),
            ],
        });
        const { runMigrations } = await getMigrations(auth.options);
        await runMigrations();

        const handleAuth = toNodeHandler(auth);
        server.removeListener("request", starting);
        server.on("request", (request, response) => {
            if (request.method === "GET" && request.url === "/healthz") {
                response.writeHead(200, { "content-type": "application/json" });
                response.end(JSON.stringify({ ok: true }));
                return;
            }
            const requestOrigin = request.headers.origin;
            if (!allowedHosts.has(request.headers.host)
                || (requestOrigin && !allowedOrigins.has(requestOrigin))) {
                response.writeHead(403).end();
                return;
            }
            const route = request.method + " " + request.url.split("?", 1)[0];
            if (!ROUTES.has(route)) {
                response.writeHead(404).end();
                return;
            }
            const forwarded = TRUST_PROXY
                ? String(request.headers["x-forwarded-for"] || "").split(",")[0].trim()
                : "";
            request.headers["x-salvation-client-ip"] = forwarded || request.socket.remoteAddress;
            return handleAuth(request, response);
        });
        server.once("close", () => database.close());
        return { server, origin, inbox };
    } catch (error) {
        if (server.listening) {
            server.close();
        }
        database?.close();
        throw error;
    }
}

if (import.meta.main) {
    const { server, origin, inbox } = await startAccountServer();
    console.log("Account service listening at " + origin);
    if (!PRODUCTION) {
        console.log("Test codes are delivered to " + inbox);
    }
    let closing = false;
    const shutdown = (signal) => {
        if (closing) {
            return;
        }
        closing = true;
        console.log("Shutting down after " + signal);
        server.close(() => process.exit(0));
    };
    process.on("SIGTERM", () => shutdown("SIGTERM"));
    process.on("SIGINT", () => shutdown("SIGINT"));
}
