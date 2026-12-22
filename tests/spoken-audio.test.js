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

// A book returned from the book endpoint may be represented internally as
// a show. It must remain in the book list and the same alias must not leak
// into the podcast list, even if the podcast page is opened first.
const alias={id:'BookAlias',type:'show',uri:'spotify:show:BookAlias',name:'Saved audiobook'}
let aliasBook=strict.forCategory({show:alias},'audiobook','aliasUser')
assert.equal(aliasBook.kind,'audiobook')
assert.equal(aliasBook.uri,'spotify:audiobook:BookAlias')
assert.equal(strict.forCategory({show:alias},'show','aliasUser'),null)
const mismatched={id:'BookTwo',type:'audiobook',uri:'spotify:show:InternalBookTwo'}
assert.equal(strict.forCategory(mismatched,'audiobook','aliasUser').uri,'spotify:audiobook:BookTwo')
assert.equal(strict.forCategory({show:{id:'InternalBookTwo',type:'show',uri:'spotify:show:InternalBookTwo'}},'show','aliasUser'),null)
assert.equal(strict.forCategory({id:'Song',type:'track',uri:'spotify:track:Song'},'audiobook','aliasUser'),null)
assert.equal(strict.forCategory({show:alias},'show','anotherUser').kind,'show')
let indexCalls=[], indexFinished=0
strict.indexSavedBooks('newUser',(opts,cb)=>{
    indexCalls.push(opts.offset)
    cb(null,opts.offset===0?{items:[alias],next:'next'}:{items:[mismatched],next:null})
},()=>true,()=>indexFinished++)
assert.deepEqual(indexCalls,[0,1])
assert.equal(indexFinished,1)
assert.equal(strict.forCategory({show:alias},'show','newUser'),null)
assert.ok(strict.forCategory(podcast,'show','newUser'))
strict.indexSavedBooks('newUser',()=>assert.fail('fresh completed index should be reused'),()=>true,()=>indexFinished++)
assert.equal(indexFinished,2)
strict.invalidateBookIndex()
strict.indexSavedBooks('newUser',(opts,cb)=>cb({status:429}),()=>true,err=>assert.equal(err.status,429))
assert.ok(strict.forCategory(alias,'audiobook','newUser'))
console.log('PASS: audiobook endpoint identity, legacy show aliases, canonical book URIs and paginated account-scoped index')

// Exercise the actual category-page functions, not just the normalizer.
const uiRows=[]
const uiRequests=[]
const categoryPage=vm.createContext({console,Spoken:strict,Listen:{},qsTr:s=>s,
    app:{id:'pageUser',hasValidToken:true,listening:{resumeEntry:r=>r,records:{}}},
    detail:false,isCollection:false,bookDetail:false,episodeList:false,kind:'audiobook',
    savedMode:true,submittedQuery:'',loadedEntries:[],generation:0,busy:false,offset:0,
    more:false,feedback:'',remainingPages:0,catalogueTotal:0,catalogueComplete:false,
    results:{clear(){uiRows.length=0},append(r){uiRows.push(r)},get count(){return uiRows.length}},
    Spotify:{getSavedSpoken(kind,opts,cb){uiRequests.push({kind,opts,cb})}}
})
const pageSource=fs.readFileSync('qml/pages/SpokenAudio.qml','utf8')
for (const name of ['resetList','loadMore','rebuildRows','errorMessage']) {
    const re=new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}','m')
    vm.runInContext(pageSource.match(re)[0],categoryPage)
}
categoryPage.resetList()
assert.equal(uiRequests.at(-1).kind,'audiobook')
uiRequests.at(-1).cb(null,{items:[alias],next:null,total:1})
assert.equal(uiRows.length,1)
assert.equal(JSON.parse(uiRows[0].payload).kind,'audiobook')
categoryPage.kind='show'
categoryPage.resetList()
assert.equal(uiRows.length,0)
assert.equal(uiRequests.at(-1).kind,'audiobook')
uiRequests.at(-1).cb(null,{items:[alias],next:null,total:1})
assert.equal(uiRequests.at(-1).kind,'show')
uiRequests.at(-1).cb(null,{items:[{show:alias},{show:podcast}],next:null,total:2})
assert.equal(uiRows.length,1)
assert.equal(JSON.parse(uiRows[0].payload).itemId,podcast.id)
categoryPage.kind='audiobook'
categoryPage.resetList()
uiRequests.at(-1).cb(null,{items:[alias],next:null,total:1})
assert.equal(uiRows.length,1)
assert.equal(JSON.parse(uiRows[0].payload).kind,'audiobook')
console.log('PASS: real category page switches between book and podcast without losing aliased books')

assert.equal(spoken.matchesSoloistItem({type:'playback_state',is_active:true,item:{uri:'spotify:chapter:ChapterId'}},'spotify:episode:ChapterId'),true)
assert.equal(spoken.matchesSoloistItem({type:'playback_state',is_active:true,item:{uri:'spotify:track:ChapterId'}},'spotify:episode:ChapterId'),false)
assert.equal(spoken.isSoloistPlaying({type:'playback_state',is_active:true,status:'playing',item:{uri:'spotify:chapter:ChapterId'}},'spotify:episode:ChapterId'),true)

// Preserve a real show alias separately from the canonical audiobook identity.
assert.equal(aliasBook.playbackUri,'spotify:show:BookAlias')
assert.equal(strict.forCategory(mismatched,'audiobook','aliasUser').playbackUri,'spotify:show:InternalBookTwo')
assert.equal(strict.forCategory({id:'Book3',type:'audiobook',external_urls:{spotify:'https://open.spotify.com/show/RealAlias?si=123'}},'audiobook','aliasUser').playbackUri,'spotify:show:RealAlias')
assert.equal(strict.chapterBookUri({parentKind:'audiobook',parentId:'B123'}),'spotify:show:B123')
assert.equal(strict.chapterBookUri({parentKind:'show',parentId:'B123'}),'')
assert.equal(strict.chapterBookUri({parentKind:'audiobook',parentId:'bad/id'}),'')
assert.equal(strict.matchesBookContext({type:'playback_state',is_active:true,context:{uri:'spotify:audiobook:B123'}},'spotify:show:B123'),true)
assert.equal(strict.matchesBookContext({type:'playback_state',is_active:true,context:{uri:'spotify:show:Different'}},'spotify:show:B123'),false)
console.log('PASS: separate verified audiobook playback alias and catalogue identity')

const contextItem=id=>({source:'context',item:{uri:'spotify:episode:'+id}})
const q=upcoming=>({type:'queue_changed',upcoming})
assert.deepEqual(plain(strict.nativeChapterPath(q([contextItem('C2'),contextItem('C3'),contextItem('C4')]),'spotify:chapter:C3','spotify:episode:C1')),['spotify:episode:C2','spotify:episode:C3'])
assert.deepEqual(plain(strict.nativeChapterPath(q([{...contextItem('C2'),source:'autoplay'},contextItem('C3')]),'spotify:chapter:C3','spotify:episode:C1')),[])
assert.deepEqual(plain(strict.nativeChapterPath(q([contextItem('C2'),contextItem('C2'),contextItem('C3')]),'spotify:chapter:C3','spotify:episode:C1')),[])
assert.deepEqual(plain(strict.nativeChapterPath(q([contextItem('C2'),contextItem('C3')]),'spotify:chapter:C4','spotify:episode:C1')),[])
assert.deepEqual(plain(strict.nativeChapterPath(q([contextItem('C1'),contextItem('C3')]),'spotify:chapter:C3','spotify:episode:C1')),[])
console.log('PASS: native chapter path skips only distinct context entries up to exact requested URI')
