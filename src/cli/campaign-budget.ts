import { readFileSync, writeFileSync } from "node:fs";
import type { ModelClient } from "../inference/model-client.js";

// Campaign-specific international Qwen Plus prices, deliberately conservative
// for output (thinking rate), and the operator-approved spending limits.
export const CAMPAIGN_MAX_OUTPUT_TOKENS = 16_000;
const INPUT_USD_PER_MILLION = 0.4;
const OUTPUT_USD_PER_MILLION = 4;
const MAX_CALL_USD = 0.10;
const MAX_CAMPAIGN_USD = 0.50;
const CHARS_PER_TOKEN_ESTIMATE = 3;

/** Conservative campaign ledger: in-flight and failed requests retain their reservation. */
export function budgetModel(model: ModelClient, path: string, expectedModel: string): ModelClient {
  let tail = Promise.resolve();
  return {
    modelName: model.modelName,
    async complete(request, signal) {
      let release: () => void = () => undefined;
      const previous = tail;
      tail = new Promise<void>((resolve) => { release = resolve; });
      await previous;
      try {
        signal.throwIfAborted();
        const ledger = JSON.parse(readFileSync(path, "utf8")) as { calls: Array<{ cost: number; status: string; finishReason?: string }> };
        if (!Array.isArray(ledger.calls) || ledger.calls.some((call) => !Number.isFinite(call.cost) || call.cost < 0)) {
          throw new Error("Invalid campaign budget ledger");
        }
        const inputCost = (request.systemPrompt.length + request.userPrompt.length) / CHARS_PER_TOKEN_ESTIMATE * INPUT_USD_PER_MILLION / 1_000_000;
        const reservation = inputCost + CAMPAIGN_MAX_OUTPUT_TOKENS * OUTPUT_USD_PER_MILLION / 1_000_000;
        const spent = ledger.calls.reduce((sum, call) => sum + call.cost, 0);
        if (reservation > MAX_CALL_USD || spent + reservation > MAX_CAMPAIGN_USD) throw new Error("Campaign budget limit prevents request");
        const entry: { cost: number; status: string; finishReason?: string; inputChars: number; outputChars?: number; completionTokens?: number } = { cost: reservation, status: "reserved", inputChars: request.systemPrompt.length + request.userPrompt.length };
        ledger.calls.push(entry);
        writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
        const completion = await model.complete(request, signal);
        if (!Number.isSafeInteger(completion.completionTokens) || (completion.completionTokens ?? -1) < 0 ||
            (completion.completionTokens ?? 0) > CAMPAIGN_MAX_OUTPUT_TOKENS || completion.finishReason === undefined) {
          throw new Error("Missing or invalid completion usage or finish reason; reservation retained");
        }
        entry.cost = inputCost + Math.max(completion.completionTokens ?? 0, completion.content.length / CHARS_PER_TOKEN_ESTIMATE) * OUTPUT_USD_PER_MILLION / 1_000_000;
        entry.outputChars = completion.content.length;
        entry.completionTokens = completion.completionTokens;
        entry.status = "complete";
        entry.finishReason = completion.finishReason;
        writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
        if (entry.cost > MAX_CALL_USD || ledger.calls.reduce((sum, call) => sum + call.cost, 0) > MAX_CAMPAIGN_USD) {
          throw new Error("Campaign budget exceeded");
        }
        if (completion.reportedModel !== expectedModel) {
          throw new Error("Provider reported a different or missing model identity");
        }
        return completion;
      } finally { release(); }
    },
  };
}
