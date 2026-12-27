// Form Kit instances use separate, locked snapshots. Both the UI ability
// and the form extension verify the binding before reading or publishing.
// No ArkTS process opens the task database or interprets recurrence rules.
import { Want } from '@kit.AbilityKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { deviceInfo } from '@kit.BasicServicesKit';

const names: string[] = ['today_tasks', 'task_list', 'week_calendar', 'quick_add', 'next_task', 'month_agenda', 'day_progress', 'assistant_entry'];
const kinds: string[] = ['today', 'list', 'fiveDays', 'quickAdd', 'nextTask', 'monthAgenda', 'dayProgress', 'assistant'];

class Day {
  from: number = 0;
  until: number = 0;
  offset: number = 0;
  date: string = '';
  privateMode: boolean = false;
}

class Payload {
  op: string = '';
  kind: string = '';
  key: string = '';
  guard: string = '';
  request: string = '';
  number: string = '';
  seq: number = 0;
  size: string = '';
  next: string = '';
  stop: boolean = false;
  identifyId: string = '';
  identifyUntil: number = 0;
  version: number = 0;
  windows: Day[] = [];
  unbound: boolean = false;
  invalid: boolean = false;
  token: string = '';
}

class Placement {
  formId: string = '';
  kind: string = '';
  key: string = '';
  guard: string = '';
  number: string = '';
  size: string = '';
  legacy: boolean = false;
  temporary: boolean = false;
  protectedMode: boolean = false;
  identifyUntil: number = 0;
  identifyId: string = '';
  confirmedDesktop: boolean = false;
  width: number = 0;
  height: number = 0;
  fontScale: number = 1;
  frame: string = '';
}

interface Inventory {
  os: string;
  hosts: Placement[];
  complete: boolean;
  pin: boolean;
  root: string;
  queued: boolean;
  frozen: string;
}

const OK = '{"ok":true}';
const FAILED = '{"ok":false}';

function root(dir: string): string {
  const path = dir + '/desk3';
  if (!fs.accessSync(path)) fs.mkdirSync(path, true);
  return path;
}

function frozen(dir: string): string {
  const path = root(dir)+'/suspended';
  if (!fs.accessSync(path)) return '';
  return fs.readTextSync(path) || 'invalid';
}

function record(dir: string, id: string): string {
  if (!/^[0-9]{1,32}$/.test(id)) throw new Error('bad placement');
  return root(dir) + '/form-' + id + '.json';
}

function atomic(path: string, data: string): void {
  const temp = path + '.' + util.generateRandomUUID(false) + '.tmp';
  const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    const bytes = util.TextEncoder.create('utf-8').encodeInto(data);
    const length = fs.writeSync(file.fd, bytes.buffer, { length: bytes.length });
    if (length !== bytes.length) throw new Error('short write');
    fs.fsyncSync(file.fd);
  } finally {
    fs.closeSync(file);
  }
  fs.renameSync(temp,path);
}

function read(dir: string, id: string): Placement | undefined {
  const path = record(dir,id);
  if (!fs.accessSync(path)) return undefined;
  return JSON.parse(fs.readTextSync(path)) as Placement;
}

function write(dir: string, host: Placement): void {
  atomic(record(dir,host.formId),JSON.stringify(host));
}

function sizeOf(dim: number): string {
  if (dim === formInfo.FormDimension.Dimension_4_4) return '4×4';
  if (dim === formInfo.FormDimension.Dimension_2_2) return '2×2';
  return '';
}

function ensure(dir: string, id: string, name: string, dim: number, legacy: boolean, temporary?: boolean, confirmed?: boolean): Placement {
  const index = names.indexOf(name);
  if (index < 0) throw new Error('unknown form');
  let h = read(dir,id);
  if (h === undefined || h.kind !== kinds[index]) {
    h = new Placement();
    h.key = util.generateRandomUUID(false);
    h.formId = id;
    h.kind = kinds[index];
    h.legacy = legacy && (index === 0 || index === 2 || index === 3);
  }
  if (dim > 0) h.size = sizeOf(dim);
  if (confirmed !== undefined) h.confirmedDesktop = confirmed;
  if (confirmed === false && h.frame) clear(h,util.generateRandomUUID(false),true);
  if (temporary !== undefined) {
    h.temporary = temporary;
    if (!legacy) h.legacy = false;
  }
  write(dir,h);
  return h;
}

function records(dir: string): Placement[] {
  const rows: Placement[] = [];
  for (const file of fs.listFileSync(root(dir))) {
    if (!/^form-[0-9]+[.]json$/.test(file)) continue;
    const item = read(dir,file.slice(5,-5));
    if (item !== undefined) rows.push(item);
  }
  return rows;
}

function current(h: Placement): Day | undefined {
  if (h.frame.length === 0) return undefined;
  const frame = JSON.parse(h.frame) as Payload;
  if (frame.guard !== h.guard || frame.key !== h.key || frame.version !== 3) return undefined;
  const now = Date.now();
  const offset = -new Date().getTimezoneOffset();
  if (h.kind === 'quickAdd' || h.kind === 'assistant') return frame.windows[0];
  return frame.windows.find((w: Day) => now >= w.from && now < w.until && w.offset === offset);
}

function visible(dir:string,h: Placement): string {
  const now = Date.now();
  const output: Record<string,Object> = {
    'kind': h.kind, 'key': h.key, 'guard': h.guard, 'number': h.number,
    'size': h.size, 'identify': h.identifyUntil > now, 'identifyId': h.identifyId
  };
  if (h.identifyUntil > now || h.temporary || h.frame.length === 0) return JSON.stringify(output);
  const w = current(h);
  const frame = JSON.parse(h.frame) as Record<string,Object>;
  if (w === undefined) {
    output['invalid'] = frame['invalid'] === true;
    output['expired'] = frame['unbound'] !== true;
    return JSON.stringify(output);
  }
  for (const k of ['font','theme','accent','opacity','header','compact','add']) {
    if (frame[k] !== undefined) output[k] = frame[k];
  }
  output['seq'] = frame['seq'];
  if(!h.protectedMode) {
    const pending: string[] = [];
    for(const job of jobs(dir)){
      try{
        const op = JSON.parse(fs.readTextSync(root(dir)+'/'+job)) as Record<string,Object>;
        if(op['key']===h.key && op['guard']===h.guard) pending.push(String(op['taskId'])+':'+String(op['occurrenceDate']??''));
      }catch(e){}
    }
    output['pending']=pending;
  }
  output['privateMode'] = h.protectedMode;
  output['data'] = w;
  return JSON.stringify(output);
}

async function publish(dir:string,h: Placement): Promise<void> {
  if (h.temporary) return;
  if (frozen(dir) || !h.confirmedDesktop) {
    await formProvider.updateForm(h.formId,formBindingData.createFormBindingData({ 'content': '' }));
    return;
  }
  await formProvider.updateForm(h.formId,formBindingData.createFormBindingData({
    'content': visible(dir,h)
  }));
  const day = current(h);
  if (day !== undefined && h.kind !== 'quickAdd' && h.kind !== 'assistant') {
    const minutes = Math.max(5,Math.ceil((day.until-Date.now())/60000));
    formProvider.setFormNextRefreshTime(h.formId,minutes).catch(() => {});
  }
}

// The lock spans native submission, not just file replacement. A late
// extension refresh therefore cannot queue plaintext behind a privacy barrier.
async function locked<T>(dir: string, work: () => Promise<T>): Promise<T> {
  const f = fs.openSync(root(dir) + '/gate', fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
  try {
    await f.lock(true);
    try { return await work(); } finally { f.unlock(); }
  } finally { fs.closeSync(f); }
}

// API 17 has lifecycle events. SDK 18/19 can query a known id.
// Do not touch RunningFormInfo or FormLocation before API 20.
export async function refreshForm(dir: string, id: string, name: string = '', dim: number = 0,
  temporary?: boolean, added: boolean = false, location?: number,width:number=0,height:number=0): Promise<void> {
  let formName = name;
  let dimension = dim;
  let desktop = location === undefined ? undefined : location === 0;
  const old = read(dir,id);
  if (deviceInfo.sdkApiVersion >= 20) {
    try {
      const info = await formProvider.getPublishedRunningFormInfoById(id);
      formName = info.formName;
      dimension = info.dimension;
      desktop = info.formLocation === formInfo.FormLocation.DESKTOP;
    } catch (e) {}
  } else if (deviceInfo.sdkApiVersion >= 18 && (!formName || !dimension)) {
    try {
      const info = await formProvider.getPublishedFormInfoById(id);
      formName = info.name;
      if (!dimension && !old) dimension = info.defaultDimension;
    } catch (e) {}
  }
  if (!formName && old !== undefined) formName = names[kinds.indexOf(old.kind)];
  if (!formName) {
    await formProvider.updateForm(id,formBindingData.createFormBindingData({ 'content': '' }));
    return;
  }
  if (deviceInfo.sdkApiVersion < 20 && desktop === undefined && added && !temporary && (!old || old.temporary)) desktop = true;
  await locked(dir,async () => {
    const item = ensure(dir,id,formName,dimension,false,temporary,desktop);
    if (width>0 && height>0) {
      item.width=width;
      item.height=height;
      write(dir,item);
    }
    await publish(dir,item);
  });
}

export function knownForms(dir:string): string[] {
  return records(dir).filter((h:Placement)=>h.confirmedDesktop && !h.temporary).map((h:Placement)=>h.formId);
}

// Only an existing v2 snapshot and a verified pre-upgrade inventory can
// create default bindings. Ordinary refreshes never grant that permission.
export async function migrateLegacyForms(dir:string, raw:string):Promise<void> {
  if (deviceInfo.sdkApiVersion < 20 || !raw) return;
  const prev = JSON.parse(raw) as Record<string,Object>;
  if (prev['version'] !== 2) return;
  const forms = await formProvider.getPublishedRunningFormInfos();
  await locked(dir,async () => {
    const marker = root(dir)+'/v2-migrated';
    if (fs.accessSync(marker)) return;
    atomic(marker,'done');
    if (records(dir).length > 0 || fs.accessSync(root(dir)+'/desktop_settings.sqlite')) return;
    for (const form of forms) {
      if (form.formLocation === formInfo.FormLocation.DESKTOP && names.includes(form.formName)) {
        ensure(dir,form.formId,form.formName,form.dimension,true,false,true);
      }
    }
  });
}

export async function removeForm(dir: string,id: string): Promise<void> {
  await locked(dir,async () => {
    const path = record(dir,id);
    if (fs.accessSync(path)) fs.unlinkSync(path);
  });
}

export function readDesktopAction(dir: string,raw: string): Record<string,Object> | undefined {
  if (frozen(dir)) return undefined;
  const input = JSON.parse(raw) as Record<string,Object>;
  const h = records(dir).find((v: Placement) => v.key === input['key']);
  if (h === undefined || h.temporary || !h.confirmedDesktop || h.guard !== input['guard']) return undefined;
  const target = input['target'];
  if(target==='edit' && h.identifyId && h.identifyId===input['identifyId']){
    locked(dir,async()=>{
      const currentHost=read(dir,h.formId);
      if(currentHost && currentHost.identifyId===input['identifyId'] && currentHost.guard===h.guard){
        currentHost.identifyUntil=0;
        currentHost.identifyId='';
        write(dir,currentHost);
        await publish(dir,currentHost);
      }
    }).catch(()=>{});
  }
  if (target !== 'edit' && h.kind !== 'quickAdd' && h.kind !== 'assistant' &&
    (Number(input['until']) <= Date.now() || input['offset'] !== -new Date().getTimezoneOffset())) return undefined;
  if (target !== 'edit' && (current(h) === undefined || h.identifyUntil > Date.now())) return undefined;
  const out: Record<string,Object> = {'action':'desktop','kind':h.kind,'key':h.key,'guard':h.guard,'issuedAt':Date.now()};
  for (const k of ['target','taskId','definitionKey','version','occurrenceDate','date','until','offset','identifyId']) {
    if (input[k] !== undefined) out[k] = input[k];
  }
  return out;
}

export async function enqueueCheck(dir: string, id: string, message: string): Promise<boolean> {
  return locked(dir,async () => {
    const event = JSON.parse(message) as Record<string,Object>;
    const raw = event['desk'];
    if (typeof raw !== 'string') return false;
    const row = readDesktopAction(dir,raw);
    const host = read(dir,id);
    if (!row || !host || row['target'] !== 'check' || host.key !== row['key'] || host.protectedMode) return false;
    const token = util.generateRandomUUID(false);
    row['launchId'] = token;
    atomic(root(dir)+'/job-'+token,JSON.stringify(row));
    return true;
  });
}

function jobs(dir:string): string[] {
  return fs.listFileSync(root(dir)).filter((name: string) => /^job-[a-f0-9-]{36}$/.test(name));
}

function openManager(request: Payload): string {
  if (deviceInfo.sdkApiVersion < 18 || kinds.indexOf(request.kind) < 0) return FAILED;
  const want: Want = {
    bundleName:'com.qinghui.tasks', abilityName:'EntryFormAbility',
    parameters: {
      'ohos.extra.param.key.module_name':'entry',
      'ohos.extra.param.key.form_name':names[kinds.indexOf(request.kind)],
      'ohos.extra.param.key.form_dimension':request.size === '4×4' ?
        formInfo.FormDimension.Dimension_4_4 : formInfo.FormDimension.Dimension_2_2
    }
  };
  formProvider.openFormManager(want);
  return OK;
}

function clear(h: Placement,next: string, hide: boolean): void {
  h.guard = next;
  h.frame = '';
  h.legacy = false;
  h.protectedMode = hide;
  h.identifyUntil = 0;
}

export async function desktopRequest(dir: string,raw: string, fontScale:number=1): Promise<string> {
  const data = JSON.parse(raw) as Payload;
  if (data.op === 'location') return JSON.stringify({ 'root':root(dir) });
  if (data.op === 'pin') return frozen(dir)?FAILED:openManager(data);
  if (data.op === 'inspect') {
    const forms: formInfo.RunningFormInfo[] = deviceInfo.sdkApiVersion >= 20 ?
      await formProvider.getPublishedRunningFormInfos() : [];
    return locked(dir,async () => {
      const entries: Placement[] = [];
      const nonDesktop = new Set<string>();
      for (const info of forms) {
        if (!names.includes(info.formName)) continue;
        if (info.formLocation !== formInfo.FormLocation.DESKTOP) {
          nonDesktop.add(info.formId);
          const prior=read(dir,info.formId);
          if (prior && prior.confirmedDesktop) {
            prior.confirmedDesktop=false;
            clear(prior,util.generateRandomUUID(false),true);
            write(dir,prior);
            await publish(dir,prior).catch(()=>{});
          }
          continue;
        }
        const active=ensure(dir,info.formId,info.formName,info.dimension,false,undefined,true);
        if(deviceInfo.sdkApiVersion >= 20){
          try{
            const rect=await formProvider.getFormRect(info.formId);
            if(rect.width>0 && rect.height>0){
              active.width=rect.width;
              active.height=rect.height;
              write(dir,active);
            }
          }catch(e){
            // A temporarily inactive launcher can omit geometry.
          }
        }
      }
      // Missing running info is not removal. Only explicitly confirmed homes
      // survive a stop, and known management/preview forms cannot reappear.
      for (const h of records(dir)) {
        if (nonDesktop.has(h.formId) || h.temporary || !h.confirmedDesktop) continue;
        h.frame = '';
        h.fontScale=fontScale;
        entries.push(h);
      }
      const inventory: Inventory = {
        os:'ohos',root:root(dir),pin:deviceInfo.sdkApiVersion>=18,
        hosts:entries,complete:true,queued:jobs(dir).length>0,frozen:frozen(dir)
      };
      return JSON.stringify(inventory);
    });
  }
  return locked(dir,async () => {
    if (data.op === 'freeze' || data.op === 'resume' || data.op === 'reset') {
      const path=root(dir)+'/suspended';
      if (!data.token) return FAILED;
      if (data.op === 'freeze') {
        atomic(path,data.token);
        if (frozen(dir)!==data.token) return FAILED;
        for(const row of records(dir)) {
          if (row.confirmedDesktop) await publish(dir,row).catch(()=>{});
        }
      } else {
        if (frozen(dir)!==data.token) return FAILED;
        if (data.op === 'reset') {
          for(const row of records(dir)) {
            clear(row,util.generateRandomUUID(false),true);
            write(dir,row);
          }
          for(const file of jobs(dir)) fs.unlinkSync(root(dir)+'/'+file);
        }
        fs.unlinkSync(path);
        if (frozen(dir)) return FAILED;
        for(const row of records(dir)) {
          if (row.confirmedDesktop) await publish(dir,row).catch(()=>{});
        }
      }
      return JSON.stringify({'ok':true,'token':data.token});
    }
    if (frozen(dir)) return FAILED;
    if (data.op === 'queue') {
      const actions: Record<string,Object>[]=[];
      for(const f of jobs(dir)){
        try{
          const action=JSON.parse(fs.readTextSync(root(dir)+'/'+f)) as Record<string,Object>;
          if(action && 'job-'+String(action['launchId'])===f) actions.push(action);
        }catch(e){
          // One corrupt receipt must not block unrelated valid commands.
        }
      }
      const result: Record<string,Object> = {'actions':actions};
      return JSON.stringify(result);
    }
    if (data.op === 'ack' && /^[a-f0-9-]{36}$/.test(data.token)) {
      const path = root(dir)+'/job-'+data.token;
      if(fs.accessSync(path)) fs.unlinkSync(path);
      return OK;
    }
    const all = records(dir);

    const host = all.find((h: Placement) => h.key === data.key);
    if (!host || host.guard !== data.guard || host.temporary || !host.confirmedDesktop) return FAILED;
    if (data.op === 'protect') {
      const input = JSON.parse(raw) as Record<string,Object>;
      clear(host,data.next,input['private'] === true);
      write(dir,host);
      if (read(dir,host.formId)?.guard !== data.next) return FAILED;
      await publish(dir,host).catch(() => {});
      return OK;
    }
    if (data.op === 'identify') {
      for (const other of all) {
        if (other.identifyUntil > 0 && (!data.stop || (other.key===data.key && other.identifyId===data.identifyId))) {
          other.identifyId='';
          other.identifyUntil = 0;
          write(dir,other);
          await publish(dir,other).catch(() => {});
        }
      }
      if (data.stop) return OK;
      host.number = data.number;
      host.identifyId = data.identifyId;
      host.identifyUntil = data.identifyUntil;
      write(dir,host);
      const id = host.formId;
      setTimeout(() => {
        refreshForm(dir,id).catch(() => {});
      },30100);
      await publish(dir,host);
      return OK;
    }
    if (data.op !== 'publish' || data.version !== 3 || data.kind !== host.kind) return FAILED;
    if (host.frame && (JSON.parse(host.frame) as Payload).seq > data.seq) return FAILED;
    if (host.protectedMode && !data.unbound) {
      const map = JSON.parse(raw) as Record<string,Object>;
      if (map['private'] !== true) return FAILED;
      for (const day of data.windows) {
        if (Object.keys(day).some((k:string) =>
          !['date','from','until','offset','title','total','private','invalid'].includes(k))) return FAILED;
      }
    }
    host.legacy = false;
    host.frame = raw;
    host.number = data.number;
    write(dir,host);
    await publish(dir,host);
    return OK;
  });
}
