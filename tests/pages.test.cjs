// node --test tests/pages.test.cjs (Node 18+, Bash; no network)
const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const {spawnSync} = require('node:child_process');
const path = require('node:path');
const file = path.join(__dirname, '../index.html');
function generate(config) {
  assert.ok(fs.existsSync(file), 'missing Pages generator');
  const source = fs.readFileSync(file, 'utf8').match(/<script id="generator">([\s\S]*?)<\/script>/)[1];
  return vm.runInNewContext(source + '\ngenerate(config)', {config});
}
test('one download, in order, stop on first failure and clean up', () => {
  const cmd = generate({reality:true, 'xhttp-h3':true, socks5:true});
  assert.equal(cmd.split('https://raw.githubusercontent.com/chrimast/onebox/main/install.sh').length,2);
  const script = `curl(){ echo download; while [[ $1 != -o ]]; do shift || return 3; done;
    printf '%s\\n' 'echo "$*"' 'if [[ $* == *xhttp-h3* ]]; then exit 17; fi' > "$2"; }
    ${cmd}`;
  const dir = fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'pages-'));
  try {
    const out = spawnSync('bash',['-c',script],{encoding:'utf8',env:{PATH:process.env.PATH,TMPDIR:dir},timeout:2000});
    assert.equal(out.status,17,out.stderr);
    assert.match(out.stdout,/^download\nadd --protocol reality .*\nadd --protocol xhttp-h3 .*\n$/);
    assert.deepEqual(fs.readdirSync(dir),[]);
  } finally { fs.rmSync(dir,{recursive:true,force:true}); }
});

test('only rejects conflicting transports; checks tags, ports and hopping', () => {
  const c={reality:true, 'port-reality':'443', hysteria2:true, 'port-hysteria2':'443'};
  assert.match(generate(c),/--port 443.*--port 443/);
  for (const port of ['0','-1','01','65536','1e3','22;id'])
    assert.throws(()=>generate({...c,'port-reality':port}),/端口/);
  for (const id of ['xhttp-reality','xhttp-h3','shadowsocks'])
    assert.throws(()=>generate({...c,[id]:true,['port-'+id]:'443'}),/冲突/);
  assert.throws(()=>generate({...c,'tag-hysteria2':'reality'}),/重名/);
  assert.throws(()=>generate({...c,'hop-ports':'400-500'}),/冲突/);
  assert.throws(()=>generate({...c,'hop-ports':'500-400'}),/跳跃/);
  assert.throws(()=>generate({}),/选择/);
});
test('SOCKS5 username, secret path quoted literally, plaintext excluded', () => {
  const file="/root/a' $(echo bad); x";
  const cmd=generate({socks5:true,'tag-socks5':'user','password-socks5':file,password:'secret'});
  assert.doesNotMatch(cmd,/secret/);
  const out=spawnSync('bash',['-c',`curl(){ :; }; bash(){ printf '%s\\n' "$@"; }; ${cmd}`],{encoding:'utf8'});
  assert.match(out.stdout,/--tag\nuser\n--password-file\n/);
  assert.equal(out.stdout.trim().split('\n').pop(), file);
  assert.throws(()=>generate({socks5:true,'password-socks5':'secret'}),/路径/);
});

test('TLS, SNI and protocol options stay scoped',()=>{
  const c={'xhttp-h3':true,anytls:true,'anytls-reality':true,'xhttp-reality':true,cert:'real',domain:'demo.example',validation:'http',sni:'www.example.org','enc-xhttp-reality':'none','enc-auth-xhttp-reality':'mlkem768'};
  assert.throws(()=>generate(c),/80/);
  const cmd=generate({...c,'http01-ready':true});
  assert.equal(cmd.match(/--cert real --domain demo.example --validation http --http01-ready/g).length,2);
  assert.equal(cmd.match(/--sni www.example.org/g).length,2);
  assert.doesNotMatch(cmd,/--enc-auth/);
  assert.equal(cmd.match(/--enc none/g).length,2);
  assert.doesNotMatch(generate({'anytls-reality':true}),/--sni/);
  assert.match(generate({tuic:true,cert:'real',domain:c.domain,'cf-token-file':'/root/cf'}),/--cf-token-file \/root\/cf/);
  assert.throws(()=>generate({argo:true}),/Argo/);
  assert.match(generate({argo:true,tunnel:'a.b','tunnel-token-file':'/root/t',edge:'1.1.1.1'}),/--domain a.b --tunnel-token-file \/root\/t --edge 1.1.1.1/);
});
test('CLI constraints, only handles UUID locally at the SSH prompt',()=>{
  const c={reality:true,'sni-region':'hk','sni-jobs':'8',uuid:true,address:'::1',firewall:'skip'};
  assert.match(generate(c),/read .*--sni-region hk .*--sni-jobs 8 .*--uuid "\$uuid"/);
  assert.throws(()=>generate({...c,sni:'x;id'}),/SNI/);
  assert.throws(()=>generate({...c,'sni-jobs':'17'}),/并发/);
  assert.throws(()=>generate({'xhttp-reality':true,'padding-xhttp-reality':'100-20'}),/填充/);
  assert.match(generate({shadowsocks:true,method:'aes-256-gcm'}),/--method aes-256-gcm/);
});

test('Pages entry, alternate download and management shortcuts',()=>{
  assert.match(generate({reality:true,downloader:'wget'}),/wget .* -O "\$f"/);
  const html=fs.readFileSync(file,'utf8');
  assert.ok(fs.existsSync(path.join(__dirname,'../.nojekyll')));
  assert.match(html,/https:\/\/github.com\/chrimast\/onebox\/tree\/main\/container\//);
  for(const op of ['list','links','restart','update-script','doctor','status','logs','menu','uninstall --yes'])
    assert.ok(html.includes('onebox '+op),op);
});
// Optional DOM test: npm install --prefix "$TMPDIR/onebox-web" jsdom
// NODE_PATH="$TMPDIR/onebox-web/node_modules" node --test tests/pages.test.cjs
let JSDOM;
try { ({JSDOM}=require('jsdom')); } catch (e) { if(e.code!=='MODULE_NOT_FOUND') throw e; }
test('select, edit, invalidate, copy, restore, reset', {skip:!JSDOM},async()=>{
  const {window:w}=new JSDOM(fs.readFileSync(file,'utf8'),{runScripts:'dangerously'});
  const el=id=>w.document.getElementById(id);
  const set=(id,value)=>{el(id).value=value; el(id).dispatchEvent(new w.Event('input',{bubbles:true}));};
  let copied;
  w.navigator.clipboard={writeText:async s=>{copied=s;}};
  el('socks5').click(); set('port-socks5','1080'); set('password-socks5',"/root/user's file");
  el('copy').click(); assert.match(copied,/--protocol socks5 .*--port 1080/);
  set('port-socks5','65536'); assert.ok(el('copy').disabled); assert.equal(el('output').value,'');
  el('reset').click(); assert.equal(el('socks5').checked,false);
  set('saved',copied); el('restore').click(); assert.equal(el('output').value,copied);
  assert.equal(el('port-socks5').value,'1080');
  set('saved',copied+'; echo bad'); el('restore').click(); assert.equal(el('output').value,copied);
  w.document.querySelector('[data-command="onebox list"]').click(); assert.equal(el('output').value,'onebox list');
  w.close();
});

const pair={'xhttp-reality':true,'xhttp-h3':true,'port-xhttp-reality':'443','port-xhttp-h3':'443'};
const fields={
  'xhttp-mode-xhttp-reality':'stream-up','xhttp-path-xhttp-reality':'/r',
  'flow-xhttp-reality':'xtls-rprx-vision','enc-xhttp-reality':'xorpub','enc-auth-xhttp-reality':'x25519','padding-xhttp-reality':'128',
  'xhttp-mode-xhttp-h3':'packet-up','xhttp-path-xhttp-h3':'/h',
  'flow-xhttp-h3':'xtls-rprx-vision-udp443','enc-xhttp-h3':'random','enc-auth-xhttp-h3':'mlkem768','padding-xhttp-h3':'10-50'
};
test('XHTTP shares port across transports only, with independent defaults and options',()=>{
  assert.throws(()=>generate({'xhttp-h23':true}),/选择/);
  const defaults=generate(pair).split(' && ');
  assert.match(defaults.at(-2),/--port 443$/);
  assert.match(defaults.at(-1),/--port 443 --cert self --flow none --enc none --padding off\)$/);
  const cmds=generate({...pair,...fields}).split(' && ');
  assert.match(cmds.at(-2),/--xhttp-mode stream-up --xhttp-path \/r --flow xtls-rprx-vision --enc xorpub --enc-auth x25519 --padding 128$/);
  assert.match(cmds.at(-1),/--xhttp-mode packet-up --xhttp-path \/h --flow xtls-rprx-vision-udp443 --enc random --enc-auth mlkem768 --padding 10-50\)$/);
  for(const id of ['xhttp-reality','xhttp-h3']) {
    assert.throws(()=>generate({...pair,['padding-'+id]:'9-1'}),/填充/);
    assert.throws(()=>generate({...pair,['xhttp-path-'+id]:'bad'}),/路径/);
    assert.throws(()=>generate({...pair,['flow-'+id]:'bad'}),/流控/);
  }
});
test('restore both cards independently and reject retired commands',{skip:!JSDOM},()=>{
  const {window:w}=new JSDOM(fs.readFileSync(file,'utf8'),{runScripts:'dangerously'});
  const el=id=>w.document.getElementById(id);
  assert.equal(el('xhttp-h23'),null);
  const cmd=generate({...pair,...fields});
  el('saved').value=cmd; el('restore').click();
  assert.equal(el('output').value,cmd);
  for(const [id,value] of Object.entries(fields)) assert.equal(el(id).value,value);
  el('saved').value=generate({'xhttp-h3':true}).replaceAll('xhttp-h3','xhttp-h23').replace(' --flow none --enc none --padding off','');
  el('restore').click(); assert.match(el('feedback').textContent,/无法识别/);
  assert.equal(el('output').value,cmd);
  w.close();
});

test('AnyTLS Reality shares auto-selection flags and validates the batch with the real CLI parser',()=>{
  const cmd=generate({'anytls-reality':true,'sni-region':'jp',argo:true,tunnel:'demo.example','tunnel-token-file':'/dev/null',reality:true,...pair,...fields,socks5:true,hysteria2:true,anytls:true,tuic:true,shadowsocks:true});
  assert.equal(cmd.match(/--sni-region jp/g).length,3);
  const sh=`source ./install.sh || exit 1
    read_secret_file(){ printf -v "$2" %s "$(printf %064d 0)"; }
    curl(){ :; }; bash(){ shift; (parse_cli "$@" && echo "$3"); }; ${cmd}`;
  const out=spawnSync('bash',['-c',sh],{cwd:path.dirname(file),encoding:'utf8',env:{PATH:process.env.PATH}});
  assert.equal(out.status,0,out.stderr);
  assert.equal(out.stdout.trim().split('\n').length,10);
});

test('HTTP validation cannot reserve an occupied TCP port 80; UDP 80 is fine',()=>{
  const cfg={cert:'real',domain:'demo.example',validation:'http','http01-ready':true};
  assert.throws(()=>generate({...cfg,anytls:true,'port-anytls':'80'}),/80/);
  assert.match(generate({...cfg,hysteria2:true,'port-hysteria2':'80'}),/--port 80/);
});