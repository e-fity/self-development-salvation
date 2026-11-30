import { randomBytes, randomUUID } from "node:crypto";
import { mkdir, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";

import { betterAuth } from "better-auth";
import { APIError, createAuthMiddleware } from "better-auth/api";
import { getMigrations } from "better-auth/db/migration";
import { toNodeHandler } from "better-auth/node";
import { bearer, emailOTP } from "better-auth/plugins";

const HOST = "127.0.0.1";
const PORT = 8787;
const DATA_DIR = fileURLToPath(new URL("./.data/", import.meta.url));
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

export async function startAccountServer({ directory = DATA_DIR, port = PORT } = {}) {
    const starting = (_request, response) => response.writeHead(503).end();
    const server = createServer(starting);
    let database;
    try {
        await new Promise((resolve, reject) => {
            server.once("error", reject);
            server.listen(port, HOST, resolve);
        });
        const host = HOST + ":" + server.address().port;
        const origin = "http://" + host;
        const inbox = join(directory, "mailbox");
        await mkdir(inbox, { recursive: true, mode: 0o700 });
        const secret = await loadSecret(directory);
        database = new DatabaseSync(join(directory, "accounts.sqlite"));

        const auth = betterAuth({
            appName: "Salvation Accounts",
            baseURL: origin,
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
            const requestOrigin = request.headers.origin;
            if (request.headers.host !== host || (requestOrigin && requestOrigin !== origin)) {
                response.writeHead(403).end();
                return;
            }
            const route = request.method + " " + request.url.split("?", 1)[0];
            if (!ROUTES.has(route)) {
                response.writeHead(404).end();
                return;
            }
            request.headers["x-salvation-client-ip"] = request.socket.remoteAddress;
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
    const { origin, inbox } = await startAccountServer();
    console.log("Account service listening at " + origin);
    console.log("Test codes are delivered to " + inbox);
}
