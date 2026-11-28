import fs from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const source=fs.readFileSync(new URL('../assets/service_account_guard.js',import.meta.url),'utf8').replace('__EXPECTED_ACCOUNT__',JSON.stringify('2026001')).replace('__GUARD_NONCE__',JSON.stringify('testnonce'));
function page(username,origin='https://pass.neu.edu.cn') {
 const events={},messages=[];
 const context={location:{origin,pathname:'/tpass/login'},document:{querySelector:()=>({value:username}),addEventListener:(k,fn)=>events[k]=fn},ServiceAccountGuard:{postMessage:m=>messages.push(JSON.parse(m).status)}};context.window=context;
 vm.runInNewContext(source,context);
 let prevented=false;events.submit?.({preventDefault(){prevented=true},stopImmediatePropagation(){}});
 return {prevented,messages,events};
}
assert.equal(page('2026001').prevented,false);
assert.deepEqual(page('2026001').messages,['matched']);
assert.equal(page('2026002').prevented,true);
assert.deepEqual(page('2026002').messages,['mismatch']);
assert.equal(page('').prevented,true);
assert.equal(Object.keys(page('2026002','https://evil.invalid').events).length,0);
console.log('Official account guard: matching, different, empty and untrusted origin passed');

const events={}, messages=[]; let listeners=0;
const context={location:{origin:'https://pass.neu.edu.cn',pathname:'/tpass/login'},document:{querySelector:()=>({value:'2026001'}),addEventListener:(k,fn)=>{events[k]=fn;listeners++;}},ServiceAccountGuard:{postMessage:m=>messages.push(JSON.parse(m))}};context.window=context;
vm.runInNewContext(source,context);vm.runInNewContext(source.replace('testnonce','newnonce'),context);
events.submit({preventDefault(){},stopImmediatePropagation(){}});
assert.equal(listeners,2);assert.equal(messages[0].nonce,'newnonce');
console.log('Guard reinjection updates nonce without duplicating event handlers');
