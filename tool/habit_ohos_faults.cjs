// Host fault injection against the actual ETS handler. Only the OS bindings
// are fake; transpile production code using the repository's TypeScript.
// Usage: node tool/habit_ohos_faults.cjs (after installing web/admin).
const assert = require('node:assert/strict');
const fs = require('node:fs');
const ts = require('../web/admin/node_modules/typescript');
const {test}=require('node:test');
const source = fs.readFileSync('ohos/entry/src/main/ets/platform/NativeSurfacesHandler.ets','utf8');
const js = ts.transpileModule(source, {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
function fixture(){
 const physical=new Map(),disk=new Map();
 let calls=0,drop=false,uncertain=false,denyCancel=false;
 const reminderAgentManager={
  ReminderType:{REMINDER_TYPE_CALENDAR:1},TimeZoneType:{SYSTEM_TIME_ZONE:1},
  getAllValidReminders:async()=>{if(uncertain)throw Error('unknown');return [...physical.values()]},
  publishReminder:async req=>{
   const id=++calls;
   physical.set(id,{reminderId:id,reminderReq:req});
   if(drop){drop=false;throw Error('lost response')}
   return id;
  },
  cancelReminder:async id=>{if(denyCancel)throw Error('cannot cancel');physical.delete(id)}
 };
 const notificationManager={isNotificationEnabled:async()=>true,SlotType:{SERVICE_INFORMATION:1},cancel:async()=>{}};
 const exports={};
 new Function('require','exports',js)(()=>({reminderAgentManager,notificationManager}),exports);
 const open=()=>{
  const h=Object.create(exports.NativeSurfacesHandler.prototype);
  h.store={get:async(k,v)=>disk.get(k)??v,put:async(k,v)=>disk.set(k,v),flush:async()=>{}};
  return h;
 };
 const plan={id:'test',taskId:'task',taskVersion:1,title:'提醒',body:'提醒',triggerAtUtcMs:Date.now()+3600000,definitionKey:'d',dataSpaceId:'s',writerGeneration:2};
 return {open,physical,plan,disk,count:()=>calls,fail:()=>drop=true,unknown:v=>uncertain=v,deny:v=>denyCancel=v};
}
test('C07 snooze is retired on completion, identity, definition or generation change',async()=>{
 for(const state of [[],[{dataSpaceId:'other'}],[{definitionKey:'other'}],[{writerGeneration:3}]]){
  const f=fixture();
  const h=f.open();
  await h.syncReminders(JSON.stringify([f.plan]),false,JSON.stringify([f.plan]));
  const records=await h.loadBindings();
  assert.equal(records.length,1);
  records[0].snoozed=true;await h.saveBindings(records);
  await f.open().syncReminders('[]',false,JSON.stringify(state.map(o=>({...f.plan,...o}))));
  assert.equal(f.physical.size,0);
 }
});
test('C07 lost publish then restart and an inconclusive OS query never double-publish',async()=>{
 const f=fixture(),json=JSON.stringify([f.plan]);
 f.fail();await f.open().syncReminders(json,false,'[]');
 assert.equal(f.physical.size,1);
 f.unknown(true);await f.open().syncReminders(json,false,'[]');
 assert.equal(f.count(),1);
 f.unknown(false);await f.open().syncReminders(json,false,'[]');
 assert.equal(f.count(),1);
 const stored=await f.open().loadBindings();
 assert.equal(stored[0].reminderId,1);
 f.deny(true);
 const report=JSON.parse(await f.open().syncReminders('[]',false,'[]'));
 assert.equal(report.cancelFailed,1);
 f.deny(false);await f.open().syncReminders('[]',false,'[]');
 assert.equal(f.physical.size,0);
});
