import { readFileSync, writeFileSync } from "node:fs";
import { ModelClientError, type ModelClient, type ModelCompletion } from "../inference/model-client.js";

// Campaign-specific international Qwen Plus prices, deliberately conservative
// for output (thinking rate), and the operator-approved spending limits.
export const CAMPAIGN_MAX_OUTPUT_TOKENS = 16_000;
const INPUT_USD_PER_MILLION = 0.4;
const OUTPUT_USD_PER_MILLION = 4;
const MAX_CALL_USD = 0.10;
const MAX_CAMPAIGN_USD = 0.50;
// Assume content tokens do not exceed UTF-8 bytes; the provider does not guarantee this bound.
// Reserve an additional 1,024 tokens for chat framing and special tokens.
const INPUT_FRAMING_ALLOWANCE_TOKENS = 1_024;

/** Independently enforces the per-call and cumulative post-response limits. */
export function campaignCostExceeded(callCost: number, totalCost: number): boolean {
  return callCost > MAX_CALL_USD || totalCost > MAX_CAMPAIGN_USD;
}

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
        if (ledger.calls.some((call) => call.status === "reserved" || call.status === "failed")) {
          throw new Error("Campaign ledger contains an uncertain or failed call");
        }
        const inputTokenBound = Buffer.byteLength(request.systemPrompt, "utf8") + Buffer.byteLength(request.userPrompt, "utf8") + INPUT_FRAMING_ALLOWANCE_TOKENS;
        const inputCost = inputTokenBound * INPUT_USD_PER_MILLION / 1_000_000;
        const reservation = inputCost + CAMPAIGN_MAX_OUTPUT_TOKENS * OUTPUT_USD_PER_MILLION / 1_000_000;
        const spent = ledger.calls.reduce((sum, call) => sum + call.cost, 0);
        if (reservation > MAX_CALL_USD || spent + reservation > MAX_CAMPAIGN_USD) throw new Error("Campaign budget limit prevents request");
        const entry: { cost: number; status: string; finishReason?: string; inputChars: number; inputTokenBound: number; promptTokens?: number; outputChars?: number; completionTokens?: number; reasoningTokens?: number } = { cost: reservation, status: "reserved", inputChars: request.systemPrompt.length + request.userPrompt.length, inputTokenBound };
        ledger.calls.push(entry);
        writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
        let completion: ModelCompletion;
        try {
          completion = await model.complete(request, signal);
        } catch (error) {
          if (error instanceof ModelClientError && error.usage) {
            const { promptTokens, completionTokens, reasoningTokens } = error.usage;
            if (Number.isSafeInteger(promptTokens) && (promptTokens ?? -1) >= 0 &&
                Number.isSafeInteger(completionTokens) && (completionTokens ?? -1) >= 0) {
              entry.promptTokens = promptTokens;
              entry.completionTokens = completionTokens;
              if (Number.isSafeInteger(reasoningTokens) && (reasoningTokens ?? -1) >= 0) entry.reasoningTokens = reasoningTokens;
              const outputTokens = Math.max(completionTokens ?? 0, reasoningTokens ?? 0);
              entry.cost = Math.max(reservation, ((promptTokens ?? 0) * INPUT_USD_PER_MILLION + outputTokens * OUTPUT_USD_PER_MILLION) / 1_000_000);
            }
            entry.status = "failed";
            writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
          }
          throw error;
        }
        if (Number.isSafeInteger(completion.promptTokens) && (completion.promptTokens ?? -1) >= 0 &&
            Number.isSafeInteger(completion.completionTokens) && (completion.completionTokens ?? -1) > CAMPAIGN_MAX_OUTPUT_TOKENS) {
          entry.promptTokens = completion.promptTokens;
          entry.completionTokens = completion.completionTokens;
          entry.cost = Math.max(reservation, ((completion.promptTokens ?? 0) * INPUT_USD_PER_MILLION + (completion.completionTokens ?? 0) * OUTPUT_USD_PER_MILLION) / 1_000_000);
          entry.status = "failed";
          writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
          throw new Error("Missing or invalid completion usage or finish reason; reservation retained");
        }
        if (!Number.isSafeInteger(completion.promptTokens) || (completion.promptTokens ?? -1) < 0 ||
            !Number.isSafeInteger(completion.completionTokens) || (completion.completionTokens ?? -1) < 0 ||
            (completion.completionTokens ?? 0) > CAMPAIGN_MAX_OUTPUT_TOKENS ||
            typeof completion.finishReason !== "string" || completion.finishReason.trim() === "") {
          if (Number.isSafeInteger(completion.promptTokens) && (completion.promptTokens ?? -1) >= 0) {
            entry.promptTokens = completion.promptTokens;
            entry.cost += Math.max(0, (completion.promptTokens ?? 0) - inputTokenBound) * INPUT_USD_PER_MILLION / 1_000_000;
          }
          if (Number.isSafeInteger(completion.completionTokens) && (completion.completionTokens ?? -1) >= 0) {
            entry.completionTokens = completion.completionTokens;
            entry.cost += Math.max(0, (completion.completionTokens ?? 0) - CAMPAIGN_MAX_OUTPUT_TOKENS) * OUTPUT_USD_PER_MILLION / 1_000_000;
          }
          entry.status = "failed";
          writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
          throw new Error("Missing or invalid completion usage or finish reason; reservation retained");
        }
        entry.cost = ((completion.promptTokens ?? 0) * INPUT_USD_PER_MILLION + (completion.completionTokens ?? 0) * OUTPUT_USD_PER_MILLION) / 1_000_000;
        entry.promptTokens = completion.promptTokens;
        entry.outputChars = completion.content.length;
        entry.completionTokens = completion.completionTokens;
        const budgetExceeded = campaignCostExceeded(entry.cost, ledger.calls.reduce((sum, call) => sum + call.cost, 0));
        const inputBoundExceeded = (completion.promptTokens ?? 0) > inputTokenBound;
        const identityMismatch = completion.reportedModel !== expectedModel;
        entry.status = budgetExceeded || inputBoundExceeded || identityMismatch ? "failed" : "complete";
        entry.finishReason = completion.finishReason;
        writeFileSync(path, JSON.stringify(ledger, null, 2) + "\n", { mode: 0o600 });
        if (budgetExceeded) {
          throw new Error("Campaign budget exceeded");
        }
        if (inputBoundExceeded) throw new Error("Campaign input token bound exceeded");
        if (identityMismatch) {
          throw new Error("Provider reported a different or missing model identity");
        }
        return completion;
      } finally { release(); }
    },
  };
}
