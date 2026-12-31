// Antonio, simulado: ve la pantalla, oye lo que suena de verdad y solo puede cerrar los ojos. Nunca toca nada ni usa funciones internas del comunicador.
import {createRequire} from 'module';import fs from 'fs';import http from 'http';import path from 'path';import {fileURLToPath} from 'url';
export const AQUI=path.dirname(fileURLToPath(import.meta.url));
let pw;for(const r of [import.meta.url,'file:///opt/'])try{pw=createRequire(r)('playwright');break}catch(e){}
if(!pw)throw new Error('Falta playwright: npm install --no-save playwright && npx playwright install chromium');
export const espera=ms=>new Promise(r=>setTimeout(r,ms));
const TIPOS={html:'text/html; charset=utf-8',js:'text/javascript',mjs:'text/javascript',wasm:'application/wasm',json:'application/json'};
export function sirve(raiz){return new Promise(ok=>{const s=http.createServer((q,r)=>{let f=path.join(raiz,decodeURIComponent(new URL(q.url,'http://x').pathname));if(f.endsWith(path.sep))f+='index.html';
 if(!f.startsWith(raiz)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.writeHead(404);return r.end()}
 r.writeHead(200,{'Content-Type':TIPOS[f.split('.').pop()]||'application/octet-stream'});fs.createReadStream(f).pipe(r)}).listen(0,()=>ok({url:`http://localhost:${s.address().port}/`,cierra:()=>s.close()}))})}

// Cómo se ve su cara. `cierre`: cuánto llega a cerrar; `salto`: cada cuánto se lee mal un instante; `pierde`: cada cuánto se pierde la cara
export const CARAS={
 nitida:{cierre:1,ruido:0,mueve:0},
 normal:{cierre:1,ruido:10,mueve:4},
 temblor:{cierre:1,ruido:14,mueve:6,salto:700},
 cansado:{cierre:.8,ruido:14,mueve:6},
 semiperdida:{cierre:1,ruido:14,mueve:6,pierde:[900,120]}};

// Se ejecuta dentro de la página antes que el comunicador: pone la cámara simulada y los «oídos»
function dentro({abierta,cerrada,cara,camara}){
 const A=window.__A={cerrados:0,cara,oye:[],camaras:0,err:[]},ahora=()=>performance.now();
 addEventListener('error',e=>A.err.push(e.message));addEventListener('unhandledrejection',e=>A.err.push('promesa: '+(e.reason&&e.reason.message||e.reason)));
 /* cámara */
 const im=u=>{const i=new Image();i.src=u;return i},IA=im(abierta),IC=im(cerrada);let c=null,x=null,nivel=0,ant=0;
 const pinta=()=>{const t=ahora(),f=A.cara,dt=t-ant;ant=t;
  const meta=A.cerrados?f.cierre:0;nivel+=Math.max(-dt/110,Math.min(dt/110,meta-nivel));let n=nivel;
  const des=A.desde?t-A.desde:0;if(!A.cerrados)A.salt=0;else if(f.salto&&des>300+f.salto*(A.salt||0)){A.salt=Math.floor((des-300)/f.salto)+1;n=0} // una sola imagen mal leída
  x.setTransform(1,0,0,1,0,0);x.fillStyle='#7d8b99';x.fillRect(0,0,320,240);
  if(A.sinCara||(f.pierde&&A.cerrados&&des>300&&des%f.pierde[0]<f.pierde[1]))return;
  const m=f.mueve;x.translate(160+m*Math.sin(t/1700),120+m*Math.sin(t/2300));x.rotate(m*.006*Math.sin(t/3100));x.translate(-160,-120);
  x.globalAlpha=1;x.drawImage(IA,0,0);if(n>0){x.globalAlpha=n;x.drawImage(IC,0,0);x.globalAlpha=1}
  if(f.ruido){x.setTransform(1,0,0,1,0,0);x.globalAlpha=f.ruido/100;for(let i=0;i<220;i++){x.fillStyle=Math.random()<.5?'#000':'#fff';x.fillRect(Math.random()*320,Math.random()*240,2,2)}x.globalAlpha=1}};
 if(navigator.mediaDevices)navigator.mediaDevices.getUserMedia=async()=>{A.camaras++;if(camara==='no')throw new DOMException('Permission denied','NotAllowedError');
  if(!c){c=document.createElement('canvas');c.width=320;c.height=240;x=c.getContext('2d');setInterval(pinta,33)}return c.captureStream(30)};
 /* qué casilla se ha elegido: el comunicador le pone la marca «fired» */
 A.actos=[];addEventListener('DOMContentLoaded',()=>new MutationObserver(L=>L.forEach(m=>{const e=m.target;if(e.classList.contains('fired')&&!/\bfired\b/.test(m.oldValue||''))A.actos.push({t:ahora(),n:((e.dataset.act==='say'&&e.dataset.t)||e.getAttribute('aria-label')||(e.querySelector(':scope>span:not(.mic)')||e).textContent||'').replace(/\s+/g,' ').trim()})})).observe(document.documentElement,{subtree:true,attributes:true,attributeFilter:['class'],attributeOldValue:true}));
 /* veces que el detector mira la cara */
 A.miradas=0;addEventListener('DOMContentLoaded',()=>{const c=document.getElementById('camst');if(c)new MutationObserver(()=>A.miradas++).observe(c.firstChild,{characterData:true})});
 /* oídos: solo cuenta lo que llega a sonar */
 const hash=b=>{let h=b.length;for(let i=0;i<b.length;i+=97)h=(h*31+b[i])>>>0;return h};let mapa=null;
 const frases=()=>{if(mapa)return mapa;mapa=new Map();for(const L of [window.VOZ_FRASES||{},window.VOZ_ETIQ||{}])for(const k in L){try{const s=atob(L[k].slice(L[k].indexOf(',')+1)),b=new Uint8Array(s.length);for(let i=0;i<s.length;i++)b[i]=s.charCodeAt(i);if(!mapa.has(hash(b)))mapa.set(hash(b),k)}catch(e){}}return mapa};
 const apunta=(tipo,que,mas)=>A.oye.push(Object.assign({t:Math.round(ahora()),tipo,que},mas));
 const B=(window.BaseAudioContext||AudioContext).prototype,dec=B.decodeAudioData;
 B.decodeAudioData=function(ab,ok,ko){const h=hash(new Uint8Array(ab));const p=dec.call(this,ab);const q=p.then(b=>{b.__k=frases().get(h)||'audio desconocido';return b});if(ok)q.then(ok,ko);return q};
 const cxs=[],con=AudioNode.prototype.connect;
 AudioNode.prototype.connect=function(d,...r){if(d instanceof AudioDestinationNode){const cx=this.context;if(!cx.__an){const an=cx.createAnalyser();an.fftSize=32768;cx.__an=an;const an2=cx.createAnalyser();an2.fftSize=2048;cx.__an2=an2;const b=new Float32Array(2048);cxs.push(cx); // an recuerda 0,7 s (para saber si una voz sonó); an2, el nivel de ahora
   setInterval(()=>{if(cx.state!=='running')return;an2.getFloatTimeDomainData(b);let p=0;for(const v of b)p=Math.max(p,Math.abs(v));cx.__p=p;A.nivel=Math.max(...cxs.map(c=>c.state==='running'?c.__p||0:0));if(p>.02)A.ultimo=ahora();if(p>.6)A.fuerte=(A.fuerte||0)+1},40)}
   con.call(this,cx.__an);con.call(this,cx.__an2)}return con.call(this,d,...r)};
 const gc=AudioBuffer.prototype.getChannelData;AudioBuffer.prototype.getChannelData=function(n){const r=gc.call(this,n),B=this;r.__b=B;r.set=function(o,x){if(o.__b&&o.__b.__k)B.__k=((B.__k||'')+' '+o.__b.__k).trim();return Float32Array.prototype.set.call(r,o,x)};return r}; // dos audios unidos en uno
 const st=AudioBufferSourceNode.prototype.start;
 AudioBufferSourceNode.prototype.start=function(...a){if(this.buffer&&this.buffer.length>10){const cx=this.context,k=this.buffer.__k,d=this.buffer.duration;if(cx.state==='running'){const t=cx.currentTime;setTimeout(()=>{const n=Math.min(32768,Math.round((cx.currentTime-t)*cx.sampleRate)),w=new Float32Array(32768);let p=0;if(cx.__an)cx.__an.getFloatTimeDomainData(w);for(let i=32768-n;i<32768;i++)p=Math.max(p,Math.abs(w[i]));apunta(p>.02?'suvoz':'mudo',k,{dur:d})},500)}else apunta('mudo',k)}return st.apply(this,a)};
 const os=OscillatorNode.prototype.start;OscillatorNode.prototype.start=function(...a){if(this.context.state==='running'&&this.type==='sine')A.pitidos=(A.pitidos||0)+1;return os.apply(this,a)};
 const pl=HTMLMediaElement.prototype.play;
 HTMLMediaElement.prototype.play=function(){const p=pl.call(this);if(this.srcObject)return p;const u=this.src||'';let k='archivo '+u.slice(0,80);
  if(u.startsWith('data:')){const s=atob(u.slice(u.indexOf(',')+1)),b=new Uint8Array(s.length);for(let i=0;i<s.length;i++)b[i]=s.charCodeAt(i);k=frases().get(hash(b))||'audio desconocido'}
  p.then(()=>apunta(u.startsWith('data:')?'suvoz':'archivo',k),e=>apunta('mudo',k,{e:e.name}));return p};
 if(window.speechSynthesis){const cola=[];let act=null;const sig=()=>{if(act||!cola.length)return;act=cola.shift();const u=act;setTimeout(()=>u.onstart&&u.onstart({}),1);u.__f=setTimeout(()=>{act=null;u.onend&&u.onend({});sig()},300+u.text.length*65/(u.rate||1))};
  const S={getVoices:()=>[{lang:'es-ES',name:'Voz del aparato (simulada)'}],speak:u=>{const t=u.text.trim();if(t&&u.volume!==0){if(navigator.userActivation.hasBeenActive){apunta('robot',t);A.ultimo=ahora()}else{apunta('mudo',t,{e:'el navegador no deja hablar'});return}}cola.push(u);sig()},
   cancel:()=>{cola.length=0;if(act){clearTimeout(act.__f);act=null}},pause(){},resume(){},get speaking(){return !!act},addEventListener(){}};
  Object.defineProperty(window,'speechSynthesis',{value:S,configurable:true});window.SpeechSynthesisUtterance=function(t){this.text=String(t);this.volume=1;this.rate=1}}
}

export async function abre({raiz,url,datos={},cara='normal',camara='si',carpeta,tam=[1368,912],oscuro=false,lento=0,mudoPermitido=false,pagina='',mas={},antes=''}){
 const srv=url?null:await sirve(raiz),base=(url||srv.url)+pagina;
 const nav=await pw.chromium.launch({channel:process.env.ANTONIO_CANAL||undefined,args:mudoPermitido?['--autoplay-policy=no-user-gesture-required']:[]}); // por defecto, como un navegador de verdad: sin tocar la pantalla no hay sonido
 const ctx=await nav.newContext({viewport:{width:tam[0],height:tam[1]},colorScheme:oscuro?'dark':'light',locale:'es-ES',timezoneId:'Europe/Madrid'});
 const mundo={enviados:[],fuera:[],mensajes:[],n:0,ayudante:false,internet:true,pedidos:[],llamada:null,wa:'enviado',trabajos:{},eleven:[],gastado:0,claude:[],almacen:{}};
 // nada sale de aquí: WhatsApp, radio, ElevenLabs y Claude son imitaciones
 const J=(r,o)=>r.fulfill({status:200,contentType:'application/json',headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*'},body:JSON.stringify(o)});
 await ctx.route(u=>!u.href.startsWith(new URL(base).origin),async r=>{const q=r.request(),u=new URL(q.url());let d=null;try{d=q.postDataJSON()}catch(e){}
  if(u.port==='47813'){if(!mundo.ayudante)return r.abort();if(q.method()==='OPTIONS')return J(r,{});
   if(u.pathname==='/mensajes'){const des=+u.searchParams.get('desde')||0;return J(r,{ok:true,sesion:'s1',n:mundo.n,version:'2.9',llamada:mundo.llamada,whatsapp:true,avisos:'permitido',mensajes:mundo.mensajes.filter(m=>m.n>des)})}
   if(q.method()==='POST')mundo.pedidos.push(u.pathname);
   if(u.pathname==='/llamar'){mundo.video=d.video;mundo.trabajos[d.id]=mundo.wa}if(u.pathname==='/enviar'){mundo.trabajos[d.id]=mundo.wa;if(mundo.wa==='enviado')mundo.enviados.push({tel:d.phone,texto:d.text});return J(r,{ok:true})}
   if(u.pathname==='/informe')return J(r,{ok:true,version:'2.9',texto:'todo bien'});
   if(u.pathname==='/trabajo')return J(r,{ok:true,estado:mundo.trabajos[u.searchParams.get('id')]||'desconocido',motivo:'sin_internet'});
   return J(r,{ok:true})}
  if(!mundo.internet)return r.abort('internetdisconnected');
  if(u.host==='api.elevenlabs.io'){if(/text-to-speech/.test(u.pathname)){mundo.eleven.push({voz:u.pathname.split('/').pop(),texto:d.text});return r.fulfill({status:200,contentType:'audio/wav',headers:{'Access-Control-Allow-Origin':'*'},body:tono})}return J(r,{character_count:mundo.gastado,character_limit:40000})}
  if(u.host==='api.anthropic.com'){if(q.method()==='POST')mundo.claude.push(d.model);return J(r,{stop_reason:'end_turn',content:[{type:'text',text:'Hoy me apetece ver el mar\nHola a todos, os quiero\nHola, qué tal el día'}]})}
  if(u.host==='api.github.com'){const f=u.pathname.split('/contents/')[1];if(q.method()==='OPTIONS')return r.fulfill({status:204,headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Access-Control-Allow-Methods':'*'}});
   if(!f)return J(r,{private:true});if(q.method()==='PUT'){mundo.almacen[f]=d.content;return J(r,{content:{sha:'s'+Date.now()}})}
   if(mundo.almacen[f])return J(r,{sha:'s1',content:mundo.almacen[f]});const L=Object.keys(mundo.almacen).filter(k=>k.startsWith(f+'/')).map(k=>({name:k.split('/').pop()}));return L.length?J(r,L):r.fulfill({status:404,contentType:'application/json',headers:{'Access-Control-Allow-Origin':'*'},body:'{}'})}
  if(q.isNavigationRequest()){mundo.fuera.push(u.href);return r.fulfill({status:200,contentType:'text/html',body:'<h1>Fuera del comunicador: '+u.host+'</h1>'})}
  if(q.resourceType()==='media')return r.fulfill({status:200,contentType:'audio/wav',body:tono});
  return r.abort()});
 const cx={abierta:'data:image/jpeg;base64,'+fs.readFileSync(path.join(AQUI,'cara-abierta.jpg'),'base64'),cerrada:'data:image/jpeg;base64,'+fs.readFileSync(path.join(AQUI,'cara-cerrada.jpg'),'base64'),cara:CARAS[cara],camara};
 await ctx.addInitScript(`(${dentro})(${JSON.stringify(cx)})`);
 const clave=pagina.includes('general')?'comunicador.general.v1':'antonio.comunicador.v1';
 for(const k in mas)await ctx.addInitScript(`if(!localStorage.getItem('${k}'))localStorage.setItem('${k}',${JSON.stringify(JSON.stringify(mas[k]))})`);
 if(datos)await ctx.addInitScript(`if(!localStorage.getItem('${clave}'))localStorage.setItem('${clave}',${JSON.stringify(JSON.stringify(Object.assign({calma:1,calma2:1},datos)))})`);
 if(antes)await ctx.addInitScript(antes);
 const pg=await ctx.newPage();const errores=[];pg.on('pageerror',e=>errores.push(e.message));pg.on('popup',p=>mundo.fuera.push('pestaña nueva: '+p.url()));
 // OJO: page.evaluate de Playwright cuenta como un toque de la persona y activa el sonido. Por eso aquí se mira siempre por CDP con userGesture:false.
 const cdp=await ctx.newCDPSession(pg);if(lento)await cdp.send('Emulation.setCPUThrottlingRate',{rate:lento});
 const mira=async(f,...a)=>{const r=await cdp.send('Runtime.evaluate',{expression:`(${f})(...${JSON.stringify(a)})`,awaitPromise:true,returnByValue:true,userGesture:false});if(r.exceptionDetails)throw new Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);return r.result.value};
 const A={pg,ctx,cdp,mundo,errores,mira,base,clave,diario:[]};
 A.apunta=t=>{A.diario.push(new Date().toISOString().slice(14,21)+' '+t);if(process.env.VER)console.log('      ·',t)};
 A.entra=async()=>{await pg.goto(base);for(let i=0;i<100&&!await mira(()=>!!(document.querySelector('main')||{}).firstChild).catch(()=>false);i++)await espera(200)};
 A.foto=async n=>{if(carpeta){const f=path.join(carpeta,n+'.jpg');await pg.screenshot({path:f,type:'jpeg',quality:70});return f}};
 // lo que Antonio ve ahora mismo
 A.ve=()=>mira(()=>{const L=[...document.querySelectorAll('.scanon')],q=e=>((e.dataset.act==='say'&&e.dataset.t)||e.getAttribute('aria-label')||(e.querySelector(':scope>span:not(.mic)')||e).textContent||'').replace(/\s+/g,' ').trim();
  const ov=['alarm','confirm','ll','wam','fotos','video','big','calib'].find(i=>document.getElementById(i)?.classList.contains('on'))||'';const r=L[0]&&L[0].getBoundingClientRect();
  let tapa='';if(r){const x=r.left+r.width/2,y=r.top+r.height/2;if(y<0||y>innerHeight)tapa='fuera de la pantalla';else{const e=document.elementsFromPoint(x,y).find(e=>!['scanpad','blinkcam','camst'].includes(e.id));if(e&&!L.some(l=>l.contains(e)||e.contains(l)))tapa=(e.id||e.className||e.tagName)+''}}
  const h=document.querySelector('main h1');
  return {caja:L.map(q),solo:!!ov&&[...document.querySelectorAll('#'+ov+' button')].filter(e=>e.getClientRects().length).length<2,tapa,titulo:ov||(h?h.textContent.trim():document.querySelector('.homeg')?'Inicio':document.querySelector('.mashead')?'Más opciones':'?'),encima:ov,aviso:document.getElementById('toast').classList.contains('on')?document.getElementById('toast').textContent:'',estado:document.getElementById('scanbadge').textContent,camara:document.getElementById('camst').classList.contains('on')?document.getElementById('camst').firstChild.nodeValue:'',mensaje:document.getElementById('msg').textContent,franja:document.querySelector('#waBar.on #watxt')?.textContent||'',texto:document.body.innerText.length}});
 A.oido=(desde=0)=>mira(d=>window.__A.oye.filter(x=>x.t>=d),desde);A.reloj=()=>mira(()=>performance.now());
 A.ojos=c=>mira(c=>{window.__A.cerrados=c;window.__A.desde=c?performance.now():0},c);
 A.cara=o=>mira(o=>{Object.assign(window.__A,o)},o);
 A.cierra=async ms=>{await A.ojos(1);await espera(ms);await A.ojos(0)};
 // para elegir cierra los ojos hasta oír el segundo pitido («ya vale»), como haría una persona; si no hay sonido o suena la sirena, cuenta él
 A.gesto=async()=>{if((await A.ve()).encima==='alarm')return A.cierra(1100);const p=await mira(()=>window.__A.pitidos||0),t=Date.now();await A.ojos(1);while(Date.now()-t<2200){await espera(60);const n=await mira(()=>window.__A.pitidos||0)-p;if(n>=2&&Date.now()-t>500)break;if(!n&&Date.now()-t>1150&&!await mira(()=>navigator.userActivation.hasBeenActive))break}await espera(120);await A.ojos(0)};
 A.toca=async q=>{await pg.click(q,{timeout:4000})}; // esto lo hace el acompañante, no Antonio
 A.fin=async()=>{await nav.close();srv&&srv.cierra()};
 await A.entra();
 if(camara==='si'&&datos&&datos.scan&&datos.gest)for(let i=0;i<150&&!/Ojos|Mirada|Cara/.test((await A.ve()).camara);i++)await espera(200);
 A.ritmoCamara=async(ms=3000)=>{const a=await mira(()=>window.__A.miradas);await espera(ms);return Math.round((await mira(()=>window.__A.miradas)-a)/ms*10000)/10}; // veces por segundo
 /* elegir como él: espera a que se ilumine lo que quiere, tarda en reaccionar y cierra los ojos */
 const ritmo=(datos&&datos.scanSpd)||2500;
 A.elige=async(que,{max=process.env.CI?180:100,ms=0}={})=>{const t0=Date.now(),es=t=>que instanceof RegExp?que.test(t):t===que;let vistas=new Set(),ant='',pausas=0;
  while((Date.now()-t0)/1000<max){const v=await A.ve();
   if(/En pausa/.test(v.estado)&&!v.caja.length){pausas++;A.apunta('el barrido está en pausa: cierro los ojos para seguir');await A.cierra(1100);await espera(900);continue}
   const k=v.caja.join('|');if(k&&k!==ant){ant=k;vistas.add(k);
    if(v.caja.some(es)){
    if(vistas.size===1&&!pausas&&!v.solo){const t1=Date.now();let u=v;while(Date.now()-t1<ritmo*1.2+1000&&u.caja.join('|')===k){await espera(90);u=await A.ve()}if(u.caja.join('|')!==k){ant=u.caja.join('|');vistas.add(ant);if(!u.caja.some(es))continue}} // ya estaba iluminada al mirar: puede quedarle poco, así que espera a la siguiente vuelta (si es la única, la elige)
    await espera(250+Math.random()*350);const w=await A.ve();if(!w.caja.some(es))continue;const r=await A.reloj(),p=await A.mira(()=>window.__A.pitidos||0);await (ms?A.cierra(ms):A.gesto());await espera(800);let f=await A.ve();for(const t=Date.now();Date.now()-t<600&&f.titulo===w.titulo&&f.encima===w.encima&&f.mensaje===w.mensaje&&f.caja.join()===w.caja.join();f=await A.ve())await espera(80);A.apunta(`elijo «${k}» en ${v.titulo} -> ${f.titulo} [${f.caja.slice(0,2)}] pitidos ${await A.mira(()=>window.__A.pitidos||0)-p} ${f.estado} ${f.camara}`);return {ok:true,s:(Date.now()-t0)/1000,desde:r,pausas,tapa:w.tapa,ve:f}}}
   await espera(90)}
  A.apunta(`no encuentro «${que}»`);return {ok:false,s:(Date.now()-t0)/1000,vistas:[...vistas],ve:await A.ve()}};
 return A}
const tono=(()=>{const n=8000*20,b=Buffer.alloc(44+n*2);b.write('RIFF',0);b.writeUInt32LE(36+n*2,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(1,22);b.writeUInt32LE(8000,24);b.writeUInt32LE(16000,28);b.writeUInt16LE(2,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(n*2,40);for(let i=0;i<n;i++)b.writeInt16LE(Math.round(6000*Math.sin(i/6)),44+i*2);return b})();
