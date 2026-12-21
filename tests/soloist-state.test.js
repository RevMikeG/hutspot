const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const local = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, '../qml/SoloistState.js'), 'utf8').replace(/^\.pragma library\s*/m, ''), local);
const state = {
    type:'playback_state', status:'playing', is_active:true, volume:81,
    item:{uri:'spotify:episode:abc12',entity_type:'episode',decorations:{
        identity:{name:'Chapter'}, playback:{duration_ms:180000},
        parent:{entity:{decorations:{identity:{name:'Book'}}}}
    }},
    position:{position_ms:22000},options:{repeat:'off',shuffle:false}
};
assert.equal(local.validSnapshot(state), true);
assert.equal(local.selectLocal(true,true,'Jolla (Soloist)','Desk'),true);
assert.equal(local.selectLocal(true,true,'Desk','Jolla (Soloist)'),false);
assert.equal(local.selectLocal(true,true,'','Jolla (Soloist)'),true);
assert.equal(local.selectLocal(false,true,'Jolla (Soloist)','Jolla (Soloist)'),false);
assert.equal(local.selectLocal(true,false,'Jolla (Soloist)','Jolla (Soloist)'),false);
assert.equal(local.boundedVolume(120),100);
assert.equal(local.boundedVolume(-2),0);
const seed = {uri:state.item.uri,kind:'chapter',title:'Chapter',subtitle:'Book',duration:180000,imageUrl:'https://example.test/cover'};
const playing = local.convert(state,{id:'device-1',name:'Jolla (Soloist)'},null,seed);
assert.equal(playing.item.type,'chapter');
assert.equal(playing.item.show.name,'Book');
assert.equal(playing.item.name,'Chapter');
assert.equal(playing.item.images[0].url,seed.imageUrl);
assert.equal(playing.device.id,'device-1');
assert.equal(playing.device.volume_percent,81);
assert.equal(playing.is_playing,true);
assert.equal(playing.progress_ms,22000);
const paused = local.convert({...state,status:'paused',volume:25}, playing.device, playing.item,seed);
assert.equal(paused.is_playing,false);
assert.equal(paused.device.volume_percent,25);
assert.equal(local.convert({...state,is_active:false},null,null,null),null);
assert.equal(local.convert({...state,type:'unexpected'},null,null,null),null);
assert.equal(local.convert({...state,status:'buffering'},null,null,null).is_playing,true);

// An explicit local start can seed the screen before device discovery finishes.
assert.equal(local.selectLocal(true,true,'','No device',true),true);
assert.equal(local.selectLocal(false,true,'','No device',true),false);
assert.equal(local.selectLocal(true,false,'','No device',true),false);
const pending = {uri:state.item.uri,position:90000,until:10000};
assert.equal(local.reconcileSeek(pending,state.item.uri,22000,5000).position,90000);
assert.equal(local.reconcileSeek(pending,state.item.uri,91000,5000).pending,null);
assert.equal(local.reconcileSeek(pending,state.item.uri,22000,10000).position,22000);
assert.equal(local.reconcileSeek(pending,'spotify:episode:other',123,5000).pending,null);

console.log('PASS: local target selection, spoken snapshot, pause, volume and remote-device isolation');


// A real Soloist playhead is an anchor, unchanged between polls.
const now = 1750000000000;
const anchored = {...state,position:{position_ms:22000,timestamp_ms:now,speed:1}};
assert.equal(local.positionAt(anchored,180000,now+6000),28000);
assert.equal(local.convert(anchored,null,null,seed,now+6000).progress_ms,28000);
assert.equal(local.positionAt(anchored,180000,now+11000),33000);
assert.equal(local.positionAt({...anchored,status:'paused'},180000,now+12000),22000);
assert.equal(local.positionAt({...anchored,status:'buffering'},180000,now+12000),22000);
assert.equal(local.positionAt({...anchored,position:{...anchored.position,speed:1.5}},180000,now+4000),28000);
assert.equal(local.positionAt(anchored,24000,now+10000),24000);
assert.equal(local.positionAt(anchored,180000,now-2000),22000);
const missing = {...state,position:{position_ms:0,speed:1}};
const fallback = local.withPositionAnchor(missing,null,now);
const repeated = local.withPositionAnchor({...state,position:{position_ms:0,speed:1}},fallback,now+1500);
assert.equal(repeated.position.timestamp_ms,now);
assert.equal(local.positionAt(repeated,180000,now+6000),6000);
const jumped = local.withPositionAnchor({...state,position:{position_ms:45000,speed:1}},repeated,now+7500);
assert.equal(local.positionAt(jumped,180000,now+9000),46500);
assert.equal(local.positionForPoint(150,300,10,10,180000),90000);
assert.equal(local.positionForPoint(-5,300,10,10,180000),0);
assert.equal(local.positionForPoint(350,300,10,10,180000),180000);
const seek = {uri:state.item.uri, position:90000, issuedAt:now+3000, acknowledged:false, until:now+15000};
assert.ok(local.reconcileSeek(seek,seek.uri,90000,now+4000,{position_ms:90000,timestamp_ms:now+4000}).pending,
    'do not confirm an undispatched seek');
const accepted = {...seek,acknowledged:true};
assert.ok(local.reconcileSeek(accepted,seek.uri,90000,now+5000,{position_ms:22000,timestamp_ms:now}).pending,
    'natural interpolation from an old anchor is not a confirmation');
assert.equal(local.reconcileSeek(accepted,seek.uri,92000,now+5000,{position_ms:90000,timestamp_ms:now+4100}).pending,null);
assert.equal(local.reconcileSeek(accepted,seek.uri,22000,now+15000,{position_ms:22000,timestamp_ms:now}).timedOut,true);
console.log('PASS: timestamp-anchored progress, paused state, missing timestamps, touch mapping, and actual seek confirmation');

const fresh={...state,position:{position_ms:22000,timestamp_ms:now,speed:1}}
const web={device:{id:'alias',name:'Jolla Phone (2026)',is_active:true},item:{uri:fresh.item.uri,duration_ms:180000},progress_ms:22000,is_playing:true}
assert.equal(local.matchingActiveReceiver(fresh,web,now,now),true)
assert.equal(local.matchingActiveReceiver({...fresh,is_active:false},web,now,now),false)
assert.equal(local.matchingActiveReceiver(fresh,{...web,item:{uri:'spotify:track:Different'}},now,now),false)
assert.equal(local.matchingActiveReceiver(fresh,{...web,progress_ms:50000},now,now),false)
assert.equal(local.matchingActiveReceiver(fresh,web,now-7000,now),false)
assert.equal(local.matchingActiveReceiver(fresh,{...web,is_playing:false},now,now),false)
assert.equal(local.matchingActiveReceiver(fresh,{...web,item:{...web.item,uri:'spotify:chapter:abc12'}},now,now),true)
console.log('PASS: fresh same-item active state verifies local Connect alias without name guesses')
