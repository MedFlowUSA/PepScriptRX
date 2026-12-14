import { useState, type CSSProperties } from 'react';
import './PureChristmas.css';
export const PURE_CHRISTMAS_END = Date.parse('2027-01-01T08:00:00Z');
export function isPureChristmasActive(now = Date.now()) { return now >= Date.parse('2026-12-14T08:00:00Z') && now < PURE_CHRISTMAS_END; }
export function PureChristmasBanner() {
 const [copied,setCopied]=useState(false);
 return <aside className="ppl-christmas-banner" aria-label="Christmas promotion"><span aria-hidden="true">&#10022;</span><p><strong>A little Christmas cheer &middot; 25% off</strong><span>Use promo code <b>PURECHRISTMAS</b> at checkout.</span></p><button type="button" onClick={()=>{void navigator.clipboard.writeText('PURECHRISTMAS').then(()=>setCopied(true)).catch(()=>setCopied(false));}}>{copied?'Copied!':'Copy PURECHRISTMAS'}</button><span className="ppl-sr" role="status">{copied?'Promo code copied':''}</span><a href="#christmas-offer">Offer details</a></aside>;
}
const posters = [
 ['Pure_Santa_25_Off_QR.png','Santa celebrates the Pure Peptide Labs Christmas sale: 25% off'],
 ['Pure_Elf_Christmas_Sale_QR.png','Elf Christmas sale poster: 25% off at Pure Peptide Labs'],
 ['Pure_Christmas_Wish_List_QR.png','Pure Peptide Labs Christmas wish list and 25% off sale'],
 ['Pure_Grinch_Christmas_Sale_QR.png','Grinch Christmas sale poster: 25% off at Pure Peptide Labs'],
];
export function PureChristmasPosters({second=false}:{second?:boolean}) {
 return <section className="ppl-holiday ppl-shell" aria-label={second?'More Christmas posters':'Christmas at Pure'}>
 <header><p className="ppl-eyebrow">Christmas at Pure Peptide Labs</p><h2>{second?'Make room for a little cheer.':'A festive little extra.'}</h2><p>Use <strong>PURECHRISTMAS</strong> for 25% off eligible merchandise at checkout.</p></header>
 <div className="ppl-holiday-posters">{posters.slice(second?2:0,second?4:2).map(([file,alt])=><a key={file} href="#collection" aria-label={alt+' - shop the collection'}><img src={'/brands/purepeptidelabs/christmas/'+file} alt={alt} loading="lazy" width="1080" height="1500"/><span>Shop with PURECHRISTMAS &rarr;</span></a>)}</div>
 {!second&&<p className="ppl-holiday-terms" id="christmas-offer">Through December 31, 2026, 11:59 p.m. Pacific. Pure Peptide Labs customer orders only. Shipping excluded. Cannot be combined with other codes; the better single offer applies instead of collection savings. Existing eligibility and review requirements apply.</p>}
 </section>;
}

export function PureChristmasNews() {
 return <section className="ppl-holiday ppl-shell" aria-label="The Holiday News"><a className="ppl-holiday-news" href="#collection" aria-label="Christmas savings: shop Pure with code PURECHRISTMAS"><img src="/brands/purepeptidelabs/christmas/holiday-news-sale.png" alt="The Holiday News: Christmas savings are here. Use PURECHRISTMAS for 25% off eligible merchandise through December 31, 2026." width="1216" height="1296" loading="lazy"/><span>Shop with PURECHRISTMAS &rarr;</span></a></section>;
}

function ChristmasTree() {
 return <svg viewBox="0 0 140 190" focusable="false" aria-hidden="true">
  <ellipse cx="70" cy="180" rx="61" ry="7" fill="#fff6db" opacity=".25"/>
  <path d="M63 145h14v32H63z" fill="#916641"/>
  <path d="M70 25 39 76h15L25 117h18L9 160h122l-34-43h18L86 76h15z" fill="#163f31" stroke="#65916b" strokeWidth="2"/>
  <path d="M70 25 39 76h15L25 117h18L9 160h61z" fill="#285c41"/>
  <path d="M44 76q26 16 52 0M31 114q39 23 78 0M18 151q52 22 104 0" fill="none" stroke="#e4bd6d" strokeWidth="3"/>
  <path d="m70 4 5 13 14 1-11 9 3 14-11-8-11 8 3-14-11-9 14-1z" fill="#ffe1a0"/>
  <g fill="#c7483c" stroke="#f5c99b" strokeWidth="1"><circle cx="65" cy="63" r="5"/><circle cx="85" cy="96" r="5"/><circle cx="51" cy="129" r="6"/><circle cx="93" cy="146" r="6"/></g>
  <g fill="#ffe5aa"><circle cx="54" cy="89" r="3"/><circle cx="76" cy="119" r="4"/><circle cx="32" cy="146" r="3"/><circle cx="83" cy="66" r="3"/><circle cx="106" cy="133" r="3"/></g>
  <rect x="19" y="164" width="30" height="18" rx="2" fill="#b63935"/><path d="M34 164v18M19 171h30" stroke="#f5d79c" strokeWidth="3"/>
  <rect x="88" y="164" width="27" height="18" rx="2" fill="#e1be7b"/><path d="M101 164v18M88 172h27" stroke="#9d3533" strokeWidth="3"/>
 </svg>;
}
export function PureChristmasDecorations() {
 const [snow,setSnow]=useState(()=>!window.matchMedia('(prefers-reduced-motion: reduce)').matches);
 return <>
  <div className="ppl-christmas-scene">
   <div className="ppl-christmas-lights" aria-hidden="true">{Array.from({length:24},(_,i)=><i key={i} style={{'--bulb-color':['#f6cf82','#e98172','#aacda0','#f6cf82'][i%4]} as CSSProperties}/>)}</div>
   <div className="ppl-christmas-tree"><ChristmasTree/></div>
   <div className="ppl-christmas-greeting"><span>THE MOST WONDERFUL TIME OF THE YEAR</span><h2>Christmas at Pure</h2><p>A little sparkle. A little cheer.</p><button type="button" aria-pressed={snow} onClick={()=>setSnow(v=>!v)}>{snow?'Pause snow':'Let it snow'}</button></div>
   <div className="ppl-christmas-tree"><ChristmasTree/></div>
  </div>
  {snow&&<div className="ppl-snowfall" aria-hidden="true">{Array.from({length:26},(_,i)=><i key={i} style={{left:((i*37)%100)+'%','--snow-size':(3+i%4)+'px','--snow-duration':(13+i%9)+'s','--snow-delay':(-i*1.9)+'s','--snow-drift':(i%2===0?35:-35)+'px'} as CSSProperties}/>)}</div>}
 </>;
}
