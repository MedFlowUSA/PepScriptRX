import { useState } from 'react';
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
