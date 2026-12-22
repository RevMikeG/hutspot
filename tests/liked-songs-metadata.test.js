const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const read = path => fs.readFileSync(path,'utf8')
const load = path => {
    const ctx=vm.createContext({})
    vm.runInContext(read(path).replace(/^\.pragma library\s*/m,''),ctx)
    return ctx
}
const Library=load('qml/LibraryState.js'), Local=load('qml/SoloistState.js'), Native=load('qml/NativePlayback.js'), Util=load('qml/Util.js')
const song=id=>({id,uri:'spotify:track:'+id,artists:[{name:'Artist '+id}],album:{name:'Album '+id},duration_ms:12345,name:id})
const json=v=>JSON.parse(JSON.stringify(v))
let pages=[], result, active=true
Library.collectLikedTracks((options,cb)=>pages.push({options,cb}),()=>active,Util.isTrackPlayable,(error,tracks)=>result={error,tracks})
assert.equal(pages[0].options.offset,0)
pages[0].cb(null,{offset:0,next:'more',items:[{track:song('A')},{track:null},{track:{...song('Blocked'),is_playable:false}},{track:{...song('Local'),is_local:true}}]})
assert.equal(pages[1].options.offset,4)
pages[1].cb(null,{offset:4,next:null,items:[{track:song('A')},{track:song('B')},{track:song('C')}]})
assert.deepEqual(json(result.tracks.map(t=>t.id)),['A','B','C'])
assert.deepEqual(json(Library.likedSequence(result.tracks,'spotify:track:B',false,Math.random).map(t=>t.id)),['B','C'])
assert.equal(Library.likedSequence(result.tracks,'spotify:track:Removed',false,Math.random).length,0)
assert.deepEqual(json(Library.likedSequence(result.tracks,'',true,()=>0).map(t=>t.id)),['B','C','A'])
result=null; pages=[]
Library.collectLikedTracks((options,cb)=>pages.push({options,cb}),()=>active,Util.isTrackPlayable,(error,tracks)=>result={error,tracks})
pages[0].cb(null,{offset:0,next:'more',items:[{track:song('A')}]})
pages[1].cb({status:429})
assert.equal(result.tracks,null)
assert.equal(result.error.status,429)
result=null;pages=[]
Library.collectLikedTracks((options,cb)=>pages.push({options,cb}),()=>active,Util.isTrackPlayable,(error,tracks)=>result={error,tracks})
active=false;pages[0].cb(null,{items:[{track:song('A')}]})
assert.equal(result,null)
// More than one normal 50-track page is sent; the UI's loaded rows are not a cap.
active=true; result=null; pages=[]
Library.collectLikedTracks((options,cb)=>pages.push({options,cb}),()=>active,Util.isTrackPlayable,(error,tracks)=>result={error,tracks})
for (const offset of [0,50,100]) {
    const p=pages.shift()
    assert.equal(p.options.offset,offset)
    p.cb(null,{offset,next:offset<100?'more':null,items:Array.from({length:offset<100?50:7},(_,i)=>({track:song('T'+(offset+i))}))})
}
assert.equal(result.tracks.length,107)
console.log('PASS: paginated Liked Songs, missing/local/unplayable items, duplicates, shuffle, cancellation and failed pages')

const qml=read('qml/components/SpotifyController.qml')
const source=name=>qml.match(new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}','m'))[0]
let calls=[], errors=[], responses=[]
const controller=vm.createContext({Library,Local,Native,Util,qsTr:s=>s,likedRequest:null,pendingShuffle:null,
    localSelected:true,localTransport:true,verifiedLocalDeviceId:'soloist',devicesModel:{count:0},
    currentPlaying:true,currentItem:song('A'),localSnapshot:{status:'playing',is_active:true},playbackState:{shuffle_state:false},
    app:{id:'account',hasValidToken:true,accountDisconnected:false,deviceId:{value:'itsOtherDevice'},deviceName:{value:'Jolla (Soloist)'},listening:{
        serial:0,userPaused:false,userSelection(){this.serial++;this.userPaused=false}},
        showErrorMessage(err,msg){errors.push(msg)}},
    Spotify:{getMySavedTracks(o,cb){responses.push(cb)},play(o,cb){calls.push({options:o,cb})}},
    refreshPlaybackState(){},reloadDevices(){},setShuffle(value,cb){calls.push({value,cb})}
})
for(const name of ['playLikedSongs','getDeviceId','checkPendingShuffle'])vm.runInContext(source(name),controller)
controller.playLikedSongs('spotify:track:B',false)
responses.shift()(null,{items:['A','B','C'].map(id=>({track:song(id)})),next:null})
assert.equal(calls.length,1)
assert.equal(calls[0].options.device_id,'soloist')
assert.deepEqual(json(calls[0].options.uris),['spotify:track:B','spotify:track:C'])
calls[0].cb(null)
assert.equal(controller.selectedMusicTrack.uri,'spotify:track:B')
assert.equal(controller.likedTrackMetadata['spotify:track:C'].artists[0].name,'Artist C')
controller.currentItem=song('B')
controller.playbackState.shuffle_state=true
controller.checkPendingShuffle()
assert.equal(calls.at(-1).value,false)
controller.playLikedSongs('',false)
controller.app.listening.userSelection()
responses.shift()(null,{items:[{track:song('Z')}]})
assert.equal(calls.length,2)
controller.verifiedLocalDeviceId=''; controller.app.deviceId.value=''; controller.playbackState.device=null
controller.playLikedSongs('',false)
assert.equal(responses.length,0)
assert.match(errors.at(-1),/Select a playback device/)
console.log('PASS: actual controller sends one complete URI list to selected receiver and cancels stale loads')

const state={type:'playback_state',status:'playing',is_active:true,volume:50,
    item:{uri:'spotify:track:A',entity_type:'track',decorations:{identity:{name:'A'},creators:[null,{entity:{decorations:{identity:{name:''}}}}],playback:{duration_ms:1000}}},
    position:{position_ms:50},options:{}}
const local=Local.convert(state,null,null,null).item
assert.equal(local.artists.length,0)
const enriched=Local.mergeTrackMetadata(local,song('A'))
assert.equal(enriched.artists[0].name,'Artist A')
assert.equal(enriched.album.name,'Album A')
assert.equal(enriched.duration_ms,1000)
assert.equal(Local.mergeTrackMetadata(local,song('B')),local)
assert.equal(Native.metadata(enriched).artists[0],'Artist A')
const spoken={uri:'spotify:episode:A',type:'chapter',name:'Chapter',show:{name:'Book'}}
assert.equal(Local.mergeTrackMetadata(spoken,song('A')),spoken)
const available=Local.convert({...state,item:{...state.item,decorations:{...state.item.decorations,creators:[{entity:{uri:'spotify:artist:Artist',decorations:{identity:{name:'Local artist'}}}}]}}},null,null,null).item
assert.equal(available.artists[0].name,'Local artist')

// Exercise the actual catalogue callback: no artwork is required for the
// artist fix, and a delayed response for another track or account is ignored.
const requests=[]
const meta=vm.createContext({Local,Native,Qt:{application:{active:true}},app:{webPlaybackAllowed:true,accountDisconnected:false},
    rawCurrentItem:local,currentItem:local,selectedMusicTrack:null,likedTrackMetadata:{},localMetadata:{item:local},localSelected:true,currentPlaying:true,metadataAccount:'account',
    artRequestedUri:'',metadataRetryAt:0,trackDetails:null,artResultUri:'',artResultImages:[],
    Spotify:{getTrack(id,o,cb){requests.push(cb)}}})
vm.runInContext(source('requestArtwork'),meta)
meta.requestArtwork()
requests.shift()(null,song('A'))
assert.equal(meta.trackDetails.artists[0].name,'Artist A')
assert.equal(meta.artResultImages.length,0)
meta.requestArtwork()
assert.equal(requests.length,0)
meta.rawCurrentItem=song('B');meta.currentItem=meta.rawCurrentItem;meta.requestArtwork()
meta.rawCurrentItem=song('C');requests.shift()(null,song('B'))
assert.equal(meta.trackDetails.uri,'spotify:track:A')
meta.rawCurrentItem=song('D');meta.currentItem=meta.rawCurrentItem;meta.requestArtwork()
meta.metadataAccount='other';requests.shift()(null,song('D'))
assert.equal(meta.trackDetails.uri,'spotify:track:A')
assert.match(read('qml/pages/MyStuff.qml'),/playLikedSongs\(r.entry.uri,false\)/)
assert.match(read('qml/pages/Home.qml'),/playLikedSongs\(row.entry.uri,false\)/)
assert.match(read('qml/components/PlaybackState.qml'),/app.controller.currentItem \|\| item/)
assert.match(read('qml/pages/Playing.qml'),/getTrackAlbumText\(\)/)
assert.doesNotMatch(read('rpm/hutspot.spec'),/^%(?:preun|postun|pretrans|posttrans)\b/m)
console.log('PASS: missing and malformed creator data, same-URI catalogue enrichment, stale reply isolation, native artist info and no uninstall script')
