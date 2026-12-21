const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const soloist = fs.readFileSync('qml/components/Soloist.qml', 'utf8')
const devices = fs.readFileSync('qml/pages/Devices.qml', 'utf8')
const stateSource = fs.readFileSync('qml/SoloistState.js', 'utf8').replace(/^\.pragma library\s*/m, '')
const State = vm.createContext({})
vm.runInContext(stateSource, State)
function method(source, name) {
    return source.match(new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}', 'm'))[0]
}
let requests = [], results = [], polls = 0
const ctx = vm.createContext({
    app:{useSoloist:true, accountDisconnected:false},
    serviceRunning:true, busy:false, spokenCallback:null,
    activationCallback:null, activationGeneration:0, activationAttempts:0,
    get activationBusy() { return this.activationCallback !== null },
    qsTr:s=>s, runCtl:(args, cb)=>requests.push({args:Array.from(args), cb}),
    activationPoll:{restart:()=>polls++, stop:()=>{}},
    rememberState:output=>{ const obj=JSON.parse(output); return State.validSnapshot(obj) ? obj : null }
})
for (const name of ['activateReceiver','verifyActivation','finishActivation'])
    vm.runInContext(method(soloist, name), ctx)
const cb = (err,state)=>results.push({err,state})
const inactive = JSON.stringify({type:'playback_state',status:'idle',is_active:false})
const active = JSON.stringify({type:'playback_state',status:'paused',is_active:true})
ctx.activateReceiver(cb)
assert.deepEqual(requests[0].args,['activate'])
requests[0].cb('')
assert.equal(polls,1)
assert.equal(results.length,0,'command acknowledgement is not activation')
ctx.verifyActivation(ctx.activationGeneration)
assert.deepEqual(requests[1].args,['now','--json'])
requests[1].cb('',inactive)
assert.equal(results.length,0,'inactive state cannot select local receiver')
ctx.verifyActivation(ctx.activationGeneration)
requests[2].cb('',active)
assert.equal(results.length,1)
assert.equal(results[0].err,'')
assert.equal(results[0].state.is_active,true)
ctx.activateReceiver(cb)
requests.at(-1).cb('Not logged in')
assert.equal(results.at(-1).err,'Not logged in')
ctx.activateReceiver(cb)
requests.at(-1).cb('')
const generation=ctx.activationGeneration
for(let i=0;i<6;i++){
    ctx.verifyActivation(generation)
    requests.at(-1).cb('',inactive)
}
assert.match(results.at(-1).err,/did not confirm/)
ctx.activateReceiver(cb)
const stale = requests.at(-1).cb
ctx.finishActivation('stopped')
ctx.activateReceiver(cb)
const pending = requests.at(-1).cb
const priorPolls=polls
stale('')
assert.equal(polls,priorPolls,'stale callback must not poll a new activation')
pending('')
ctx.serviceRunning=false
ctx.verifyActivation(ctx.activationGeneration)
assert.match(results.at(-1).err,/no longer available/)
ctx.activateReceiver(cb)
assert.match(results.at(-1).err,/unavailable/)
let localResult, selections=0, errors=0
const page = vm.createContext({
    app:{
        useSoloist:true,accountDisconnected:false,
        soloist:{serviceRunning:true,activateReceiver:cb=>localResult=cb},
        showErrorMessage:()=>errors++,
        listening:{userSelection:()=>{}},
        controller:{pendingLocalSeek:{},selectLocalPlayback:()=>selections++,updateLocalState:()=>{},reloadDevices:()=>{}}
    }
})
vm.runInContext(method(devices,'activateLocal'),page)
page.activateLocal()
localResult('pairing needed')
assert.equal(selections,0)
assert.equal(errors,1)
page.activateLocal()
localResult('',{is_active:false})
assert.equal(selections,0)
page.activateLocal()
localResult('',{is_active:true})
assert.equal(selections,1)
assert.equal(page.app.controller.pendingLocalSeek,null)
assert.match(devices,/enabled: sp == 1 && !app.soloist.activationBusy/)
assert.match(devices,/Discovered — pair or reload/)
assert.match(soloist,/\["--data-dir", StandardPaths.home \+ "\/\.local\/share\/hutspot-soloist"\]/)
console.log('PASS: activation is explicit, confirmed, bounded, and cannot change selection on failure; discovery and managed path remain distinct')

// Do not show the locally managed Soloist a second time in the Connect
// list, but preserve other Jolla-named receivers and distinct Connect IDs.
const rows=[]
const remoteList=[
    {id:'local',name:'Jolla (Soloist)',type:'Speaker',is_active:true},
    {id:'phone',name:'Jolla Phone (2026)',type:'Smartphone',is_active:false},
    {id:'other',name:'Jolla Phone (2026)',type:'Smartphone',is_active:false},
    {id:'speaker',name:'Living room',type:'Speaker',is_active:false}
]
const list=vm.createContext({
    Local:State,soloistRegistered:false,localConnectId:'',
    app:{useSoloist:true,controller:{devices:{count:remoteList.length,get:i=>remoteList[i]}},
        foundDevices:[{deviceID:'d-local',remoteName:'Jolla (Soloist)'},{deviceID:'d-other',remoteName:'Another speaker'}]},
    itemsModel:{clear(){rows.length=0},append(row){rows.push(row)},get(i){return rows[i]},get count(){return rows.length}}
})
vm.runInContext(method(devices,'refreshDevices'),list)
list.refreshDevices()
assert.equal(list.localConnectId,'local')
assert.equal(list.soloistRegistered,true)
assert.equal(rows.filter(r=>r.name==='Jolla (Soloist)').length,0)
assert.deepEqual(rows.filter(r=>r.name==='Jolla Phone (2026)').map(r=>r.deviceId),['phone','other'])
assert.equal(rows.filter(r=>r.name==='Another speaker').length,1)
assert.match(devices,/Hutspot Solo — this phone/)
assert.match(devices,/Spotify Connect devices/)
list.app.useSoloist=false
list.refreshDevices()
assert.equal(rows.filter(r=>r.name==='Jolla (Soloist)').length,1)
console.log('PASS: local receiver shown once; distinct Connect receivers remain selectable')
