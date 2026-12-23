// Abre el navegador sin Playwright: Playwright hace creer a la página que siempre se ve, y aquí hace falta que se oculte de verdad.
import {spawn} from 'child_process';import fs from 'fs';import path from 'path';
const wait=ms=>new Promise(r=>setTimeout(r,ms));
export const TIPOS={html:'text/html; charset=utf-8',js:'text/javascript',mjs:'text/javascript',wasm:'application/wasm',json:'application/json'};
// cámara falsa: una cara dibujada que abre y cierra los ojos. L = [[cerrados, segundos], …], se repite
export function video(R,f,L){const g=n=>fs.readFileSync(path.join(R,'pruebas/windows',n)),A=g('cara-abierta.jpg'),C=g('cara-cerrada.jpg');
 fs.writeFileSync(f,Buffer.concat(L.flatMap(([c,s])=>Array(Math.round(s*30)).fill(c?C:A))));return f}
async function cdp(url){const ws=new WebSocket(url);await new Promise((s,n)=>{ws.onopen=s;ws.onerror=n});let id=0;const P={},on={};
 ws.onmessage=e=>{const m=JSON.parse(e.data);if(m.id){const p=P[m.id];delete P[m.id];m.error?p.n(new Error(m.error.message)):p.s(m.result)}else(on[m.method]||[]).forEach(f=>f(m.params))};
 return{on:(k,f)=>(on[k]=on[k]||[]).push(f),pide:(method,params={})=>new Promise((s,n)=>{P[++id]={s,n};ws.send(JSON.stringify({id,method,params}))})}}
export async function abre({exe,R,perfil,camara,web,datos,args=[],puerto=9333,app=false}){
 const p=spawn(exe,['--remote-debugging-port='+puerto,'--user-data-dir='+perfil,'--no-first-run','--no-default-browser-check','--start-maximized','--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream','--use-file-for-fake-video-capture='+camara,'--disable-features=LocalNetworkAccessChecks',...args,app?'--app=https://jaimesadd.github.io/vacio':'about:blank'],{stdio:'ignore',detached:true});p.unref();
 const lista=()=>fetch(`http://127.0.0.1:${puerto}/json`).then(r=>r.json());let t=null;for(let i=0;i<60&&!t;i++){await wait(500);t=await lista().then(L=>L.find(x=>x.type==='page'&&!x.url.startsWith('edge:'))).catch(()=>null)}
 if(!t)throw new Error('el navegador no abre');
 const c=await cdp(t.webSocketDebuggerUrl),errores=[];
 c.on('Runtime.exceptionThrown',e=>errores.push(e.exceptionDetails.exception?.description||e.exceptionDetails.text));
 c.on('Fetch.requestPaused',e=>{let f=path.join(R,decodeURIComponent(new URL(e.request.url).pathname).replace('/comunicadorantonio',''));if(e.request.url.split('?')[0].endsWith('/'))f=path.join(f,'index.html');
  const hay=fs.existsSync(f);c.pide('Fetch.fulfillRequest',{requestId:e.requestId,responseCode:hay?200:404,responseHeaders:[{name:'Content-Type',value:TIPOS[f.split('.').pop()]||'application/octet-stream'}],body:hay?fs.readFileSync(f).toString('base64'):''}).catch(()=>{})});
 await c.pide('Runtime.enable');await c.pide('Page.enable');await c.pide('Fetch.enable',{patterns:[{urlPattern:'https://jaimesadd.github.io/*'}]});
 const clave=web.includes('general')?'comunicador.general.v1':'antonio.comunicador.v1';
 await c.pide('Page.addScriptToEvaluateOnNewDocument',{source:`if(!localStorage.getItem('${clave}'))localStorage.setItem('${clave}',${JSON.stringify(JSON.stringify(datos))})`});
 await c.pide('Page.navigate',{url:web});
 const ev=async f=>{const r=await c.pide('Runtime.evaluate',{expression:`(${f})()`,awaitPromise:true,returnByValue:true});if(r.exceptionDetails)throw new Error(r.exceptionDetails.text);return r.result.value};
 const otra=async url=>{const r=await fetch(`http://127.0.0.1:${puerto}/json/new?${url}`,{method:'PUT'}).then(r=>r.json());return{id:r.id,cierra:()=>fetch(`http://127.0.0.1:${puerto}/json/close/${r.id}`)}};
 for(let i=0;i<60&&!await ev(()=>!!document.querySelector('#camst')&&!!document.querySelector('main').firstChild).catch(()=>false);i++)await wait(500);
 return{ev,otra,errores,pide:c.pide,frente:()=>c.pide('Page.bringToFront'),cierra:()=>{try{process.kill(p.pid)}catch(e){}}}}
