import { useEffect,useState } from 'react';
import DashLayout from '../../components/layout/DashLayout';
import { supabase } from '../../lib/supabase';
type Entry={id:string;rep_id:string;commission_role:string;margin:number;commission_rate:number;commission_amount:number;status:string;payout_date:string|null};
type Order={id:string;created_at:string;status:string;payment_status:string;rep_id:string;subtotal:number;discount:number;cost_of_goods:number;commissionable:number;split:{rep_rate:number;override_rate:number;platform_rate:number}|null;commissions:Entry[];adjustments:{type:string;amount_cents:number;reason:string;occurred_at:string}[]};
type Data={can_manage:boolean;representatives:{id:string;name:string;code:string;path:string;login_ready:boolean;rate:number;override_rate:number}[];orders:Order[]};
const money=(n:number)=>new Intl.NumberFormat('en-US',{style:'currency',currency:'USD'}).format(Number(n)||0);
export default function PureSalesDashboard({owner=false}:{owner?:boolean}) {
  const [data,setData]=useState<Data|null>(null),[error,setError]=useState(''),[copied,setCopied]=useState('');
  useEffect(()=>{let mounted=true;void supabase?.rpc('pure_sales_dashboard').then(({data,error})=>{if(!mounted)return;if(error)setError(error.message);else setData(data);});return()=>{mounted=false;};},[]);
  const base=owner?'/admin':'/rep';
  const entries=data?.orders.flatMap(o=>o.commissions)??[];
  return <DashLayout title="Pure Peptide Labs · Sales & commissions" navItems={[{label:'Dashboard',path:base,icon:'◈'},{label:'Pure sales',path:base+'/pure-sales',icon:'P'}]}>
    {error&&<p role="alert">{error}</p>}
    {!data&&!error&&<p>Loading your store records…</p>}
    {data&&<div style={{display:'grid',gap:20,minWidth:0}}>
      <p>Commissionable amount = merchandise subtotal − discounts − cost of goods, with a minimum of zero. Shipping is excluded. Commissions are earned only after verified payment.</p>
      <div style={{display:'flex',gap:24,flexWrap:'wrap'}}><strong>Pending: {money(entries.filter(e=>e.status==='pending').reduce((n,e)=>n+Number(e.commission_amount),0))}</strong><strong>Paid: {money(entries.filter(e=>['paid','sent'].includes(e.status)).reduce((n,e)=>n+Number(e.commission_amount),0))}</strong></div>
      {data.representatives.map(r=><section className="card" key={r.id} style={{padding:20,minWidth:0}}>
        <h2>{r.name}</h2><p>{Number(r.rate)*100}% representative · {Number(r.override_rate)*100}% Lily override</p>
        <p>{r.login_ready?'Portal account attached':'Login pending confirmed email'}</p>
        <a style={{overflowWrap:'anywhere'}} href={r.path}>{window.location.origin+r.path}</a>
        <div style={{marginTop:12}}><button className="btn btn-primary" onClick={()=>{void navigator.clipboard.writeText(window.location.origin+r.path).then(()=>setCopied(r.id)).catch(()=>setError('Copy is unavailable. Select and copy the link above.'));}}>{copied===r.id?'Copied':'Copy storefront link'}</button></div>
      </section>)}
      <h2>Orders & commission history</h2>
      {!data.orders.length&&<p>No attributed orders yet.</p>}
      {data.orders.map(o=><section className="card" key={o.id} style={{padding:20}}>
        <h3>Order {o.id.slice(0,8)} · {new Date(o.created_at).toLocaleDateString()}</h3>
        <p>{o.status.replaceAll('_',' ')} · Payment: {o.payment_status??'unpaid'} · Rep: {data.representatives.find(r=>r.id===o.rep_id)?.name??'Lily Graham'}</p>
        <p>{money(o.subtotal)} − {money(o.discount)} discounts − {money(o.cost_of_goods)} costs = <strong>{money(o.commissionable)} commissionable</strong></p>
        {o.split&&<p>Order allocation: {o.split.rep_rate*100}% rep · {o.split.override_rate*100}% Lily override · {o.split.platform_rate*100}% platform</p>}
        {!o.commissions.length&&<p>No earned commission recorded. {['canceled','cancelled','rejected'].includes(o.status)?'Canceled orders do not earn commissions.':'Awaiting verified payment.'}</p>}
        {o.commissions.map(e=><div key={e.id} style={{padding:'12px 0',borderTop:'1px solid var(--border)'}}><strong>{e.commission_role==='override_owner'?'Lily override':'Representative commission'}: {money(e.commission_amount)}</strong><div>{money(e.margin)} × {Number(e.commission_rate)*100}% · {e.status}{e.payout_date?` · Paid ${e.payout_date}`:''}</div></div>)}
        {o.adjustments.map((a,i)=><p key={i} role="status">Adjustment: {a.type} · {money(a.amount_cents/100)} · {a.reason.replaceAll('_',' ')}. Original commission entries remain in the audit history; final adjustments follow platform reconciliation.</p>)}
      </section>)}
    </div>}
  </DashLayout>;
}
