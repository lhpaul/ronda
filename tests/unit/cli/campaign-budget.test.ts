import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { budgetModel, campaignCostExceeded } from "../../../src/cli/campaign-budget.js";
import { ModelClientError, type ModelClient } from "../../../src/inference/model-client.js";

function ledger(initial: unknown = { calls: [] }): string {
  const path = join(mkdtempSync(join(tmpdir(), "ronda-budget-test-")), "ledger.json");
  writeFileSync(path, JSON.stringify(initial));
  return path;
}
const request = { systemPrompt: "hello", userPrompt: "world" };
const signal = new AbortController().signal;

test("post-response call and total caps have independent boundaries", () => {
  assert.equal(campaignCostExceeded(0.101, 0.101), true);
  assert.equal(campaignCostExceeded(0.1, 0.101), false);
  assert.equal(campaignCostExceeded(0.09, 0.501), true);
  assert.equal(campaignCostExceeded(0.09, 0.5), false);
});

test("budget reserves before calling and records truncation and conservative usage", async () => {
  const path = ledger();
  const model: ModelClient = { modelName: "snapshot", async complete() {
    const reserved = JSON.parse(readFileSync(path, "utf8")).calls[0];
    assert.equal(reserved.status, "reserved");
    assert.ok(reserved.cost > 0.064);
    return { content: "result", reportedModel: "snapshot", promptTokens: 10, completionTokens: 30, finishReason: "length" };
  } };
  await budgetModel(model, path, "snapshot").complete(request, signal);
  const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
  assert.equal(entry.status, "complete");
  assert.equal(entry.finishReason, "length");
  assert.equal(entry.promptTokens, 10);
  assert.equal(entry.completionTokens, 30);
  assert.equal(entry.cost, (10 * 0.4 + 30 * 4) / 1_000_000);
  assert.ok(entry.cost < 0.001);
});

test("failed or unaccounted responses retain the reservation", async () => {
  for (const response of [undefined, { content: "result", finishReason: "stop" }]) {
    const path = ledger();
    const model: ModelClient = { modelName: "snapshot", async complete() {
      if (!response) throw new Error("request failed");
      return response;
    } };
    await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal));
    const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
    assert.equal(entry.status, response ? "failed" : "reserved");
    assert.ok(entry.cost > 0.064);
  }
});

test("missing, null, empty, and whitespace finish reasons retain the reservation", async () => {
  for (const finishReason of [undefined, null, "", " \t"]) {
    const path = ledger();
    const model: ModelClient = { modelName: "snapshot", async complete() {
      return { content: "ok", reportedModel: "snapshot", promptTokens: 10, completionTokens: 10, finishReason: finishReason as string };
    } };
    await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal), /Missing or invalid/);
    assert.equal(JSON.parse(readFileSync(path, "utf8")).calls[0].status, "failed");
  }
});

test("invalid responses retain the reservation plus reported input above the bound", async () => {
  const path = ledger();
  const model: ModelClient = { modelName: "snapshot", async complete() {
    return { content: "ok", promptTokens: 100_000, completionTokens: 10, finishReason: "" };
  } };
  await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal), /Missing or invalid/);
  const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
  assert.equal(entry.status, "failed");
  assert.equal(entry.promptTokens, 100_000);
  assert.ok(entry.cost >= (100_000 * 0.4 + 16_000 * 4) / 1_000_000);
});

test("over-cap and reasoning failures record usage and prevent ledger reuse", async () => {
  for (const reasoning of [false, true]) {
    const path = ledger();
    let calls = 0;
    const model: ModelClient = { modelName: "snapshot", async complete() {
      calls++;
      if (reasoning) throw new ModelClientError("model_unavailable", "Unexpected reasoning", {
        usage: { promptTokens: 50, completionTokens: 20_000, reasoningTokens: 19_000 },
      });
      return { content: "ok", reportedModel: "snapshot", promptTokens: 50, completionTokens: 20_000, finishReason: "stop" };
    } };
    const guarded = budgetModel(model, path, "snapshot");
    await assert.rejects(() => guarded.complete(request, signal));
    const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
    assert.equal(entry.status, "failed");
    assert.equal(entry.completionTokens, 20_000);
    assert.equal(entry.promptTokens, 50);
    assert.ok(entry.cost >= (50 * 0.4 + 20_000 * 4) / 1_000_000);
    if (reasoning) assert.equal(entry.reasoningTokens, 19_000);
    await assert.rejects(() => guarded.complete(request, signal), /uncertain or failed call/);
    assert.equal(calls, 1);
  }
});

test("per-request and cumulative caps prevent calls", async () => {
  let calls = 0;
  const model: ModelClient = { modelName: "snapshot", async complete() { calls++; return { content: "" }; } };
  await assert.rejects(() => budgetModel(model, ledger(), "snapshot").complete({ systemPrompt: "x".repeat(300_000), userPrompt: "" }, signal));
  await assert.rejects(() => budgetModel(model, ledger({ calls: [{ cost: 0.45, status: "complete" }] }), "snapshot").complete(request, signal));
  assert.equal(calls, 0);
});

test("a mismatched or absent model identity records its cost and rejects", async () => {
  for (const reportedModel of ["different", undefined]) {
    const path = ledger();
    const model: ModelClient = { modelName: "snapshot", async complete() {
      return { content: "result", reportedModel, promptTokens: 10, completionTokens: 20, finishReason: "stop" };
    } };
    await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal), /different or missing model/);
    assert.equal(JSON.parse(readFileSync(path, "utf8")).calls[0].status, "failed");
  }
});

test("post-response per-call and total budget overruns are recorded and stop", async () => {
  for (const [prior, promptTokens] of [[0, 100_000], [0.434, 6_000]]) {
    const path = ledger({ calls: prior ? [{ cost: prior, status: "complete" }] : [] });
    const model: ModelClient = { modelName: "snapshot", async complete() {
      return { content: "result", reportedModel: "snapshot", promptTokens, completionTokens: 16_000, finishReason: "stop" };
    } };
    await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal), /budget exceeded/);
    assert.equal(JSON.parse(readFileSync(path, "utf8")).calls.at(-1).status, "failed");
  }
});

test("UTF-8 input is reserved and missing usage retains the reservation", async () => {
  const path = ledger();
  const model: ModelClient = { modelName: "snapshot", async complete() {
    const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
    assert.equal(entry.inputTokenBound, Buffer.byteLength("界😀") + 1024);
    return { content: "ok", reportedModel: "snapshot", completionTokens: 10, finishReason: "stop" };
  } };
  await assert.rejects(() => budgetModel(model, path, "snapshot").complete({ systemPrompt: "界", userPrompt: "😀" }, signal), /Missing or invalid/);
  assert.equal(JSON.parse(readFileSync(path, "utf8")).calls[0].status, "failed");
});

test("concurrent requests are serialized before reading and writing the ledger", async () => {
  const path = ledger();
  let active = 0;
  let maxActive = 0;
  const model: ModelClient = { modelName: "snapshot", async complete() {
    active++;
    maxActive = Math.max(maxActive, active);
    await new Promise((resolve) => setTimeout(resolve, 10));
    active--;
    return { content: "ok", reportedModel: "snapshot", promptTokens: 10, completionTokens: 10, finishReason: "stop" };
  } };
  const guarded = budgetModel(model, path, "snapshot");
  await Promise.all([guarded.complete(request, signal), guarded.complete(request, signal), guarded.complete(request, signal)]);
  assert.equal(maxActive, 1);
  assert.equal(JSON.parse(readFileSync(path, "utf8")).calls.length, 3);
});

test("invalid ledgers are rejected before any request", async () => {
  let calls = 0;
  const model: ModelClient = { modelName: "snapshot", async complete() { calls++; return { content: "" }; } };
  for (const invalid of [{ calls: [{ cost: -1, status: "complete" }] }, { calls: {} }]) {
    await assert.rejects(() => budgetModel(model, ledger(invalid), "snapshot").complete(request, signal), /Invalid campaign budget ledger/);
  }
  assert.equal(calls, 0);
});
