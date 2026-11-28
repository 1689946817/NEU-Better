import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const source = readFileSync(new URL('../assets/booking_assistant.js', import.meta.url),'utf8');
function fixture(host='book.neu.edu.cn') {
 const fields = Object.fromEntries(['trigger0',...Array.from({length:5},(_,i)=>['name0'+i,'no0'+i]).flat()].map(id=>[id,{value:'',textContent:'',dispatchEvent(){}}]));
 let validations=0, submissions=0;
 const context={location:{hostname:host,pathname:'/booking/page/rule/stadium/ypg_ymb'},today:'2026-11-25', deviceList:[{name:'1号羽毛球场',userCount:6,periodList:[{name:'15:30-17:00(学生免费)'}]}],document:{getElementById:id=>fields[id]},Event:class{},BookingAssistant:{postMessage(){}},$: {ajax(opts){opts.success({code:0,data:'order-example'});}},takeOffMark:n=>n.replace(/\(.*?\)/g,''),openBook(){},showWarn(){validations++;context.$.ajax({url:'/booking/order/stadium/createPEValidate',success(){}})},submitOrder(){submissions++;context.$.ajax({url:'/booking/order/stadium/createPE',success(){}})}};
 context.window=context;
 vm.createContext(context);vm.runInContext(source,context);
 return {api:context.NeuBookingAssistant,fields,counts:()=>[validations,submissions],context};
}
const plan={date:'2026-11-25',courts:[1],start:'15:30',end:'17:00',companions:[{name:'测试"姓名',no:'20260001'}]};
let f=fixture();assert.equal(f.api.prepare({...plan,date:'2026-11-26'}).state,'wrongDate');assert.deepEqual(f.counts(),[0,0]);
f=fixture();assert.equal(f.api.prepare({...plan,start:'17:00',end:'18:00'}).state,'unavailable');assert.deepEqual(f.counts(),[0,0]);
f=fixture('example.org');assert.equal(f.api.prepare(plan).state,'unsupported');
f=fixture();assert.equal(f.api.prepare(plan).state,'validated');assert.equal(f.fields.name00.value,plan.companions[0].name);assert.deepEqual(f.counts(),[1,0]);
f.api.prepare(plan);assert.deepEqual(f.counts(),[1,0]);
assert.equal(f.api.submit().state,'created');f.api.submit();assert.deepEqual(f.counts(),[1,1]);
f=fixture();assert.equal(f.api.prepare({...plan,companions:[]}).state,'invalid');assert.deepEqual(f.counts(),[0,0]);
f=fixture();f.context.$.ajax=opts=>opts.error({});assert.equal(f.api.prepare(plan).state,'unknown');assert.equal(f.api.submit().state,'unknown');assert.deepEqual(f.counts(),[1,0]);
console.log('Booking adapter: date, exact slot, origin, input, one-shot submission and unknown-result checks passed');

f=fixture();f.context.location.pathname += ';jsessionid=synthetic-fixture';assert.equal(f.api.prepare(plan).state,'validated');

f=fixture();f.api.prepare(plan);f.fields.name00.value='changed';assert.equal(f.api.submit().state,'invalid');assert.deepEqual(f.counts(),[1,0]);

// Slot priority comes before court priority. A longer interval is not split.
f=fixture();f.context.deviceList.push({name:'2号羽毛球场',userCount:6,periodList:[{name:'10:00-12:00'}]});
for(const prefix of ['trigger1',...Array.from({length:5},(_,i)=>['name1'+i,'no1'+i]).flat()]) f.fields[prefix]={value:'',textContent:'',dispatchEvent(){}};
const alternatives={...plan,courts:[1,2],slots:[{start:'10:00',end:'12:00'},{start:'15:30',end:'17:00'}]};
assert.equal(f.api.prepare(alternatives).court,'2号羽毛球场');
assert.equal(f.fields.trigger1.textContent,'10:00-12:00');assert.deepEqual(f.counts(),[1,0]);
f=fixture();assert.equal(f.api.prepare({...plan,slots:[{start:'10:00',end:'12:00'},{start:'15:30',end:'17:00'}]}).state,'validated');
f=fixture();f.context.deviceList[0].periodList=[{name:'10:00-11:00'},{name:'11:00-12:00'}];
assert.equal(f.api.prepare({...plan,slots:[{start:'10:00',end:'12:00'}]}).state,'unavailable');assert.deepEqual(f.counts(),[0,0]);
f=fixture();assert.equal(f.api.prepare({...plan,slots:[]}).state,'invalid');
f=fixture();assert.equal(f.api.prepare({...plan,slots:[{start:'15:30',end:'17:00'},{start:'15:30',end:'17:00'}]}).state,'invalid');

f=fixture();f.context.deviceList[0].name='12号羽毛球场';
assert.equal(f.api.prepare({...plan,courts:Array.from({length:12},(_,i)=>i+1),slots:[{start:'15:30',end:'17:00'}]}).court,'12号羽毛球场');
console.log('Alternative slots: priority, full intervals, all 12 courts and list validation passed');

const tenSlots=Array.from({length:10},(_,i)=>({start:String(i).padStart(2,'0')+':00',end:String(i+1).padStart(2,'0')+':00'}));
f=fixture();f.context.deviceList[0].periodList=[{name:'09:00-10:00'}];assert.equal(f.api.prepare({...plan,slots:tenSlots}).state,'validated');assert.deepEqual(f.counts(),[1,0]);
f=fixture();assert.equal(f.api.prepare({...plan,slots:[...tenSlots,{start:'10:00',end:'11:00'}]}).state,'invalid');assert.deepEqual(f.counts(),[0,0]);
console.log('Ten alternatives accepted; eleven rejected without validation/submission');
