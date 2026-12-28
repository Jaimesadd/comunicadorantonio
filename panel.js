/* Panel de administrador: lo que comparten la tablet (index.html) y el panel (panel/index.html).
   Los datos viajan por un repositorio PRIVADO de GitHub; aquí nunca hay teléfonos ni claves.
   ajustes.json        → lo escribe el panel: {v,rev,cambios:[{rev,id,t,ops}]}
   aparatos/<id>.json  → lo escribe cada aparato: lo que tiene puesto y hasta qué cambio ha recogido
   Un cambio es una lista de operaciones, para no pisar lo que se haya añadido en la propia tablet:
   ['+',lista,x] ['-',lista,x] ['=',lista,antes,ahora] ['tel',persona,número] ['cfg',ajuste,valor] ['recarga','tablet']
   ['ord',lista,[textos en orden]]; en «c:apartado» el orden incluye también las frases de serie y se guarda en st.ord
   fotos/<id>.txt      → una foto reducida, en base64; la lista «fotos» dice cuáles tiene que tener el aparato */
window.PANEL=(()=>{
const norm=t=>String(t).normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/[¿?¡!.,;:"'()_-]/g,' ').replace(/\s+/g,' ').trim();
const LISTA=/^(per|fav|fotos|radios|musica|videos|waResp|[ch]:(nec|dol|sino|emo|humor|per|cui|ocio))$/;
/* solo ajustes que no pueden dejarle sin poder elegir: mirada, barrido, cámara y «mantener pulsado» se cambian únicamente en la tablet */
const CFG={z:[0.85,1,1.2,1.45],hc:[false,true],guard:[300,600,1200],rate:[0.8,1,1.2],sayWord:[true,false],anim:[true,false],ocioVol:[0.2,0.4,0.6,0.8,1]};
const TEL=/^\+?\d{9,15}$/;
const enc=t=>{const b=new TextEncoder().encode(t);let s='';for(let i=0;i<b.length;i+=8192)s+=String.fromCharCode(...b.subarray(i,i+8192));return btoa(s)};
const dec=t=>new TextDecoder().decode(Uint8Array.from(atob(String(t).replace(/\s/g,'')),c=>c.charCodeAt(0)));
const error=(estado,txt)=>Object.assign(new Error(txt||'GitHub '+estado),{estado});
async function api(c,ruta,o={}){
 const ctl=new AbortController(),to=setTimeout(()=>ctl.abort(),o.ms||20000);
 try{const r=await fetch('https://api.github.com/repos/'+c.r+ruta,{method:o.m||'GET',cache:'no-store',signal:ctl.signal,headers:Object.assign({Authorization:'Bearer '+c.t,Accept:'application/vnd.github+json'},o.b?{'Content-Type':'application/json'}:{}),body:o.b?JSON.stringify(o.b):undefined});
  if(r.status===404&&!o.m)return null;
  if(!r.ok)throw error(r.status);
  return await r.json()}
 catch(e){throw e.estado?e:error(0,'sin conexión')}finally{clearTimeout(to)}}
/* el almacén tiene que existir y ser privado: si fuera público, los teléfonos quedarían a la vista */
async function comprobar(c){const r=await api(c,'');if(!r)throw error(404,'No encuentro ese almacén, o la llave no tiene permiso para verlo.');
 if(r.private!==true)throw error(-1,'Ese almacén es público: los teléfonos quedarían a la vista de cualquiera. Tiene que ser privado.');return true}
async function leer(c,f){const r=await api(c,'/contents/'+f);if(!r)return null;try{return {sha:r.sha,d:JSON.parse(dec(r.content))}}catch(e){throw error(-2,'Archivo dañado: '+f)}}
const escribir=async(c,f,d,sha,msg)=>(await api(c,'/contents/'+f,{m:'PUT',b:Object.assign({message:msg,content:enc(JSON.stringify(d))},sha?{sha}:{})})).content.sha;
/* fotos: van en base64 dentro de un .txt; por debajo de 1 MB, que es lo que GitHub deja leer así */
const FOTO=/^[\w-]{6,40}$/;
async function subirFoto(c,id,b64){await api(c,'/contents/fotos/'+id+'.txt',{m:'PUT',ms:90000,b:{message:'Foto',content:btoa(b64)}})}
async function leerFoto(c,id){const r=await api(c,'/contents/fotos/'+id+'.txt',{ms:90000});if(!r||!r.content)return null;
 try{return new Blob([Uint8Array.from(atob(dec(r.content)),x=>x.charCodeAt(0))],{type:'image/jpeg'})}catch(e){return null}}
async function aparatos(c){const L=await api(c,'/contents/aparatos');const out=[];
 for(const f of Array.isArray(L)?L:[]){if(!/^[\w-]+\.json$/.test(f.name))continue;try{const x=await leer(c,'aparatos/'+f.name);if(x&&x.d&&x.d.st)out.push({...x.d,st:limpio(x.d.st)})}catch(e){if(e.estado!==-2)throw e}}
 return out}
/* solo se acepta lo que tenga la forma esperada */
const txt=x=>typeof x==='string'&&x.trim()&&x.length<=400&&!/[\n\r]/.test(x);
const hay=x=>typeof x==='string'&&!!x.trim();
const enlace=(k,x)=>!['radios','musica','videos'].includes(k)||/^[^|]*[^|\s][^|]*\|\s*https:\/\/\S+$/.test(x);
const nombre=(k,x)=>k!=='per'||(x.length<=40&&!!norm(x)&&norm(x)!=='familia'); // «Familia» son las personas a las que se avisa
const vale=o=>Array.isArray(o)&&(o[0]==='recarga'?true:o[0]==='ord'?LISTA.test(o[1])&&!/^h:/.test(o[1])&&Array.isArray(o[2])&&o[2].length<=400&&o[2].every(hay):o[0]==='cfg'?Object.prototype.hasOwnProperty.call(CFG,o[1])&&CFG[o[1]].includes(o[2]):o[1]==='fotos'?(o[0]==='+'||o[0]==='-')&&FOTO.test(o[2]):o[0]==='tel'?txt(o[1])&&(o[2]===''||TEL.test(o[2])):LISTA.test(o[1])&&hay(o[2])&&(o[0]==='-'||(o[0]==='+'&&txt(o[2])&&enlace(o[1],o[2])&&nombre(o[1],o[2]))||(o[0]==='='&&txt(o[3])&&enlace(o[1],o[3])&&nombre(o[1],o[3]))));
function limpio(st){const s={l:{},tel:{},cfg:{},ord:{}};Object.entries((st&&st.ord)||{}).forEach(([k,L])=>{if(LISTA.test('c:'+k)&&Array.isArray(L))s.ord[k]=L.filter(hay)});Object.entries((st&&st.cfg)||{}).forEach(([k,v])=>{if(Object.prototype.hasOwnProperty.call(CFG,k)&&['number','boolean'].includes(typeof v))s.cfg[k]=v});Object.entries((st&&st.l)||{}).forEach(([k,L])=>{if(LISTA.test(k)&&Array.isArray(L))s.l[k]=L.filter(hay)});
 Object.entries((st&&st.tel)||{}).forEach(([p,n])=>{if(typeof n==='string'&&n)s.tel[p]=n});return s}
const ordena=(L,o)=>{if(!Array.isArray(o)||!o.length)return L.slice();const p=new Map(o.map((x,i)=>[x,i]));return L.map((x,i)=>[p.has(x)?p.get(x):1e6+i,x]).sort((a,b)=>a[0]-b[0]).map(x=>x[1])}; // lo que no está en el orden, al final
function aplicar(st,ops){const s=limpio(st);
 for(const o of ops||[]){if(!vale(o))continue;const [a,k,x,y]=o;
  if(a==='recarga')continue;if(a==='cfg'){s.cfg[k]=x;continue}
  if(a==='ord'){if(k.startsWith('c:'))s.ord[k.slice(2)]=[...new Set(x)];else s.l[k]=ordena(s.l[k]||[],x);continue}
  if(a==='tel'){if(x)s.tel[k]=x;else delete s.tel[k];continue}
  const L=s.l[k]=s.l[k]||[],ig=k==='per'?(m,n)=>norm(m)===norm(n):(m,n)=>m===n,i=L.findIndex(m=>ig(m,x));
  if(a==='+'){if(i<0)L.push(x)}
  else if(a==='-'){if(i>=0){if(k==='per')delete s.tel[L[i]];L.splice(i,1)}}
  else{const O=k.startsWith('c:')&&s.ord[k.slice(2)],w=O?O.indexOf(x):-1;if(w>=0&&!O.includes(y))O[w]=y;const j=L.findIndex(m=>ig(m,y));
   if(i<0){if(j<0)L.push(y)}
   else if(j>=0&&j!==i){if(k==='per')delete s.tel[L[i]];L.splice(i,1)}
   else{const v=L[i];L[i]=y;if(k==='per'&&v!==y&&s.tel[v]){s.tel[y]=s.tel[v];delete s.tel[v]}}}}
 return s}
const pendientes=(aj,rev)=>((aj&&aj.cambios)||[]).filter(c=>c&&c.rev>(rev||0)&&Array.isArray(c.ops)).sort((a,b)=>a.rev-b.rev);
const codigo=c=>enc(JSON.stringify({r:c.r,t:c.t})).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');
function descifra(t){const m=String(t).match(/panel=([\w-]+)/);if(!m)return null;try{const c=JSON.parse(dec(m[1].replace(/-/g,'+').replace(/_/g,'/')));return /^[\w.-]+\/[\w.-]+$/.test(c.r)&&/^[\w-]{10,}$/.test(c.t)?{r:c.r,t:c.t}:null}catch(e){return null}}
const ytId=u=>{try{const x=new URL(u);if(!/(^|\.)(youtube\.com|youtu\.be|youtube-nocookie\.com)$/.test(x.hostname))return {};const l=x.searchParams.get('list'),v=x.searchParams.get('v')||(x.hostname.endsWith('youtu.be')?x.pathname.slice(1).split('/')[0]:(x.pathname.match(/\/(shorts|embed|live)\/([\w-]{6,})/)||[])[2]);return {v:v||null,l}}catch(e){return {}}};
return {ordena,norm,TEL,CFG,FOTO,subirFoto,leerFoto,comprobar,leer,escribir,aparatos,aplicar,limpio,vale,pendientes,codigo,descifra,ytId}
})();
