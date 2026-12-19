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
