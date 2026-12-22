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

list.app.useSoloist=true
list.app.controller.localConnectAliasId='phone'
list.refreshDevices()
assert.equal(rows.filter(r=>r.deviceId==='phone').length,0)
assert.equal(rows.filter(r=>r.deviceId==='other').length,1,'different ID must remain even with same name')
const controllerSource=fs.readFileSync('qml/components/SpotifyController.qml','utf8')
let chosenLocal=0, updated=0
const identity=vm.createContext({Local:State,localSelected:false,remoteTransferPending:false,remoteTransferAt:0,
    verifiedLocalDeviceId:'',localConnectAliasId:'',selectedSpokenEntry:{kind:'chapter'},
    app:{useSoloist:true,accountDisconnected:false,deviceId:{value:'phone',sync(){updated++}},
        deviceName:{value:'Jolla Phone (2026)'},soloist:{serviceRunning:true,snapshotReceivedAt:10000,
            snapshot:{type:'playback_state',status:'playing',is_active:true,item:{uri:'spotify:episode:chapter'},
                position:{position_ms:2000,timestamp_ms:10000,speed:1}}}},
    Date:{now:()=>10000},selectLocalPlayback(entry){assert.equal(entry.kind,'chapter');chosenLocal++}})
vm.runInContext(method(controllerSource,'recognizeLocalReceiver'),identity)
const web={device:{id:'phone',name:'Jolla Phone (2026)',is_active:true},item:{uri:'spotify:episode:chapter'},progress_ms:2000,is_playing:true}
identity.remoteTransferPending=true
assert.equal(identity.recognizeLocalReceiver(web),false)
identity.remoteTransferPending=false
assert.equal(identity.recognizeLocalReceiver(web),true)
assert.equal(identity.verifiedLocalDeviceId,'phone')
assert.equal(identity.localConnectAliasId,'phone')
assert.equal(chosenLocal,1)
identity.app.deviceId.value='speaker'
identity.app.deviceName.value='Living room'
assert.equal(identity.recognizeLocalReceiver(web),false)
console.log('PASS: matching active identity restores local selection, remote intent and different IDs isolated')

const spokenLib=vm.createContext({})
vm.runInContext(fs.readFileSync('qml/SpokenAudio.js','utf8').replace(/^\.pragma library\s*/m,''),spokenLib)
const spokenCalls=[]
let verifyPolls=0
const resume=vm.createContext({Spoken:spokenLib,serviceRunning:true,spokenCallback:null,spokenUri:'',
    spokenPosition:0,pollAttempts:0,spokenSeekIssued:false,spokenSeekPolls:0,spokenGeneration:0,spokenBookUri:'',spokenContextAttempt:false,qsTr:s=>s,
    runCtl(args,cb){spokenCalls.push({args:Array.from(args),cb})},
    spokenPoll:{restart(){verifyPolls++}},rememberState:output=>JSON.parse(output),finishSpoken(){}})
for (const name of ['playSpoken','startSpokenCommand']) vm.runInContext(method(soloist,name),resume)
const chapterURI='spotify:episode:ChapterId'
resume.playSpoken(chapterURI,42000,()=>{})
assert.deepEqual(spokenCalls.at(-1).args,['now','--json'])
spokenCalls.at(-1).cb(null,JSON.stringify({type:'playback_state',item:{uri:'spotify:chapter:ChapterId'},is_active:true,status:'playing'}))
assert.equal(spokenCalls.length,1)
assert.equal(verifyPolls,1)
resume.spokenCallback=null
resume.playSpoken(chapterURI,42000,()=>{})
spokenCalls.at(-1).cb(null,JSON.stringify({type:'playback_state',item:{uri:chapterURI},is_active:true,status:'paused'}))
assert.deepEqual(spokenCalls.at(-1).args,['play'])
resume.spokenCallback=null
resume.playSpoken(chapterURI,42000,()=>{})
spokenCalls.at(-1).cb(null,JSON.stringify({type:'playback_state',item:{uri:'spotify:episode:Other'},is_active:true,status:'playing'}))
assert.deepEqual(spokenCalls.at(-1).args,['play',chapterURI])
console.log('PASS: preserve native audiobook context, resume paused item and start distinct items')

// Exercise the real asynchronous collection start and resume verification.
let commands=[], completed=[], timerStarted=0
const bookUri='spotify:show:Book'
const chapter='spotify:episode:Chapter'
const nextChapter='spotify:episode:NextChapter'
const snap=(uri,context,position=0,status='playing')=>JSON.stringify({
    type:'playback_state',is_active:true,status,item:{uri},context:context?{uri:context}:null,position:{position_ms:position}
})
const player=vm.createContext({
    Spoken:spokenLib,serviceRunning:true,spokenCallback:null,spokenGeneration:0,spokenBookUri:'',spokenContextAttempt:false,
    spokenUri:'',spokenPosition:0,pollAttempts:0,spokenSeekIssued:false,spokenSeekPolls:0,
    console,qsTr:s=>s,runCtl(args,cb){commands.push({args:Array.from(args),cb})},
    spokenPoll:{restart(){timerStarted++},stop(){}},rememberState:JSON.parse
})
for (const name of ['playSpoken','startSpokenCommand','walkBookQueue','verifySpoken','finishSpoken'])
    vm.runInContext(method(soloist,name),player)
const take=(args,error='',output='')=>{
    const c=commands.shift()
    assert.ok(c,'expected '+args.join(' '))
    assert.deepEqual(c.args,args)
    c.cb(error,output)
}
const done=err=>completed.push(err)
player.playSpoken(chapter,42000,done,bookUri)
take(['now','--json'],'',snap('spotify:track:Music','spotify:album:Album'))
take(['play',bookUri])
assert.equal(completed.length,0,'collection ACK is not playback')
player.verifySpoken()
take(['now','--json'],'',snap('spotify:chapter:Chapter',bookUri))
take(['seek','42000'])
player.verifySpoken()
take(['now','--json'],'',snap('spotify:chapter:Chapter',bookUri,42000))
assert.deepEqual(completed,[''])
assert.equal(commands.length,0,'do not replace a confirmed native collection')

// Manual next in a confirmed context uses the receiver's native transport.
player.playSpoken(nextChapter,0,done,bookUri,{fromUri:chapter,direction:1})
take(['now','--json'],'',snap(chapter,bookUri,42000))
take(['next'])
player.verifySpoken()
take(['now','--json'],'',snap(nextChapter,bookUri))
assert.deepEqual(completed,['',''])

// A wrong chapter must never receive the requested seek. Fall back once,
// only after a bounded verification window.
player.playSpoken(chapter,22000,done,bookUri)
take(['now','--json'],'',snap('spotify:track:Music',null))
take(['play',bookUri])
for(let i=0;i<12;i++){
    player.verifySpoken()
    take(['now','--json'],'',snap(nextChapter,bookUri,100))
    take(['queue','80','--json'],'',JSON.stringify({type:'queue_changed',upcoming:[]}))
}
take(['play',chapter])
player.verifySpoken()
take(['now','--json'],'',snap(chapter,null))
take(['seek','22000'])
player.verifySpoken()
take(['now','--json'],'',snap(chapter,null,22000))
assert.deepEqual(completed,['','',''])

// Command rejection also tries the individual chapter, and a cancelled
// command's late response must not touch a new request for the same URI.
player.playSpoken(chapter,0,done,bookUri)
take(['now','--json'],'',snap('spotify:track:Music',null))
take(['play',bookUri],'unsupported')
take(['play',chapter])
player.verifySpoken()
const staleRead=commands.shift()
player.finishSpoken('cancelled')
player.playSpoken(chapter,0,done,bookUri)
staleRead.cb('',snap(chapter,bookUri,10000))
assert.deepEqual(commands[0].args,['now','--json'])
assert.equal(commands.length,1)
take(['now','--json'],'',snap(chapter,bookUri))
player.verifySpoken()
take(['now','--json'],'',snap(chapter,bookUri))
assert.deepEqual(completed,['','','','cancelled',''])
console.log('PASS: native book start, confirmed resume, native next, bounded wrong-chapter fallback, rejection and stale cancellation')

// A collection start may land on Chapter 1 even when the user's saved
// chapter is 14. Follow verified context entries, never issue a standalone
// play or a seek until the exact target is confirmed.
const chapterAt=n=>'spotify:episode:C'+n
const nativeQueue=(from,to,source='context')=>JSON.stringify({
    type:'queue_changed',
    upcoming:Array.from({length:to-from+1},(_,i)=>({source,item:{uri:chapterAt(from+i)}}))
})
player.playSpoken(chapterAt(14),427000,done,bookUri)
take(['now','--json'],'',snap('spotify:track:Music',null))
take(['play',bookUri])
for(let n=1;n<=13;n++){
    player.verifySpoken()
    take(['now','--json'],'',snap(chapterAt(n),bookUri))
    take(['queue','80','--json'],'',nativeQueue(n+1,18))
    take(['next'])
    assert.equal(commands.length,0)
}
player.verifySpoken()
take(['now','--json'],'',snap(chapterAt(14),bookUri))
take(['seek','427000'])
player.verifySpoken()
take(['now','--json'],'',snap(chapterAt(14),bookUri,427000))
assert.equal(completed.at(-1),'')
assert.equal(commands.length,0)
assert.equal(player.spokenWalkSteps,13)
console.log('PASS: resume Chapter 14 through 13 confirmed context skips, then seek, without replacing queue')

// Cancellation during the queue read must prevent all further skips.
player.playSpoken(chapterAt(14),427000,done,bookUri)
take(['now','--json'],'',snap('spotify:track:Music',null))
take(['play',bookUri])
player.verifySpoken()
take(['now','--json'],'',snap(chapterAt(1),bookUri))
const queueRead=commands.shift()
assert.deepEqual(queueRead.args,['queue','80','--json'])
player.finishSpoken('cancelled')
queueRead.cb('',nativeQueue(2,18))
assert.equal(commands.length,0)
assert.equal(completed.at(-1),'cancelled')

// A modified queue may contain an inserted podcast or another entry.
// Abort before issuing the second skip, falling back to the exact target.
player.playSpoken(chapterAt(14),427000,done,bookUri)
take(['now','--json'],'',snap('spotify:track:Music',null))
take(['play',bookUri])
player.verifySpoken()
take(['now','--json'],'',snap(chapterAt(1),bookUri))
take(['queue','80','--json'],'',nativeQueue(2,18))
take(['next'])
player.verifySpoken()
take(['now','--json'],'',snap(chapterAt(2),bookUri))
take(['queue','80','--json'],'',nativeQueue(3,18,'queue'))
take(['play',chapterAt(14)])
player.verifySpoken()
take(['now','--json'],'',snap(chapterAt(14),null,427000))
assert.equal(completed.at(-1),'')
assert.equal(commands.length,0)
console.log('PASS: cancel queue walk and reject modified/manual queue before further skips')
