import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { budgetModel, campaignCostExceeded } from '../../../src/cli/campaign-budget.js';
import { createOpenAiCompatibleClient } from '../../../src/inference/openai-compatible-client.js';
import { runBenchmarkCampaign, main } from '../../../src/cli/recall-benchmark.js';
import { loadSweepList } from '../../../src/review/sweep-categories.js';
import type { ModelClient, ModelCompletion } from '../../../src/inference/model-client.js';
import type { RondaConfig } from '../../../src/config/config.types.js';
const root=mkdtempSync(join(tmpdir(),'ronda-121-proof-'));
let index=0;
const good: ModelCompletion={content:'{"findings":[]}',reportedModel:'snapshot',promptTokens: 10, completionTokens:10,finishReason:'stop'};
const req={systemPrompt:'hello',userPrompt:'world'};
const sig=new AbortController().signal;
function ledger(data: unknown={calls:[]}) {const p=join(root,`${index++}.json`);writeFileSync(p,JSON.stringify(data));return p;}
async function paired(name:string,where:string, bad:()=>Promise<unknown>, fixed:()=>Promise<unknown>) {
 const reason = name.startsWith('ledger ') ? 'Invalid campaign budget ledger'
  : ['uncertain ledger','failed ledger'].includes(name) ? 'Campaign ledger contains an uncertain or failed call'
  : ['per-call reservation','total reservation'].includes(name) ? 'Campaign budget limit prevents request'
  : ['missing token usage','negative token usage','excess token usage','missing input usage','negative input usage','missing finish reason','empty finish reason','whitespace finish reason'].includes(name) ? 'Missing or invalid completion usage or finish reason'
  : ['post-call cost','post-total cost'].includes(name) ? 'Campaign budget exceeded'
  : name === 'input bound exceeded' ? 'Campaign input token bound exceeded'
  : name === 'model identity' ? 'Provider reported a different or missing model identity'
  : name.startsWith('reasoning ') ? 'Unexpected reasoning in non-thinking campaign'
  : name.startsWith('suite ') ? '--paired-suite requires'
  : name.startsWith('unpaired ') ? '--budget-ledger and --expected-model require'
  : '--paired requires';
 let failed=false,passed=false;
 try{await bad()}catch(error){failed=error instanceof Error && error.message.includes(reason)}
 try{await fixed();passed=true}catch{}
 if(!failed || !passed) throw new Error(`proof failed ${name}: ${failed}/${passed}`);
 console.log(`| ${name} | ${where} | rejected | accepted |`);
}
function call(data:unknown, response:ModelCompletion=good, request=req) {const model:ModelClient={modelName:'snapshot',async complete(){return response}};return budgetModel(model,ledger(data),'snapshot').complete(request,sig)}
const cases: Array<[string, unknown, ModelCompletion, typeof req, unknown, ModelCompletion, typeof req]> = [
 ['ledger calls type',{calls:{}},good,req,{calls:[]},good,req],
 ['ledger non-finite cost',{calls:[{cost:null}]},good,req,{calls:[{cost:0}]},good,req],
 ['ledger negative cost',{calls:[{cost:-1}]},good,req,{calls:[{cost:0}]},good,req],
 ['uncertain ledger',{calls:[{cost:0.064,status:'reserved'}]},good,req,{calls:[{cost:0.064,status:'complete'}]},good,req],
 ['failed ledger',{calls:[{cost:0.064,status:'failed'}]},good,req,{calls:[{cost:0.064,status:'complete'}]},good,req],
 ['per-call reservation',{calls:[]},good,{systemPrompt:'x'.repeat(300000),userPrompt:''},{calls:[]},good,req],
 ['total reservation',{calls:[{cost:0.45}]},good,req,{calls:[{cost:0.40}]},good,req],
 ['missing input usage',{calls:[]},{...good,promptTokens:undefined},req,{calls:[]},good,req],
 ['negative input usage',{calls:[]},{...good,promptTokens:-1},req,{calls:[]},good,req],
 ['missing token usage',{calls:[]},{...good,promptTokens: 10, completionTokens:undefined},req,{calls:[]},good,req],
 ['negative token usage',{calls:[]},{...good,promptTokens: 10, completionTokens:-1},req,{calls:[]},good,req],
 ['excess token usage',{calls:[]},{...good,promptTokens: 10, completionTokens:16001},req,{calls:[]},good,req],
 ['missing finish reason',{calls:[]},{...good,finishReason:undefined},req,{calls:[]},good,req],
 ['empty finish reason',{calls:[]},{...good,finishReason:''},req,{calls:[]},good,req],
 ['whitespace finish reason',{calls:[]},{...good,finishReason:'  '},req,{calls:[]},good,req],
 ['input bound exceeded',{calls:[]},{...good,promptTokens:1035},req,{calls:[]},good,req],
 ['model identity',{calls:[]},{...good,reportedModel:'other'},req,{calls:[]},good,req],
];
console.log('| Isolated violation | Guard location | Planted | Corrected |\n| --- | --- | --- | --- |');
const budgetLines: Record<string, number> = {
 'ledger calls type':33, 'ledger non-finite cost':33, 'ledger negative cost':33, 'uncertain ledger':36, 'failed ledger':36, 'per-call reservation':43, 'total reservation':43,
 'missing input usage':75, 'negative input usage':75, 'missing token usage':76, 'negative token usage':76, 'excess token usage':66, 'missing finish reason':78, 'empty finish reason':78, 'whitespace finish reason':78,
 'input bound exceeded':96, 'model identity':97,
};
for(const [name,data,response,request,fixData,fixResponse,fixRequest] of cases) await paired(name,`src/cli/campaign-budget.ts:${budgetLines[name]}`,()=>call(data,response,request),()=>call(fixData,fixResponse,fixRequest));
for (const [name,badCall,badTotal,goodCall,goodTotal] of [
 ['post-call cost',0.101,0.101,0.1,0.101],
 ['post-total cost',0.09,0.501,0.09,0.5],
] as const) {
 const check = async (callCost:number,totalCost:number) => {if(campaignCostExceeded(callCost,totalCost)) throw new Error('Campaign budget exceeded')};
 await paired(name,'src/cli/campaign-budget.ts:17',()=>check(badCall,badTotal),()=>check(goodCall,goodTotal));
}
for(const [name,msg,usage] of [['reasoning content',{content:'ok',reasoning_content:'unexpected'},{completion_tokens:10}],['reasoning tokens',{content:'ok'},{completion_tokens:10,completion_tokens_details:{reasoning_tokens:1}}]] as const){
 const fake=(message:unknown,u:unknown)=>createOpenAiCompatibleClient({apiKey:'fixture',baseUrl:'https://fixture.invalid',modelName:'snapshot',maxOutputTokens:16000,fetchImpl:async()=>new Response(JSON.stringify({model:'snapshot',choices:[{message,finish_reason:'stop'}],usage:u}),{status:200})});
 await paired(name,'src/inference/openai-compatible-client.ts:116',()=>fake(msg,usage).complete(req,sig),()=>fake({content:'ok'},{completion_tokens:10}).complete(req,sig));
}
const config={model:{apiKey:'fixture',baseUrl:'https://fixture.invalid',modelName:'snapshot'},passTimeoutMs:5000,maxPatchChars:400000,durabilityMode:'default',durabilityModeDefault:false} as RondaConfig;
const deps={loadConfig:()=>config,createModel:()=>({modelName:'snapshot',async complete(){return good}}),loadSweepList};
const base={manifestPath:'tests/fixtures/recall-benchmark/manifest.json',patchesPath:'tests/fixtures/recall-benchmark/patches.json',paired:true,expectedModel:'snapshot',budgetLedgerPath:ledger(),outputFilePath:join(root,'out.json'),versionAttestation:'fixture',runs:1};
const valid=async()=>{const rc=await runBenchmarkCampaign({...base,budgetLedgerPath:ledger()},deps);if(rc!==0)throw Error('valid run failed')};
for(const [name,variation] of [['missing ledger',{budgetLedgerPath:undefined}],['missing output',{outputFilePath:undefined}],['missing attestation',{versionAttestation:undefined}],['blank attestation',{versionAttestation:'  '}],['fixture recall response',{responsePath:'fixture.json'}],['fixture precision response',{precisionResponsePath:'fixture.json'}],['previous summary',{previousSummaryPath:'summary.json'}],['missing expected model',{expectedModel:undefined}],['conflicting sweep mode',{sweepMode:'off' as const}]] as const) await paired(name,'src/cli/recall-benchmark.ts:1617',()=>runBenchmarkCampaign({...base,...variation},deps),valid);
const unpaired={manifestPath:base.manifestPath,patchesPath:base.patchesPath,runs:2,outputFilePath:base.outputFilePath};
const validUnpaired=async()=>{const rc=await runBenchmarkCampaign(unpaired,deps);if(rc!==0)throw Error('valid unpaired failed')};
for(const [name,variation] of [['unpaired ledger',{budgetLedgerPath:ledger()}],['unpaired model',{expectedModel:'snapshot'}]] as const) await paired(name,'src/cli/recall-benchmark.ts:1614',()=>runBenchmarkCampaign({...unpaired,...variation},deps),validUnpaired);
for(const [name,args] of [['suite quality',['--quality']],['suite manifest',['--manifest','bad']],['suite patches',['--patches','bad']]] as const){const baseArgs=['--paired-suite','--expected-model','snapshot','--output-file',join(root,'suite'),'--budget-ledger',ledger(),'--version-attestation','fixture','--runs','1'];await paired(name,'src/cli/recall-benchmark.ts:1742',()=>main([...baseArgs,...args],deps),async()=>{const rc=await main([...baseArgs],deps);if(rc!==0)throw Error('valid suite failed')});}
const suiteArgs=['--paired-suite','--expected-model','snapshot','--output-file',join(root,'more-suite'),'--budget-ledger',ledger(),'--version-attestation','fixture','--runs','1'];
for (const [name,flag] of [['suite expected model','--expected-model'],['suite output','--output-file']] as const) {
  const bad=[...suiteArgs];const at=bad.indexOf(flag);bad.splice(at,2);
  await paired(name,'src/cli/recall-benchmark.ts:1742',()=>main(bad,deps),async()=>{const rc=await main(suiteArgs,deps);if(rc!==0)throw Error('valid suite failed')});
}
