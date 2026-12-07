import test from 'node:test';
import assert from 'node:assert/strict';
import {readPureReferral,savePureReferral,withPureRep} from '../src/lib/pureReferral.ts';
test('Pure attribution survives repeat visits, expires, and supports explicit owner links',()=>{
 const values=new Map<string,string>();const storage={getItem:(k:string)=>values.get(k)??null,setItem:(k:string,v:string)=>{values.set(k,v);}};
 assert.equal(readPureReferral(storage,100),'LILY60');
 savePureReferral(storage,'CLARASANTOYO',100);
 assert.equal(readPureReferral(storage,101),'CLARASANTOYO');
 assert.equal(readPureReferral(storage,100+31*86400000),'LILY60');
 assert.equal(readPureReferral(storage,99),'LILY60');
 savePureReferral(storage,'LILY60',102);assert.equal(readPureReferral(storage,103),'LILY60');
 const cart=withPureRep({items:[{id:'product'}],total:100},'CLARASANTOYO');
 assert.equal(cart.rep,'CLARASANTOYO');assert.equal(cart.scope_code,'PUREPEPTIDELABS');
 assert.equal(cart.commission_rate,.4);assert.equal(cart.override_commission,.3);
 assert.equal(withPureRep(cart,'LILY60').commission_rate,.7);
});
