const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
function load(name) {
    const context = vm.createContext({console});
    vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'qml', name), 'utf8').replace(/^\.pragma library\s*/m, ''), context);
    return context;
}
const spoken = load('SpokenAudio.js');
const api = load('Spotify.js');
const plain = x => JSON.parse(JSON.stringify(x));
const book = spoken.normalize({audiobook:{id:'A12',name:'Book',type:'audiobook',authors:[{name:'Author'}],uri:'spotify:audiobook:A12'}}, 'audiobook');
assert.equal(book.subtitle, 'Author');
assert.equal(book.kind, 'audiobook');
assert.equal(spoken.playbackOptions(book, 'dev', false), null);
const episode = spoken.normalize({id:'E12',type:'episode',name:'Episode',show:{id:'S12',name:'Podcast'},uri:'spotify:episode:E12',duration_ms:60000,resume_point:{resume_position_ms:25000}}, 'episode');
assert.equal(episode.subtitle, 'Podcast');
assert.equal(episode.itemId, 'E12');
assert.equal(episode.resume, 25000);
assert.deepEqual(plain(spoken.playbackOptions(episode, 'dev', true)), {uris:['spotify:episode:E12'],position_ms:25000,device_id:'dev'});
assert.deepEqual(plain(spoken.playbackOptions(episode, '-1', false)), {uris:['spotify:episode:E12'],position_ms:0});
const chapter = spoken.normalize({id:'C12',type:'chapter',name:'Chapter',chapter_number:2,uri:'spotify:episode:C12',resume_point:{fully_played:true,resume_position_ms:123},restrictions:{}}, 'chapter');
assert.equal(chapter.resume, 0);
assert.equal(chapter.chapterNumber, 2);
assert.equal(chapter.playable, true);
assert.equal(spoken.playbackOptions({...chapter,playable:false}, 'dev', true), null);
assert.equal(spoken.normalize({id:'bad/id',type:'show'}, 'show'), null);
assert.equal(spoken.normalize({id:'S12',type:'show',uri:'http://other.test'}, 'show').uri, '');
assert.equal(spoken.durationText(3661000), '1:01:01');
let request;
api._performRequest = (data, callback) => {
    request = plain(data);
    if (callback) callback(null, {audiobooks:{items:[],next:null}});
};
api.searchSpoken('book','audiobook',{limit:10,offset:20}, (err, res) => {assert.equal(err,null);assert.equal(res.items.length,0)});
assert.equal(request.url,'https://api.spotify.com/v1/search');
assert.deepEqual(request.params,{q:'book',type:'audiobook',limit:10,offset:20});
api.getSavedSpoken('show',{},()=>{});
assert.equal(request.url,'https://api.spotify.com/v1/me/shows');
api.getSavedSpoken('episode',{},()=>{});
assert.equal(request.url,'https://api.spotify.com/v1/me/episodes');
api.getSpokenChildren('audiobook','A12',{offset:0},()=>{});
assert.equal(request.url,'https://api.spotify.com/v1/audiobooks/A12/chapters');
api.getSpokenChildren('show','S12',{},()=>{});
assert.equal(request.url,'https://api.spotify.com/v1/shows/S12/episodes');
api.getSpokenDetails('chapter','C12',()=>{});
assert.equal(request.url,'https://api.spotify.com/v1/chapters/C12');
api.spokenLibraryContains('spotify:audiobook:A12',()=>{});
assert.equal(request.url,'https://api.spotify.com/v1/me/library/contains');
api.setSpokenSaved('spotify:audiobook:A12',true,()=>{});
assert.equal(request.type,'PUT');
assert.equal(request.params.uris,'spotify:audiobook:A12');
api.setSpokenSaved('spotify:audiobook:A12',false,()=>{});
assert.equal(request.type,'DELETE');
api.play({uris:['spotify:episode:E12'],position_ms:25000,device_id:'dev'},()=>{});
assert.equal(request.contentType,'application/json');
assert.deepEqual(request.postData,{uris:['spotify:episode:E12'],position_ms:25000});
assert.ok(api._scope.includes('user-read-playback-position'));
assert.equal(spoken.resumeMetadataStatus(null,{id:'E12',type:'episode',resume_point:{resume_position_ms:0}},'episode'),'available');
assert.equal(spoken.resumeMetadataStatus(null,{id:'E12',type:'episode',resume_point:{fully_played:true}},'episode'),'available');
assert.equal(spoken.resumeMetadataStatus(null,{id:'E12',type:'episode'},'episode'),'absent');
assert.equal(spoken.resumeMetadataStatus(null,{id:'E12',type:'episode',resume_point:null},'episode'),'absent');
assert.equal(spoken.resumeMetadataStatus(null,{id:'E12',type:'episode',resume_point:{}},'episode'),'invalid');
assert.equal(spoken.resumeMetadataStatus({status:403},null,'episode'),'http:403');
assert.equal(spoken.resumeMetadataStatus({status:0},null,'episode'),'http:0');
assert.equal(spoken.resumeMetadataStatus(null,null,'episode'),'invalid');
console.log('PASS: spoken audio normalization, resume, restrictions, API routes, save/remove and playback payloads');

const local = {id:'new-local',name:'Jolla (Soloist)',is_active:true};
const remote = {id:'remote',name:'Desk',is_active:false};
assert.equal(spoken.resolveDevice([local,remote],'old-local','Jolla (Soloist)').id,'new-local');
assert.equal(spoken.resolveDevice([local,remote],'remote','Desk').id,'remote');
assert.equal(spoken.resolveDevice([local,remote],'missing','Missing'),null);
assert.equal(spoken.resolveDevice([local,remote],'','').id,'new-local');
assert.equal(spoken.resolveDevice([{...local,is_restricted:true}], 'new-local','Jolla (Soloist)'),null);
assert.equal(spoken.resolveDevice([{...local,id:'other'},local], 'stale','Jolla (Soloist)'),null);
assert.equal(spoken.isSoloistPlaying({type:'playback_state',item:{uri:episode.uri},status:'playing',is_active:true},episode.uri),true);
assert.equal(spoken.isSoloistPlaying({type:'playback_state',item:{uri:'spotify:episode:other'},status:'playing',is_active:true},episode.uri),false);
assert.equal(spoken.isSoloistPlaying({type:'playback_state',item:{uri:episode.uri},status:'buffering',is_active:true},episode.uri),false);
assert.equal(spoken.isSoloistPlaying({type:'playback_state',item:{uri:episode.uri},status:'playing',is_active:false},episode.uri),false);
console.log('PASS: stale Connect IDs, restricted devices and Soloist playback confirmation');


// Mixed library responses must not leak audiobook items into podcasts.
const strict = vm.createContext({console})
vm.runInContext(fs.readFileSync('qml/SpokenAudio.js','utf8').replace(/^\.pragma library\s*/m,''),strict)
const bookItem={id:'B123',type:'audiobook',uri:'spotify:audiobook:B123',name:'Book'}
const podcast={id:'S123',type:'show',uri:'spotify:show:S123',name:'Podcast'}
assert.ok(strict.forCategory({audiobook:bookItem},'audiobook','user1'))
assert.equal(strict.forCategory({audiobook:bookItem},'show','user1'),null)
assert.equal(strict.forCategory({show:{...podcast,media_type:'audiobook'}},'show','user1'),null)
assert.equal(strict.forCategory({show:{...podcast,id:'B123',uri:'spotify:show:B123'}},'show','user1'),null)
assert.ok(strict.forCategory({show:podcast},'show','user1'))
assert.ok(strict.forCategory({show:{...podcast,id:'B123',uri:'spotify:show:B123'}},'show','user2'))
assert.equal(strict.forCategory({id:'C1',type:'episode',uri:'spotify:episode:C1',chapter_number:1},'episode','user2'),null)
assert.equal(strict.forCategory({id:'C1',type:'episode',uri:'spotify:episode:C1',chapter_number:1},'chapter','user2').kind,'chapter')
console.log('PASS: mixed books and podcasts, per-account book identity, chapter URI compatibility')
