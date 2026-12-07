const KEY = 'purepeptidelabs_rep_v1';
const WINDOW_MS = 30 * 24 * 60 * 60 * 1000;
type StorageLike = Pick<Storage,'getItem'|'setItem'>;
export function readPureReferral(storage: StorageLike, now=Date.now()): string {
  try { const value=JSON.parse(storage.getItem(KEY) ?? 'null');
    if(value && typeof value.code==='string' && value.at<=now && now-value.at<WINDOW_MS) return value.code;
  } catch { /* Storage can be unavailable. */ }
  return 'LILY60';
}
export function savePureReferral(storage:StorageLike,code:string,now=Date.now()) {
  try { storage.setItem(KEY,JSON.stringify({code,at:now})); } catch { /* Explicit links still work. */ }
}
export function withPureRep<T extends object>(cart:T,code:string) {
  const child=code!=='LILY60';
  return {...cart,rep:code,commission_owner:code,scope_code:'PUREPEPTIDELABS',
    commission_rate:child?.4:.7,direct_store_commission:child?0:.7,
    downline_commission:child?.4:0,override_commission:child?.3:0,
    parent_type:child?'pure_downline':'direct_store'};
}
