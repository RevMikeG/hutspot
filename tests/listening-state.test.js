const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
function load(file) {
    const ctx = vm.createContext({console})
    vm.runInContext(fs.readFileSync(file,'utf8').replace(/^\.pragma library\s*/m,''),ctx)
    return ctx
}
const L = load('qml/ListeningState.js')
const S = load('qml/SpokenAudio.js')
const Local = load('qml/SoloistState.js')
const book = {itemId:'Book',kind:'audiobook',title:'My book',imageUrl:'image'}
const ch = i => L.withParent(S.normalize({id:'C'+i,type:'chapter',name:'Chapter '+i,
    uri:'spotify:episode:C'+i,duration_ms:60000,chapter_number:i+1},'chapter'),book,i)
const ep = S.normalize({id:'Episode',type:'episode',name:'Podcast episode',uri:'spotify:episode:Episode',
    duration_ms:120000,resume_point:{resume_position_ms:2000}},'episode')
let records = L.record({},ep,38000,false,1000)
assert.equal(L.resume(ep, records).resume,2000)
assert.equal(L.resume(ep, records).resumeSource,'spotify')
const absent = S.normalize({id:'Episode',type:'episode',uri:'spotify:episode:Episode',duration_ms:120000},'episode')
const zero = S.normalize({id:'Episode',type:'episode',uri:'spotify:episode:Episode',duration_ms:120000,resume_point:{resume_position_ms:0}},'episode')
const finished = S.normalize({id:'Episode',type:'episode',uri:'spotify:episode:Episode',duration_ms:120000,resume_point:{fully_played:true,resume_position_ms:120000}},'episode')
assert.equal(L.resume(absent, records).resume,38000)
assert.equal(L.resume(absent, records).resumeSource,'local')
assert.equal(L.resume(zero, records).resume,0)
assert.equal(L.resume(finished, records).completed,true)
assert.equal(L.resume(L.refreshed(ep,zero), records).resume,0)
assert.equal(L.resume(L.refreshed(ep,absent), records).resume,2000)
const withoutUri = S.normalize({id:'Episode',type:'episode',resume_point:{resume_position_ms:51000}},'episode')
assert.equal(L.refreshed(ep,withoutUri).uri,ep.uri)
assert.equal(L.refreshed(ep,withoutUri).resume,51000)
assert.equal(L.refreshed(ep,{...withoutUri,itemId:'Other'}).resume,2000)
const alternateChapter = S.normalize({id:'C0',type:'episode',uri:'spotify:chapter:C0',resume_point:{resume_position_ms:22000}},'chapter')
assert.equal(L.refreshed(ch(0),alternateChapter).kind,'chapter')
assert.equal(L.refreshed(ch(0),alternateChapter).uri,ch(0).uri)
assert.equal(L.refreshed(ch(0),alternateChapter).resume,22000)
records = L.record(records,ch(0),45000,false,2000)
assert.equal(L.lastForBook(records,'Book').entry.chapterIndex,0)
assert.equal(L.resume(ch(0),records).resume,45000)
records = L.record(records,ch(0),60000,true,3000)
assert.equal(L.resume(ch(0),records).resume,0)
assert.equal(L.lastForBook(records,'Book').completed,true)
assert.equal(L.recent(records).length,2)
const previous = {uri:ch(0).uri,status:'playing',duration:60000,position:59000,time:10000}
assert.equal(L.ended(previous,{uri:'',status:'idle',position:0},11500,false),true)
assert.equal(L.ended(previous,{uri:ch(0).uri,status:'paused',position:59000},11000,false),false)
assert.equal(L.ended(previous,{uri:ch(0).uri,status:'paused',position:60000},11500,true),false)
assert.equal(L.ended({...previous,position:30000},{uri:'',status:'idle',position:0},11500,false),false)
assert.equal(L.ended(previous,{uri:ch(1).uri,status:'playing',position:500},11500,false),true)
assert.equal(L.ended(previous,{uri:'',status:'idle',position:0},30000,false),false)
assert.equal(L.position({status:'playing',position:{position_ms:10000,timestamp_ms:10000,speed:1}},120000,15000),15000)
let q = L.queueAdd([],ep,false)
q = L.queueAdd(q,ch(0),true)
assert.equal(q[0].uri,ch(0).uri)
q = L.queueMove(q,0,1)
assert.equal(q[1].uri,ch(0).uri)

// Run the top-level QML controller JavaScript functions in a simulated
// receiver. This exercises the actual sequencing implementation, not just
// the pure helper functions.
const text = fs.readFileSync('qml/components/ListeningController.qml','utf8')
const lines = text.split('\n')
const functions = []
for (let i=0; i<lines.length; ++i) {
    if (!/^    function \w+\(/.test(lines[i])) continue
    const start=i
    if (!lines[i].trimEnd().endsWith('}')) while (++i<lines.length && lines[i] !== '    }') {}
    functions.push(lines.slice(start,i+1).join('\n'))
}
const funcs = functions.join('\n')
let now=10000, nativeBookRequests=[], played=[], nextRequests=[], deferred=null, errors=[]
const state = (entry,pos,status='playing',active=true) => ({
    type:'playback_state', status, is_active:active,
    item: entry ? {uri:entry.uri,entity_type:entry.kind,decorations:{identity:{name:entry.title},playback:{duration_ms:entry.duration}}}:null,
    position:{position_ms:pos,timestamp_ms:now,speed:status==='playing'?1:0}
})
const app = {
    id:'account',hasValidToken:true,useSoloist:true,
    controller:{localSelected:true, selectedSpokenEntry:null, playbackState:{item:null}, pendingLocalSeek:null,
        selectLocalPlayback(entry){this.selectedSpokenEntry=entry},delayedRefreshPlaybackState() {}},
    soloist:{serviceRunning:true,spokenCallback:null,snapshot:null,
        playSpoken(uri,pos,cb,bookUri,navigation) {
            nativeBookRequests.push({bookUri,navigation})
            played.push({uri,pos})
            const entry = uri === ep.uri ? ep : [ch(0),ch(1),ch(2)].find(x=>x.uri===uri)
            this.snapshot=state(entry,pos)
            cb(null)
        },
        control(args,cb){played.push({uri:args[1]});cb(null)}},
    showErrorMessage(_,err) {errors.push(err)}
}
let spotifyResume = undefined
const Spotify = {getSpokenDetails(kind,id,cb){
    const entry = id === ep.itemId ? ep : [ch(0),ch(1),ch(2)].find(x=>x.itemId===id)
    cb(null,{id,type:kind,uri:entry.uri,name:entry.title,duration_ms:entry.duration,resume_point:spotifyResume})
},getSpokenChildren(kind,id,options,cb){
    nextRequests.push(options.offset)
    const chapter = ch(options.offset)
    cb(null,{items:[{id:chapter.itemId,type:'chapter',uri:chapter.uri,name:chapter.title,
        chapter_number:chapter.chapterNumber,duration_ms:chapter.duration}],next:null})
}}
const ctx = vm.createContext({console, app, Spotify, Listen:L, Spoken:S, Local,
    account:'account', records:{}, connectBook:null, connectLast:null, connectState:null, connectSeek:null, lastSample:null, lastPlayingSample:null, lastPlayingEntry:null, activeEntry:null, pendingQueue:[],
    transitioning:false,userPaused:false,suppressedUntil:0,lastWrite:0,serial:0,resumeGuard:null,
    sleepEndUri:"",sleepDeadline:0,sleepSeconds:0,sleepTarget:"",canSleepAtEnd:true,
    queueConfig:{value:"{}",sync(){}},progressConfig:{value:'{}',sync(){}},qsTr:s=>s,Date:{now:()=>now}})
vm.runInContext(funcs,ctx)
ctx.records=L.record({},ch(0),28000,false,1)
ctx.playSpoken(ch(0),true,err=>assert.equal(err,null))
assert.deepEqual(played[0],{uri:ch(0).uri,pos:28000})
assert.equal(nativeBookRequests[0].bookUri,"spotify:show:Book")
now=20000
ctx.observe(state(ch(0),59000))
now=21500
app.soloist.snapshot=state(null,0,'idle',false)
ctx.observe(app.soloist.snapshot)
assert.equal(ctx.records[ch(0).uri].completed,true)
assert.equal(nextRequests.at(-1),1)
assert.equal(played.at(-1).uri,ch(1).uri)
assert.equal(ctx.records[ch(1).uri].entry.chapterIndex,1)
now=30000
ctx.observe(state(ch(1),44000))
ctx.pauseRequested()
now=31000
ctx.observe(state(ch(1),45000,'paused'))
assert.equal(ctx.records[ch(1).uri].position,45000)
assert.equal(played.length,2)
ctx.userSelection()
ctx.playBook(book,err=>assert.equal(err,null))
assert.equal(played.at(-1).pos,45000)
ctx.userSelection()
ctx.playSpoken(ep,true,err=>assert.equal(err,null))
assert.equal(played.at(-1).pos,2000)
now=50000
ctx.observe(state(ep,35000))
ctx.userSelection()
spotifyResume={resume_position_ms:41000,fully_played:false}
ctx.playSpoken(ep,true,err=>assert.equal(err,null))
assert.equal(played.at(-1).pos,41000)
ctx.userSelection()
spotifyResume={resume_position_ms:0,fully_played:false}
ctx.playSpoken(ep,true,err=>assert.equal(err,null))
assert.equal(played.at(-1).pos,0)
ctx.userSelection()
spotifyResume=undefined
// The chapter list identifies the partially played chapter, despite an older local bookmark.
Spotify.getSpokenChildren=(kind,id,options,cb)=>cb(null,{items:[0,1,2].map(i=>({
    id:'C'+i,type:'chapter',uri:'spotify:episode:C'+i,duration_ms:60000,
    resume_point:{resume_position_ms:i===2?17000:0,fully_played:i===0}
})),next:null})
ctx.playBook(book,err=>assert.equal(err,null))
assert.equal(played.at(-1).uri,ch(2).uri)
assert.equal(played.at(-1).pos,17000)
// Pausing during an asynchronous chapter fetch cancels advancement.
ctx.userSelection()
ctx.playSpoken(ch(0),false,err=>assert.equal(err,null))
Spotify.getSpokenChildren=(kind,id,options,cb)=>{deferred=cb}
now=60000
ctx.observe(state(ch(0),59000))
now=61500
app.soloist.snapshot=state(null,0,'idle',false)
ctx.observe(app.soloist.snapshot)
assert.equal(ctx.transitioning,true)
ctx.pauseRequested()
let count=played.length
deferred(null,{items:[{id:'C1',type:'chapter',uri:'spotify:episode:C1',duration_ms:60000}],next:null})
assert.equal(played.length,count)
assert.equal(ctx.transitioning,false)
console.log('PASS: resume persistence, book continuation, natural chapter advancement, pause cancellation, and queue order')

// Seeking to near the end must neither trigger early completion on a stale
// snapshot nor prevent natural continuation once that seek is confirmed.
now=70000
ctx.userSelection()
ctx.playSpoken(ch(0),false,err=>assert.equal(err,null))
now=74000
ctx.userSeek()
app.controller.pendingLocalSeek={uri:ch(0).uri,position:59000,issuedAt:now,acknowledged:false,until:now+12000}
let previousCount=played.length
ctx.observe(state(ch(0),20000))
assert.equal(ctx.lastSample,null)
assert.equal(played.length,previousCount)
now=74500
app.controller.pendingLocalSeek={...app.controller.pendingLocalSeek,acknowledged:true}
ctx.observe(state(ch(0),59000))
assert.equal(ctx.lastSample.position,59000)
app.controller.pendingLocalSeek=null
Spotify.getSpokenChildren=(kind,id,options,cb)=>cb(null,{items:[{
    id:'C1',type:'chapter',uri:'spotify:episode:C1',name:'Chapter 1',duration_ms:60000
}],next:null})
now=76000
app.soloist.snapshot=state(null,0,'idle',false)
ctx.observe(app.soloist.snapshot)
assert.equal(played.at(-1).uri,ch(1).uri)
console.log('PASS: confirmed near-end manual seek permits natural chapter advancement')


ctx.userSelection()
ctx.pendingQueue=[]
ctx.enqueue(ep,false)
ctx.enqueue({id:'T1',type:'track',uri:'spotify:track:T1',name:'Track one'},true)
ctx.moveQueue(0,1)
assert.equal(ctx.pendingQueue[0].uri,ep.uri)
ctx.advanceQueue()
assert.equal(played.at(-1).uri,ep.uri)
assert.equal(ctx.pendingQueue[0].uri,'spotify:track:T1')
ctx.advanceQueue()
assert.equal(played.at(-1).uri,'spotify:track:T1')
assert.equal(ctx.pendingQueue.length,0)
ctx.enqueue({id:'T2',type:'track',uri:'spotify:track:T2',name:'Track two'},true)
app.soloist.control=(args,cb)=>cb('receiver error')
ctx.advanceQueue()
assert.equal(ctx.pendingQueue.length,1,'failed play retains queue item')
assert.equal(ctx.transitioning,false)
console.log('PASS: managed queue consumes successful items and retains failed items')

// A persisted queue is separate for every account and survives reloading.
ctx.clearQueue()
ctx.enqueue(ep,false)
ctx.enqueue(ch(0),true)
ctx.loadAccount()
assert.equal(ctx.pendingQueue.map(x=>x.uri).join(','),[ch(0).uri,ep.uri].join(','))
ctx.account='other'
ctx.loadAccount()
assert.equal(ctx.pendingQueue.length,0)
ctx.enqueue(ch(1),false)
ctx.account='account'
ctx.loadAccount()
assert.equal(ctx.pendingQueue.length,2)
ctx.removeQueue(0)
ctx.loadAccount()
assert.equal(ctx.pendingQueue[0].uri,ep.uri)
ctx.clearQueue()
ctx.loadAccount()
assert.equal(ctx.pendingQueue.length,0)
assert.equal(L.restoreQueue([null,{uri:'spotify:other:bad'},ep,ep]).length,2)
assert.equal(L.restoreQueue(Array(120).fill(ep)).length,100)
console.log('PASS: persistent per-account queues, validation and capacity')

// Explicit chapter navigation, including navigating while paused.
ctx.userSelection()
ctx.activeEntry=ch(1)
app.controller.currentItem={uri:ch(1).uri,duration_ms:60000}
Spotify.getSpokenChildren=(kind,id,options,cb)=>{
    const c=ch(options.offset)
    cb(null,{items:[{id:c.itemId,uri:c.uri,type:'chapter',chapter_number:c.chapterNumber,duration_ms:c.duration}],next:null})
}
ctx.userPaused=true
assert.equal(ctx.navigateSpoken(-1),true)
assert.equal(played.at(-1).uri,ch(0).uri)

// A show detail response must not lose its position in the episode list.
const show={kind:'show',itemId:'Show',title:'Podcast'}
const listed=L.withParent(ep,show,2)
const full=S.normalize({id:ep.itemId,type:'episode',uri:ep.uri,show:{id:'Show',name:'Podcast'}},'episode')
assert.equal(L.refreshed(listed,full).chapterIndex,2)
assert.equal(L.resume(full,L.record({},listed,5000,false,now)).chapterIndex,2)
ctx.activeEntry=listed
app.controller.currentItem={uri:ep.uri,duration_ms:ep.duration}
let episodeOffset
Spotify.getSpokenChildren=(kind,id,options,cb)=>{
    assert.equal(kind,'show')
    assert.equal(id,'Show')
    episodeOffset=options.offset
    cb(null,{items:[{id:ep.itemId,type:'episode',uri:ep.uri,name:ep.title,duration_ms:ep.duration}],next:null})
}
assert.equal(ctx.navigateSpoken(1),true)
assert.equal(episodeOffset,3)
assert.equal(ctx.activeEntry.chapterIndex,3)
console.log('PASS: chapter and podcast episode navigation')

// Sleep takes precedence over natural chapter advancement and managed queue.
ctx.userSelection()
ctx.activeEntry=ch(0)
app.controller.currentItem={uri:ch(0).uri,duration_ms:60000}
ctx.startSleepAtEnd()
assert.equal(ctx.sleepEndUri,ch(0).uri)
ctx.enqueue(ep,false)
now+=15000
ctx.observe(state(ch(0),59000))
let pauseCount=0
app.controller.pause=()=>{pauseCount++;ctx.pauseRequested()}
const startsBefore=played.length
now+=1500
app.soloist.snapshot=state(null,0,'idle',false)
ctx.observe(app.soloist.snapshot)
assert.equal(pauseCount,1)
assert.equal(played.length,startsBefore)
assert.equal(ctx.pendingQueue.length,1)
assert.equal(ctx.records[ch(0).uri].completed,true)
assert.equal(ctx.sleepEndUri,'')
ctx.startSleepAtEnd()
ctx.userSelection()
assert.equal(ctx.sleepEndUri,'')
console.log('PASS: end-of-item sleep, queue preservation, manual selection cancellation')

// Natural completion survives a short buffering state and a zero-position
// terminal snapshot; a chapter missing its offset is located by its ID.
ctx.userSelection()
ctx.pendingQueue=[]
ctx.activeEntry={...ch(1),chapterIndex:-1}
app.controller.selectedSpokenEntry=ctx.activeEntry
Spotify.getSpokenChildren=(kind,id,options,cb)=>{
    const chapterRows=[0,1,2].map(i=>({id:'C'+i,type:'chapter',uri:ch(i).uri,duration_ms:60000}))
    cb(null,{items:chapterRows.slice(options.offset,options.offset+options.limit),next:null})
}
now+=10000
ctx.observe(state(ch(1),55500))
now+=2000
ctx.observe(state(ch(1),57000,'buffering'))
now+=3000
app.soloist.snapshot=state(ch(1),0,'paused')
ctx.observe(app.soloist.snapshot)
assert.equal(ctx.records[ch(1).uri].completed,true)
assert.equal(played.at(-1).uri,ch(2).uri)
const fully={...ch(0),resumeKnown:true,resumeSource:'spotify',completed:true}
const partially={...ch(1),resumeKnown:true,resumeSource:'spotify',resume:30000}
const unknown=ch(2)
const summary=L.bookProgress([fully,partially,unknown],{},3,true,null)
assert.equal(summary.percent,50)
assert.equal(summary.exact,false)
assert.equal(summary.remaining,90000)
assert.equal(L.bookProgress([fully],{},3,false,null).percent,-1)
assert.equal(L.cloudBookEntry([fully,partially,unknown]).uri,partially.uri)
assert.equal(L.episodeRows([ep,absent],{},'',4,0).length,1)
assert.equal(L.episodeRows([ep,absent],{},'podcast',1,0).length,1)
console.log('PASS: buffered natural chapter boundary, unknown offset recovery, book progress and podcast filters')

ctx.userSelection()
const anotherEpisode={id:'NextEp',type:'episode',uri:'spotify:episode:NextEp',name:'Next',duration_ms:120000,resume_point:{resume_position_ms:0}}
const earlierEpisode={id:ep.itemId,type:'episode',uri:ep.uri,duration_ms:ep.duration}
app.podcastAutoNext={value:false}
app.podcastNextOrder={value:0}
const autoEntry=L.withParent(ep,show,1)
ctx.activeEntry=autoEntry
app.controller.selectedSpokenEntry=autoEntry
const podcastStarts=played.length
now+=10000
ctx.observe(state(autoEntry,119000))
now+=1500
app.soloist.snapshot=state(null,0,'idle',false)
ctx.observe(app.soloist.snapshot)
assert.equal(played.length,podcastStarts)
ctx.userSelection()
app.podcastAutoNext.value=true
ctx.activeEntry=autoEntry
app.controller.selectedSpokenEntry=autoEntry
Spotify.getSpokenChildren=(kind,id,opts,cb)=>cb(null,{items:[anotherEpisode,earlierEpisode].slice(opts.offset,opts.offset+opts.limit),next:null})
Spotify.getSpokenDetails=(kind,id,cb)=>cb(null,id==='NextEp'?anotherEpisode:earlierEpisode)
let autoStarted=null
ctx.playSpoken=(entry,resume,cb)=>{autoStarted=entry;cb(null)}
now+=10000
ctx.observe(state(autoEntry,119000))
now+=1500
app.soloist.snapshot=state(null,0,'idle',false)
ctx.observe(app.soloist.snapshot)
assert.equal(autoStarted.uri,anotherEpisode.uri)
console.log('PASS: podcast advancement is opt-in and follows the requested order')

// A receiver may automatically leave an audiobook and start a podcast.
// The same verified device must continue the book, not the podcast.
ctx.playSpoken=undefined
vm.runInContext(funcs,ctx)
ctx.userSelection()
ctx.pendingQueue=[]
app.podcastAutoNext.value=false
app.controller.localSelected=true
Spotify.getSpokenChildren=(kind,id,opts,cb)=>cb(null,{items:[0,1,2].map(i=>({
    id:'C'+i,type:'chapter',uri:ch(i).uri,duration_ms:60000,
    resume_point:{resume_position_ms:0,fully_played:false}
})).slice(opts.offset,opts.offset+opts.limit),next:null})
Spotify.getSpokenDetails=(kind,id,cb)=>cb(null,{id,type:kind,uri:'spotify:episode:'+id,duration_ms:60000,
    resume_point:{resume_position_ms:0,fully_played:false}})
ctx.playSpoken(ch(0),false,err=>assert.equal(err,null))
now+=10000
ctx.observe(state(ch(0),59000))
now+=1500
app.soloist.snapshot=state(ep,500)
ctx.observe(app.soloist.snapshot)
assert.equal(played.at(-1).uri,ch(1).uri,'replace an automatic podcast transition on Soloist')
ctx.userSelection()
ctx.playSpoken(ch(0),false,err=>assert.equal(err,null))
now+=10000
ctx.observe(state(ch(0),45000))
now+=1500
app.soloist.snapshot=state(ep,500)
const oldCount=played.length
ctx.observe(app.soloist.snapshot)
assert.equal(played.length,oldCount,'do not override an unrelated early switch')

const remoteStarts=[]
app.deviceId={value:'phone'}
app.controller.localSelected=false
app.controller.delayedRefreshPlaybackState=()=>{}
const web=(entry,pos,id='phone',playing=true)=>({
    device:{id,is_active:true}, item:entry && {uri:entry.uri,duration_ms:entry.duration},
    is_playing:playing,progress_ms:pos,repeat_state:'off'
})
Spotify.play=(options,cb)=>{remoteStarts.push(JSON.parse(JSON.stringify(options)));cb(null)}
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
now+=1500
ctx.observeConnect(web(ep,500))
assert.equal(remoteStarts.length,1)
assert.equal(remoteStarts[0].device_id,'phone')
assert.equal(remoteStarts[0].uris[0],ch(1).uri)
assert.equal(ctx.connectBook.entry.uri,ch(1).uri)
now+=1000
ctx.observeConnect(web({...ch(1),uri:'spotify:chapter:C1'},500))
assert.equal(ctx.connectBook.confirmed,true,'receiver chapter aliases match')
now+=10000
ctx.observeConnect(web(ch(1),59000))
now+=1500
ctx.observeConnect(web(ch(2),500))
assert.equal(remoteStarts.length,1,'already playing next chapter must not restart')
assert.equal(ctx.connectBook.entry.uri,ch(2).uri)

ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
ctx.pauseRequested()
now+=1500
ctx.observeConnect(web(ep,500))
assert.equal(remoteStarts.length,1,'explicit pause cancels chapter advancement')
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
now+=1500
ctx.observeConnect(web(ep,500,'speaker'))
assert.equal(remoteStarts.length,1,'never transfer or play on a different receiver')
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
ctx.userSelection()
now+=1500
ctx.observeConnect(web(ep,500))
assert.equal(remoteStarts.length,1,'manual skip cancels continuation')
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),20000))
now+=1500
ctx.observeConnect(web(ep,500))
assert.equal(remoteStarts.length,1,'midchapter switch is not a natural boundary')
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),20000))
ctx.rememberConnectSeek(ch(0).uri,59000)
now+=1000
ctx.observeConnect(web(ch(0),59000))
now+=1500
ctx.observeConnect(web(ep,500))
assert.equal(remoteStarts.length,2,'confirmed remote near-end seek allows advancement')
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
Spotify.getMyDevices=cb=>cb(null,{devices:[{id:'phone',is_active:true}]})
now+=1500
ctx.observeConnect(null)
assert.equal(remoteStarts.length,3,'empty state requires confirmation of same active device')
console.log('PASS: automatic podcast fallback, chapter aliases, selected Connect receiver, pause, skip, seek, and natural-only advancement')

// A podcast might start during the asynchronous next-chapter lookup.
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
let nextReply
const fetchBefore=Spotify.getSpokenChildren
Spotify.getSpokenChildren=(kind,id,opts,cb)=>{nextReply=()=>fetchBefore(kind,id,opts,cb)}
now+=1500
ctx.observeConnect(web(null,0,'phone',false))
assert.equal(ctx.transitioning,true)
now+=500
ctx.observeConnect(web(ep,250))
nextReply()
assert.equal(remoteStarts.length,4,'idle followed by autoplay during lookup still advances the book')
ctx.userSelection()
ctx.armConnectBook(ch(0),'phone')
now+=10000
ctx.observeConnect(web(ch(0),59000))
now+=1500
ctx.observeConnect(web(ep,500))
ctx.pauseRequested()
nextReply()
assert.equal(remoteStarts.length,4,'late lookup must not restart a paused receiver')
console.log('PASS: receiver autoplay race and asynchronous pause cancellation')

app.controller.localSelected=true
Spotify.getSpokenChildren=fetchBefore
ctx.userSelection()
ctx.pendingQueue=[]
ctx.enqueue(ep,false)
ctx.playSpoken(ch(0),false,err=>assert.equal(err,null))
now+=10000
ctx.observe(state(ch(0),59000))
now+=1500
app.soloist.snapshot=state(ep,72000)
ctx.observe(app.soloist.snapshot)
assert.equal(played.at(-1).uri,ch(1).uri)
assert.equal(ctx.pendingQueue.length,1)
assert.equal(ctx.pendingQueue[0].uri,ep.uri)
now+=10000
ctx.observe(state(ch(1),59000))
now+=1500
app.soloist.snapshot=state(ep,72000)
ctx.observe(app.soloist.snapshot)
assert.equal(played.at(-1).uri,ch(2).uri)
assert.equal(ctx.pendingQueue.length,1)
now+=10000
ctx.observe(state(ch(2),59000))
now+=1500
app.soloist.snapshot=state(ep,72000)
ctx.observe(app.soloist.snapshot)
assert.equal(ctx.pendingQueue.length,0,'queue advances at final chapter')
assert.equal(played.at(-1).uri,ep.uri)
assert.equal(ctx.records[ch(2).uri].entry.bookFinished,true)
console.log('PASS: resumed Spotify podcast cannot interrupt book, managed queue preserved until final chapter')

// Native collection identity is retained through resume, chapter lookup,
// and new playback snapshots with episode-shaped audiobook chapters.
const realAliasBook={...book,playbackUri:'spotify:show:NativeAlias'}
const nativeChapter=L.withParent(ch(0),realAliasBook,0)
assert.equal(L.refreshed(nativeChapter,alternateChapter).parentPlaybackUri,'spotify:show:NativeAlias')
assert.equal(L.resume(nativeChapter,L.record({},nativeChapter,12000,false,1)).parentPlaybackUri,'spotify:show:NativeAlias')
ctx.userSelection()
ctx.activeEntry=nativeChapter
const nativeNext={...state(ch(1),0),item:{...state(ch(1),0).item,entity_type:'episode'},context:{uri:'spotify:show:NativeAlias'}}
ctx.records={}
app.controller.selectedSpokenEntry=nativeChapter
const recognized=ctx.snapshotEntry(nativeNext)
assert.equal(recognized.parentKind,'audiobook')
assert.equal(recognized.parentId,'Book')
assert.equal(recognized.parentPlaybackUri,'spotify:show:NativeAlias')
assert.equal(recognized.kind,'chapter')
assert.notEqual(ctx.snapshotEntry({...nativeNext,context:{uri:'spotify:show:Other'}}).parentKind,'audiobook')
console.log('PASS: native show alias preserves audiobook identity across new chapter snapshots')
