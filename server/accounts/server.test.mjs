import assert from "node:assert/strict";
import { mkdtemp, readdir, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { test } from "node:test";

import { startAccountServer } from "./server.mjs";

const SEND_CODE = "/email-otp/send-verification-otp";
const SIGN_IN = "/sign-in/email-otp";
const SESSION = "/get-session";
const SIGN_OUT = "/sign-out";

async function request(service, path, {
    body, token, method = body ? "POST" : "GET", origin = service.origin,
} = {}) {
    const headers = { Origin: origin };
    if (body) {
        headers["Content-Type"] = "application/json";
    }
    if (token) {
        headers.Authorization = "Bearer " + token;
    }
    return fetch(service.origin + "/api/auth" + path, {
        method,
        headers,
        body: body && JSON.stringify(body),
    });
}

async function requestCode(service, email) {
    const previous = new Set(await readdir(service.inbox));
    const response = await request(service, SEND_CODE, { body: { email, type: "sign-in" } });
    const result = await response.json();
    assert.equal(response.status, 200, result.code);
    assert.deepEqual(result, { success: true });

    const additions = (await readdir(service.inbox)).filter((name) => !previous.has(name));
    assert.equal(additions.length, 1);
    const message = JSON.parse(await readFile(join(service.inbox, additions[0]), "utf8"));
    assert.equal(message.email, email);
    assert.match(message.otp, /^\d{6}$/);
    return message.otp;
}

async function signIn(service, email, otp) {
    const response = await request(service, SIGN_IN, { body: { email, otp } });
    assert.equal(response.status, 200);
    const token = response.headers.get("set-auth-token");
    assert.ok(token);
    const { user } = await response.json();
    assert.equal(user.email, email);
    assert.equal(user.emailVerified, true);
    assert.ok(user.id);
    return { token, user };
}

async function fixture(t) {
    const temp = resolve(tmpdir());
    const directory = await mkdtemp(join(temp, "salvation-accounts-"));
    t.after(async () => {
        assert.equal(resolve(directory, ".."), temp);
        await rm(directory, { recursive: true, force: true });
    });
    return directory;
}

test("registers a user, keeps the same ID after restart, and revokes signed-out sessions", async (t) => {
    const directory = await fixture(t);
    const email = "player@example.test";
    const service = await startAccountServer({ directory, port: 0 });
    let identity;
    try {
        assert.equal(await (await request(service, SESSION)).json(), null);
        identity = await signIn(service, email, await requestCode(service, email));
        const session = await request(service, SESSION, { token: identity.token });
        assert.equal((await session.json()).user.id, identity.user.id);
    } finally {
        await service.server[Symbol.asyncDispose]();
    }

    const restarted = await startAccountServer({ directory, port: 0 });
    try {
        const restored = await request(restarted, SESSION, { token: identity.token });
        assert.equal((await restored.json()).user.id, identity.user.id);

        const next = await signIn(restarted, email, await requestCode(restarted, email));
        assert.equal(next.user.id, identity.user.id);
        const logout = await request(restarted, SIGN_OUT, { method: "POST", token: next.token });
        assert.equal(logout.status, 200);
        assert.equal(await (await request(restarted, SESSION, { token: next.token })).json(), null);
    } finally {
        await restarted.server[Symbol.asyncDispose]();
    }
});

test("rejects invalid codes, applies rate limits, and separates email accounts", async (t) => {
    t.mock.timers.enable({ apis: ["Date"] });
    const directory = await fixture(t);
    const service = await startAccountServer({ directory, port: 0 });
    try {
        const firstEmail = "first@example.test";
        const otp = await requestCode(service, firstEmail);
        const wrong = otp === "000000" ? "111111" : "000000";
        const invalid = await request(service, SIGN_IN, { body: { email: firstEmail, otp: wrong } });
        assert.equal(invalid.status, 400);
        const first = await signIn(service, firstEmail, otp);
        const reused = await request(service, SIGN_IN, { body: { email: firstEmail, otp } });
        assert.equal(reused.status, 400);

        const secondEmail = "second@example.test";
        const secondCode = await requestCode(service, secondEmail);
        const limited = await request(service, SIGN_IN, {
            body: { email: secondEmail, otp: secondCode },
        });
        assert.equal(limited.status, 429);
        const retryAfter = Number(limited.headers.get("x-retry-after"));
        assert.ok(Number.isFinite(retryAfter) && retryAfter > 0);
        t.mock.timers.tick((retryAfter + 1) * 1000);
        const second = await signIn(service, secondEmail, secondCode);
        assert.notEqual(first.user.id, second.user.id);
        const session = await request(service, SESSION, { token: second.token });
        assert.equal((await session.json()).user.id, second.user.id);
    } finally {
        await service.server[Symbol.asyncDispose]();
    }
});

test("deletes the signed-in account and invalidates its session", async (t) => {
    const directory = await fixture(t);
    const service = await startAccountServer({ directory, port: 0 });
    try {
        const email = "delete@example.test";
        const identity = await signIn(service, email, await requestCode(service, email));
        const removed = await request(service, "/delete-user", {
            body: {},
            token: identity.token,
        });
        assert.equal(removed.status, 200);
        assert.equal((await removed.json()).success, true);
        assert.equal(
            await (await request(service, SESSION, { token: identity.token })).json(),
            null,
        );
        assert.deepEqual(await readdir(service.inbox), []);

        const recreated = await signIn(service, email, await requestCode(service, email));
        assert.notEqual(recreated.user.id, identity.user.id);
    } finally {
        await service.server[Symbol.asyncDispose]();
    }
});

test("serves health checks without origin restrictions", async (t) => {
    const directory = await fixture(t);
    const service = await startAccountServer({ directory, port: 0 });
    try {
        const response = await fetch(service.origin + "/healthz", {
            headers: { Origin: "https://unrelated.example.test" },
        });
        assert.equal(response.status, 200);
        assert.deepEqual(await response.json(), { ok: true });
    } finally {
        await service.server[Symbol.asyncDispose]();
    }
});

test("rejects requests from a different origin and expires unused codes", async (t) => {
    const directory = await fixture(t);
    const service = await startAccountServer({ directory, port: 0 });
    try {
        const email = "expiry@example.test";
        const crossOrigin = await request(service, SEND_CODE, {
            body: { email, type: "sign-in" },
            origin: "https://unrelated.example.test",
        });
        assert.equal(crossOrigin.status, 403);
        const wrongPurpose = await request(service, SEND_CODE, {
            body: { email, type: "email-verification" },
        });
        assert.equal(wrongPurpose.status, 400);
        assert.deepEqual(await readdir(service.inbox), []);

        t.mock.timers.enable({ apis: ["Date"] });
        const otp = await requestCode(service, email);
        t.mock.timers.tick(301_000);
        const expired = await request(service, SIGN_IN, { body: { email, otp } });
        assert.ok(expired.status >= 400 && expired.status < 500);
        assert.equal((await expired.json()).code, "OTP_EXPIRED");
    } finally {
        await service.server[Symbol.asyncDispose]();
    }
});
