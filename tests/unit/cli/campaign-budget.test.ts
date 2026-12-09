import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { budgetModel } from "../../../src/cli/campaign-budget.js";
import type { ModelClient } from "../../../src/inference/model-client.js";

function ledger(initial: unknown = { calls: [] }): string {
  const path = join(mkdtempSync(join(tmpdir(), "ronda-budget-test-")), "ledger.json");
  writeFileSync(path, JSON.stringify(initial));
  return path;
}
const request = { systemPrompt: "hello", userPrompt: "world" };
const signal = new AbortController().signal;

test("budget reserves before calling and records truncation and conservative usage", async () => {
  const path = ledger();
  const model: ModelClient = { modelName: "snapshot", async complete() {
    const reserved = JSON.parse(readFileSync(path, "utf8")).calls[0];
    assert.equal(reserved.status, "reserved");
    assert.ok(reserved.cost > 0.064);
    return { content: "result", reportedModel: "snapshot", completionTokens: 30, finishReason: "length" };
  } };
  await budgetModel(model, path, "snapshot").complete(request, signal);
  const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
  assert.equal(entry.status, "complete");
  assert.equal(entry.finishReason, "length");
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
    assert.equal(entry.status, "reserved");
    assert.ok(entry.cost > 0.064);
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
      return { content: "result", reportedModel, completionTokens: 20, finishReason: "stop" };
    } };
    await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal), /different or missing model/);
    assert.equal(JSON.parse(readFileSync(path, "utf8")).calls[0].status, "complete");
  }
});

test("post-response per-call and total budget overruns are recorded and stop", async () => {
  for (const [prior, chars] of [[0, 90_000], [0.434, 50_000]]) {
    const path = ledger({ calls: prior ? [{ cost: prior, status: "complete" }] : [] });
    const model: ModelClient = { modelName: "snapshot", async complete() {
      return { content: "x".repeat(chars), reportedModel: "snapshot", completionTokens: 100, finishReason: "stop" };
    } };
    await assert.rejects(() => budgetModel(model, path, "snapshot").complete(request, signal), /budget exceeded/);
    assert.equal(JSON.parse(readFileSync(path, "utf8")).calls.at(-1).status, "complete");
  }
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
    return { content: "ok", reportedModel: "snapshot", completionTokens: 10, finishReason: "stop" };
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
