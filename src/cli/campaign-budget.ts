import { readFileSync, writeFileSync } from "node:fs";
import type { ModelClient } from "../inference/model-client.js";

// Campaign-specific international Qwen Plus prices, deliberately conservative
// for output (thinking rate), and the operator-approved spending limits.
export const CAMPAIGN_MAX_OUTPUT_TOKENS = 16_000;
const INPUT_USD_PER_MILLION = 0.4;
const OUTPUT_USD_PER_MILLION = 4;
const MAX_CALL_USD = 0.10;
const MAX_CAMPAIGN_USD = 0.50;
// Qwen's byte-based tokenizer cannot emit more content tokens than UTF-8 bytes.
// Reserve an additional 1,024 tokens for chat framing and special tokens.
const INPUT_FRAMING_ALLOWANCE_TOKENS = 1_024;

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
        const inputTokenBound = Buffer.byteLength(request.systemPrompt, "utf8") + Buffer.byteLength(request.userPrompt, "utf8") + INPUT_FRAMING_ALLOWANCE_TOKENS;
        const inputCost = inputTokenBound * INPUT_USD_PER_MILLION / 1_000_000;
        const reservation = inputCost + CAMPAIGN_MAX_OUTPUT_TOKENS * OUTPUT_USD_PER_MILLION / 1_000_000;
        const spent = ledger.calls.reduce((sum, call) => sum + call.cost, 0);
        if (reservation > MAX_CALL_USD || spent + reservation > MAX_CAMPAIGN_USD) throw new Error("Campaign budget limit prevents request");
        const entry: { cost: number; status: string; finishReason?: string; inputChars: number; inputTokenBound: number; promptTokens?: number; outputChars?: number; completionTokens?: number } = { cost: reservation, status: "reserved", inputChars: request.systemPrompt.length + request.userPrompt.length, inputTokenBound };
        ledger.calls.push(entry);
        writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
        const completion = await model.complete(request, signal);
        if (!Number.isSafeInteger(completion.promptTokens) || (completion.promptTokens ?? -1) < 0 ||
            !Number.isSafeInteger(completion.completionTokens) || (completion.completionTokens ?? -1) < 0 ||
            (completion.completionTokens ?? 0) > CAMPAIGN_MAX_OUTPUT_TOKENS ||
            typeof completion.finishReason !== "string" || completion.finishReason.trim() === "") {
          throw new Error("Missing or invalid completion usage or finish reason; reservation retained");
        }
        entry.cost = ((completion.promptTokens ?? 0) * INPUT_USD_PER_MILLION + (completion.completionTokens ?? 0) * OUTPUT_USD_PER_MILLION) / 1_000_000;
        entry.promptTokens = completion.promptTokens;
        entry.outputChars = completion.content.length;
        entry.completionTokens = completion.completionTokens;
        entry.status = "complete";
        entry.finishReason = completion.finishReason;
        writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
        if (entry.cost > MAX_CALL_USD || ledger.calls.reduce((sum, call) => sum + call.cost, 0) > MAX_CAMPAIGN_USD) {
          throw new Error("Campaign budget exceeded");
        }
        if ((completion.promptTokens ?? 0) > inputTokenBound) throw new Error("Campaign input token bound exceeded");
        if (completion.reportedModel !== expectedModel) {
          throw new Error("Provider reported a different or missing model identity");
        }
        return completion;
      } finally { release(); }
    },
  };
}
