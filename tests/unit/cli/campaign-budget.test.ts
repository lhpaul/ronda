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
    await assert.rejects(() => budgetModel(model, path).complete(request, signal));
    const entry = JSON.parse(readFileSync(path, "utf8")).calls[0];
    assert.equal(entry.status, "reserved");
    assert.ok(entry.cost > 0.064);
  }
});

test("per-request and cumulative caps prevent calls", async () => {
  let calls = 0;
  const model: ModelClient = { modelName: "snapshot", async complete() { calls++; return { content: "" }; } };
  await assert.rejects(() => budgetModel(model, ledger()).complete({ systemPrompt: "x".repeat(300_000), userPrompt: "" }, signal));
  await assert.rejects(() => budgetModel(model, ledger({ calls: [{ cost: 0.45, status: "complete" }] })).complete(request, signal));
  assert.equal(calls, 0);
});
