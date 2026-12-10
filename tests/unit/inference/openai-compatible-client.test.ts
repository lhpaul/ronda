import { test } from "node:test";
import assert from "node:assert/strict";
import { createOpenAiCompatibleClient } from "../../../src/inference/openai-compatible-client.js";
import { ModelClientError } from "../../../src/inference/model-client.js";
import { startMockModelServer } from "../../support/mock-model-server.js";

test("a successful response returns the message content", async () => {
  const server = await startMockModelServer({ responseContent: '{"findings":[]}' });
  try {
    const client = createOpenAiCompatibleClient({
      apiKey: "test-key",
      baseUrl: server.url,
      modelName: "mock-model",
    });
    const completion = await client.complete(
      { systemPrompt: "sys", userPrompt: "user" },
      new AbortController().signal,
    );
    assert.equal(completion.content, '{"findings":[]}');
    // The seam's own `model` field travels through as the reported identity.
    assert.equal(completion.reportedModel, "mock-model");
  } finally {
    await server.close();
  }
});

test("a response without a usable model field reports no identity", async () => {
  // Fail closed (AC8/AC9): an absent, non-string, or empty `model` is
  // `undefined` rather than a silent backfill from the configured alias, which
  // nothing could distinguish from a genuinely reported identifier.
  for (const model of [undefined, 7, "", null, "   ", "\t\n"]) {
    const client = createOpenAiCompatibleClient({
      apiKey: "test-key",
      baseUrl: "https://example.test",
      modelName: "configured-alias",
      fetchImpl: async () =>
        new Response(
          JSON.stringify({
            ...(model === undefined ? {} : { model }),
            choices: [{ message: { content: '{"findings":[]}' } }],
          }),
          { status: 200 },
        ),
    });

    const completion = await client.complete(
      { systemPrompt: "sys", userPrompt: "user" },
      new AbortController().signal,
    );

    assert.equal(completion.content, '{"findings":[]}');
    assert.equal(completion.reportedModel, undefined, `model=${JSON.stringify(model)}`);
  }
});

test("a valid reported model is preserved exactly, whitespace and all", async () => {
  const client = createOpenAiCompatibleClient({
    apiKey: "test-key",
    baseUrl: "https://example.test",
    modelName: "configured-alias",
    fetchImpl: async () =>
      new Response(
        JSON.stringify({
          model: " qwen-plus-2025-12-01 ",
          choices: [{ message: { content: '{"findings":[]}' } }],
        }),
        { status: 200 },
      ),
  });

  const completion = await client.complete(
    { systemPrompt: "sys", userPrompt: "user" },
    new AbortController().signal,
  );

  // A padded identifier is still an identifier, so it is reported as it came.
  assert.equal(completion.reportedModel, " qwen-plus-2025-12-01 ");
});

test("the request fixes temperature at zero to reduce same-head variance", async () => {
  let requestBody: unknown;
  const client = createOpenAiCompatibleClient({
    apiKey: "test-key",
    baseUrl: "https://example.test",
    modelName: "mock-model",
    fetchImpl: async (_input, init) => {
      requestBody = JSON.parse(String(init?.body));
      return new Response(
        JSON.stringify({ choices: [{ message: { content: '{"findings":[]}' } }] }),
        { status: 200 },
      );
    },
  });

  await client.complete(
    { systemPrompt: "sys", userPrompt: "user" },
    new AbortController().signal,
  );

  assert.deepEqual(requestBody, {
    model: "mock-model",
    temperature: 0,
    messages: [
      { role: "system", content: "sys" },
      { role: "user", content: "user" },
    ],
  });
});

test("HTTP 401 maps to credential_invalid", async () => {
  const server = await startMockModelServer({ statusCode: 401 });
  try {
    const client = createOpenAiCompatibleClient({
      apiKey: "wrong-key",
      baseUrl: server.url,
      modelName: "mock-model",
    });
    await assert.rejects(
      () => client.complete({ systemPrompt: "s", userPrompt: "u" }, new AbortController().signal),
      (error: unknown) => {
        assert.ok(error instanceof ModelClientError);
        assert.equal(error.reason, "credential_invalid");
        return true;
      },
    );
  } finally {
    await server.close();
  }
});

test("HTTP 403 maps to credential_invalid", async () => {
  const server = await startMockModelServer({ statusCode: 403 });
  try {
    const client = createOpenAiCompatibleClient({
      apiKey: "wrong-key",
      baseUrl: server.url,
      modelName: "mock-model",
    });
    await assert.rejects(
      () => client.complete({ systemPrompt: "s", userPrompt: "u" }, new AbortController().signal),
      (error: unknown) => {
        assert.ok(error instanceof ModelClientError);
        assert.equal(error.reason, "credential_invalid");
        return true;
      },
    );
  } finally {
    await server.close();
  }
});

test("HTTP 500 maps to model_unavailable", async () => {
  const server = await startMockModelServer({ statusCode: 500 });
  try {
    const client = createOpenAiCompatibleClient({
      apiKey: "test-key",
      baseUrl: server.url,
      modelName: "mock-model",
    });
    await assert.rejects(
      () => client.complete({ systemPrompt: "s", userPrompt: "u" }, new AbortController().signal),
      (error: unknown) => {
        assert.ok(error instanceof ModelClientError);
        assert.equal(error.reason, "model_unavailable");
        return true;
      },
    );
  } finally {
    await server.close();
  }
});

test("a response with no message content maps to model_unavailable", async () => {
  const server = await startMockModelServer({ omitContent: true });
  try {
    const client = createOpenAiCompatibleClient({
      apiKey: "test-key",
      baseUrl: server.url,
      modelName: "mock-model",
    });
    await assert.rejects(
      () => client.complete({ systemPrompt: "s", userPrompt: "u" }, new AbortController().signal),
      (error: unknown) => {
        assert.ok(error instanceof ModelClientError);
        assert.equal(error.reason, "model_unavailable");
        return true;
      },
    );
  } finally {
    await server.close();
  }
});

test("an aborted signal maps to timed_out", async () => {
  const server = await startMockModelServer({ delayMs: 200 });
  try {
    const client = createOpenAiCompatibleClient({
      apiKey: "test-key",
      baseUrl: server.url,
      modelName: "mock-model",
    });
    const controller = new AbortController();
    const pending = client.complete({ systemPrompt: "s", userPrompt: "u" }, controller.signal);
    controller.abort();
    await assert.rejects(() => pending, (error: unknown) => {
      assert.ok(error instanceof ModelClientError);
      assert.equal(error.reason, "timed_out");
      return true;
    });
  } finally {
    await server.close();
  }
});

test("a connection failure (server unreachable) maps to model_unavailable", async () => {
  const client = createOpenAiCompatibleClient({
    apiKey: "test-key",
    // Port 1 is reserved and should refuse the connection immediately.
    baseUrl: "http://127.0.0.1:1",
    modelName: "mock-model",
  });
  await assert.rejects(
    () => client.complete({ systemPrompt: "s", userPrompt: "u" }, new AbortController().signal),
    (error: unknown) => {
      assert.ok(error instanceof ModelClientError);
      assert.equal(error.reason, "model_unavailable");
      return true;
    },
  );
});

test("campaign disables thinking and exposes accounting metadata", async () => {
  let sent: Record<string, unknown> = {};
  const client = createOpenAiCompatibleClient({
    apiKey: "fixture", baseUrl: "https://fixture.invalid", modelName: "snapshot", maxOutputTokens: 16000,
    fetchImpl: async (_url, init) => {
      sent = JSON.parse(String(init?.body)) as Record<string, unknown>;
      return new Response(JSON.stringify({ model: "snapshot", choices: [{ message: { content: "ok" }, finish_reason: "length" }], usage: { prompt_tokens: 12, completion_tokens: 30 } }), { status: 200 });
    },
  });
  const result = await client.complete({ systemPrompt: "system", userPrompt: "user" }, new AbortController().signal);
  assert.equal(sent.max_tokens, 16000);
  assert.equal(sent.enable_thinking, false);
  assert.equal(result.finishReason, "length");
  assert.equal(result.completionTokens, 30);
  assert.equal(result.promptTokens, 12);
});

test("campaign omits invalid finish reasons", async () => {
  for (const finishReason of [undefined, null, "", "  "]) {
    const client = createOpenAiCompatibleClient({
      apiKey: "fixture", baseUrl: "https://fixture.invalid", modelName: "snapshot", maxOutputTokens: 16000,
      fetchImpl: async () => new Response(JSON.stringify({ choices: [{ message: { content: "ok" }, finish_reason: finishReason }] }), { status: 200 }),
    });
    assert.equal((await client.complete({ systemPrompt: "s", userPrompt: "u" }, new AbortController().signal)).finishReason, undefined);
  }
});

test("campaign rejects unexpected thinking and retains no false success", async () => {
  const client = createOpenAiCompatibleClient({
    apiKey: "fixture", baseUrl: "https://fixture.invalid", modelName: "snapshot", maxOutputTokens: 16000,
    fetchImpl: async () => new Response(JSON.stringify({ model: "snapshot", choices: [{ message: { content: "ok", reasoning_content: "unexpected" }, finish_reason: "stop" }], usage: { prompt_tokens: 12, completion_tokens: 30 } }), { status: 200 }),
  });
  await assert.rejects(() => client.complete({ systemPrompt: "system", userPrompt: "user" }, new AbortController().signal), /Unexpected reasoning/);
});

test("campaign rejects provider-reported reasoning tokens", async () => {
  const client = createOpenAiCompatibleClient({
    apiKey: "fixture", baseUrl: "https://fixture.invalid", modelName: "snapshot", maxOutputTokens: 16000,
    fetchImpl: async () => new Response(JSON.stringify({ model: "snapshot", choices: [{ message: { content: "ok" }, finish_reason: "stop" }], usage: { completion_tokens: 30, completion_tokens_details: { reasoning_tokens: 1 } } }), { status: 200 }),
  });
  await assert.rejects(() => client.complete({ systemPrompt: "system", userPrompt: "user" }, new AbortController().signal), /Unexpected reasoning/);
});
