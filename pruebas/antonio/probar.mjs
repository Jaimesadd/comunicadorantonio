// Prueba el comunicador entero como lo usaría Antonio. Uso: node pruebas/antonio/probar.mjs [--partes=voz1,dia1] [--url=https://…] [--raiz=carpeta] [--pagina=general/]
import {spawn} from 'child_process';import fs from 'fs';import path from 'path';import os from 'os';
import {abre,espera,AQUI} from './antonio.mjs';import {FUNCIONES,GRUPOS} from './funciones.mjs';
const arg=(n,d)=>{const x=process.argv.find(a=>a.startsWith('--'+n+'='));return x?x.slice(n.length+3):d};
const RAIZ=path.resolve(arg('raiz',path.join(AQUI,'../..'))),URL_=arg('url',''),PAG=arg('pagina',''),SAL=path.resolve(arg('salida',path.join(os.tmpdir(),'antonio-informe')));
const TEL={Aida:'600111222',Tonino:'600333444'};
const OJOS={scan:true,gest:'blink',tel:TEL,waHelper:true,waV2:1,avisa:['Aida','Tonino']}; // su forma de usarlo: barrido y ojos cerrados
const RAPIDO=process.env.CI?3500:2500; // velocidad del barrido en las historias largas: la normal, que es la que usa Antonio (a 1500, con el equipo ocupado, al simulado se le escapa la casilla); en GitHub, más despacio porque el equipo es lento
const CATS=[['nec','Necesito'],['dol','Dolor'],['sino','Sí / No'],['emo','Siento'],['per','Personas'],['humor','Humor'],['cui','Cuidados'],['ocio','Ocio']];
const norm=t=>String(t).normalize('NFD').replace(/[̀-ͯ]/g,'').toLowerCase().replace(/[¿?¡!.,;:"'()_-]/g,' ').replace(/\s+/g,' ').trim();

let R=[],parte='';
const nota=(ok,que,detalle='',foto='')=>{R.push({parte,ok,que,detalle:typeof detalle==='string'?detalle:JSON.stringify(detalle),foto});console.log((ok===true?'bien   ':ok===null?'ojo    ':'FALLO  ')+que+(ok===true||!detalle?'':'  →  '+R.at(-1).detalle))};
const nueva=async o=>{const A=await abre0(o);if((o.datos||{}).gest!=='no'&&o.camara!=='no'){const n=await A.ritmoCamara(2000);console.log(`(la cámara mira ${n} veces por segundo)`);A.miradas=n}return A};
const abre0=o=>abre({raiz:RAIZ,url:URL_,pagina:PAG,carpeta:SAL,...o,datos:o.datos===null?null:{...OJOS,...o.datos}});
const lleva=(A,q)=>A.mira(q=>{const e=document.querySelector(q);if(!e)return false;e.click();return true},q); // atajo para llegar a una pantalla; lo que se prueba se elige siempre con los ojos
const despierta=async A=>{await A.pg.mouse.click(700,60);await espera(400)}; // el primer toque del acompañante, que activa el sonido
const oye=async(A,desde,ms=2500)=>{const t0=Date.now();for(;;){const L=(await A.oido(desde)).filter(x=>x.tipo!=='archivo');if(L.length||Date.now()-t0>ms)return L;await espera(150)}};
const di=L=>L.length?L.map(x=>x.tipo+': '+x.que).join(' + '):'silencio';
const suena=(L,t)=>L.length===1&&L[0].tipo==='suvoz'&&norm(L[0].que)===norm(t);
const cierra3=async(A,ms=3700)=>{const r=await A.reloj();await A.cierra(ms);await espera(1100);return {ve:await A.ve(),oyo:await A.oido(r)}};
async function paso(A,que,o){const e=await A.elige(que,o);if(!e.ok)nota(false,`Antonio no puede llegar a «${que}» en ${e.ve.titulo}`,`en ${Math.round(e.s)} s vio: ${e.vistas.slice(0,45).join(', ')}`,await A.foto(parte+'-no-llega-'+norm(String(que)).replace(/\W+/g,'-')));if(!e.ok)throw new Corte();return e}
class Corte extends Error{constructor(){super('sin poder seguir')}} // si no puede dar un paso, el resto de esa historia no tiene sentido

// en un equipo lento la pantalla puede tardar un poco en cambiar después del gesto
const hasta=async(A,cond,ms=3000)=>{const t=Date.now();let v=await A.ve();while(!cond(v)&&Date.now()-t<ms){await espera(150);v=await A.ve()}return v};
const PARTES={
/* ---- toda frase tiene que oírse, con su voz y sin confundirse con otra ---- */
...Object.fromEntries([1,2].map(n=>['voz'+n,async()=>{
 const A=await nueva({datos:{scan:false,gest:'no',guard:300,sayWord:false}});await despierta(A);const robot={},mal=[];let bien=0;
 for(const [id,nom] of CATS.filter((_,i)=>i%2===n-1)){await A.toca('.bar .home');await espera(350);await A.toca(`main [data-v=${id}]`);await espera(350);
  const L=await A.mira(()=>[...document.querySelectorAll('main [data-act=say]')].map(e=>e.dataset.t));
  for(const t of L){const r=await A.reloj();await espera(330);await A.mira(()=>{document.getElementById('call').classList.remove('on')});
   await A.pg.locator(`main [data-act=say][data-t="${t}"]`).click({timeout:4000});const o=await oye(A,r,1600);
   if(suena(o,t))bien++;else if(o.length===1&&o[0].tipo==='robot')(robot[nom]=robot[nom]||[]).push(t);else mal.push(`${nom} › ${t}: ${di(o)}`)}}
 nota(!mal.length,'Todas las frases suenan y dicen lo que pone el botón',mal.join(' · '));nota(bien>0,`${bien} frases suenan con la voz de Antonio`);
 for(const c in robot)nota(false,`${c}: ${robot[c].length} frases suenan con la voz del aparato, no con la suya`,robot[c].join(', '));
 nota(!A.errores.length,'Sin errores internos al decir frases',A.errores);await A.fin()}])),
async voz3(){ // dolor: las 20 partes por 10 grados, y las palabras de alarma y etiquetas
 const A=await nueva({datos:{scan:false,gest:'no',guard:300}});await despierta(A);await lleva(A,'main [data-v=dol]');await espera(300);
 const zonas=await A.mira(()=>[...document.querySelectorAll('main [data-act=dolp]')].map(e=>[e.textContent.trim(),e.dataset.v]));const sin=[],raro=[];let i=0;
 for(const [z,v] of zonas){await lleva(A,'.bar [data-v=home]');await lleva(A,'main [data-v=dol]');await espera(60);const n=1+i++%10;await lleva(A,`main [data-act=dolp][data-v="${v}"]`);await espera(120);const r=await A.reloj();
  if(!await lleva(A,`main [data-act=doln][data-v="${n}"]`)){raro.push(z+': no sale la escala');continue}
  const o=await oye(A,r,1800),m=(await A.ve()).mensaje;if(!o.length||o.some(x=>x.tipo==='mudo'))raro.push(`${z} ${n}: ${di(o)}`);else if(o.some(x=>x.tipo==='robot'))sin.push(m);else if(norm(o.map(x=>x.que).join(' '))!==norm(m))raro.push(`${m}: ${di(o)}`)}
 nota(!raro.length,'Decir dónde y cuánto duele suena siempre',raro.join(' · '));nota(!sin.length,'Dónde y cuánto duele suena con la voz de Antonio',sin.length?`${sin.length} de ${zonas.length} con la voz del aparato, por ejemplo «${sin[0]}»`:'');
 nota(!A.errores.length,'Sin errores internos en Dolor',A.errores);await A.fin()},

/* ---- un día de Antonio, solo con los ojos ---- */
async dia1(){
 const A=await nueva({datos:{scanSpd:2500}});await despierta(A);
 let e=await paso(A,'Necesito');if(e.ok)nota(e.ve.titulo==='Necesito','Entra en Necesito cerrando los ojos',e.ve.titulo);
 e=await paso(A,'Tengo sed');if(e.ok){const o=await oye(A,e.desde);nota(suena(o,'Tengo sed'),'Pide agua y se oye con su voz',di(o));nota(e.ve.titulo==='Necesito','Tras decirlo sigue en el mismo sitio',e.ve.titulo)}
 const x=await cierra3(A);nota(x.ve.titulo==='Inicio','Cerrar los ojos 3 segundos vuelve a Inicio',x.ve.titulo,x.ve.titulo==='Inicio'?'':await A.foto('dia1-3s'));nota(!x.oyo.length,'Al volver a Inicio no dice ni elige nada sin querer',di(x.oyo));
 e=await paso(A,'Dolor');e=await paso(A,'Tripa');if(e.ok)nota(/¿Cuánto\?/.test(e.ve.titulo),'Tras decir dónde le duele, pregunta cuánto',e.ve.titulo);
 e=await paso(A,/^\D*7/);if(e.ok){const o=await oye(A,e.desde);nota(o.length&&!o.some(x=>x.tipo==='mudo'),'Dice cuánto le duele y se oye',di(o));nota(/tripa.*7 de 10/.test(e.ve.mensaje),'El dolor queda escrito bien',e.ve.mensaje)}
 nota(!A.errores.length,'Sin errores internos',A.errores);await A.fin()},
async dia2(){ // mandar un mensaje a la persona correcta, y arrepentirse
 const A=await nueva({datos:{scanSpd:RAPIDO}});A.mundo.ayudante=true;await despierta(A);
 await paso(A,'Siento');let e=await paso(A,'Te quiero');await espera(600);e=await paso(A,/^📤?\s*Enviar a…/);if(e.ok)nota(/Enviar «Te quiero» a/.test(e.ve.titulo),'Puede mandar la frase que acaba de decir',e.ve.titulo);
 e=await paso(A,'Aida');if(e.ok)e.ve=await hasta(A,v=>v.encima==='confirm');if(e.ok)nota(e.ve.encima==='confirm'&&!A.mundo.enviados.length,'Pregunta antes de enviar',e.ve.titulo);
 e=await paso(A,/No$/);nota(!A.mundo.enviados.length&&!(await A.ve()).encima,'Si dice que no, no se envía nada',A.mundo.enviados);
 e=await paso(A,'Aida');e=await paso(A,/Sí, enviar/);await espera(2500);
 nota(A.mundo.enviados.length===1&&A.mundo.enviados[0].tel==='34600111222'&&A.mundo.enviados[0].texto==='Te quiero','Llega a Aida, una sola vez y con el texto exacto',A.mundo.enviados);
 const v=await A.ve();nota(/Enviado a Aida/.test(v.franja),'Le dice que se ha enviado',v.franja);await A.fin()},
async dia3(){ // escribir letra a letra
 const A=await nueva({datos:{scanSpd:RAPIDO}});await despierta(A);await paso(A,'Escribir');
 for(const l of 'no'){let e=await A.elige(new RegExp('^'+l+'$'),{max:process.env.CI?120:90});if(!e.ok){nota(false,`No puede escribir la «${l}»`,e.vistas.slice(0,30));break}
  const v=await A.ve();if(v.caja.length>1||v.mensaje.slice(-1).toLowerCase()!==l){e=await A.elige(new RegExp('^'+l+'$'),{max:process.env.CI?80:60})}}
 await espera(500);let v=await A.ve();nota(v.mensaje==='no','Escribe «no» letra a letra con los ojos',v.mensaje);
 const e=await A.elige(/🔊 Hablar/,{max:process.env.CI?120:90});if(e.ok){await A.elige(/^🔊 Hablar$/,{max:30}); // primero la fila, luego el botón
  let o=[];for(let i=0;i<20&&!o.length;i++){o=(await A.oido(e.desde)).filter(x=>norm(x.que)==='no');if(!o.length)await espera(200)}nota(o.length&&o.every(x=>x.tipo==='suvoz'),'Lo escrito se oye al elegir Hablar',di(o))}
 const x=await cierra3(A);nota(x.ve.titulo==='Inicio','Sale de Escribir cerrando los ojos 3 segundos',x.ve.titulo);await A.fin()},
async dia4(){ // la alarma
 const A=await nueva({datos:{scanSpd:RAPIDO}});A.mundo.ayudante=true;await despierta(A);const e=await paso(A,'Pedir ayuda');
 if(e.ok){const v=await hasta(A,v=>v.encima==='alarm');nota(v.encima==='alarm','AYUDA abre la alarma',v.titulo);await espera(3500);const s=await A.mira(()=>[window.__A.fuerte||0,window.__A.nivel||0]);const o=await A.oido(e.desde);nota(s[0]>=4,'La sirena suena fuerte',s);nota(o.some(x=>x.que==='necesito ayuda'&&x.tipo==='suvoz'),'Su voz pide ayuda por encima de la sirena',di(o));
  await espera(3000);{const E=A.mundo.enviados;nota(E.length===2&&E.every(x=>/AYUDA URGENTE/.test(x.texto))&&E.map(x=>x.tel).join()==='34600111222,34600333444','Avisa a la familia una vez, por WhatsApp, a cada persona elegida',E);let i='';for(let k=0;k<30&&!/✓/.test(i);k++){i=await A.mira(()=>document.getElementById('sosinfo').textContent);await espera(200)}nota(/✓ Aviso enviado a Aida y Tonino/.test(i),'La alarma dice a quién ha avisado',i);await A.foto('pantalla-alarma')}
  const x=await cierra3(A,3700);nota(null,'Con la alarma sonando, 3 segundos con los ojos cerrados',x.ve.encima==='alarm'?'la alarma sigue':'la alarma se para y va a '+x.ve.titulo);
  if((await A.ve()).encima==='alarm'){const p=await paso(A,'Parar',{max:20});if(p.ok){const v=await hasta(A,v=>!v.encima);nota(!v.encima,'Puede parar la alarma él solo',v.titulo)}}
  await espera(1200);const q=await A.mira(()=>window.__A.nivel);nota(q<.02,'Al pararla se queda en silencio',q)}
 await A.fin()},
async dia5(){ // radio y WhatsApp que llega
 const A=await nueva({datos:{scanSpd:RAPIDO,waSeen:[]}});A.mundo.ayudante=true;await despierta(A);await paso(A,'Ocio');await paso(A,'Radio');let e=await paso(A,'COPE');await espera(800);
 let r=await A.mira(()=>document.getElementById('ocioBar').innerText);nota(/COPE/.test(r)&&(await A.oido()).some(x=>x.tipo==='archivo'),'Pone la radio con los ojos',r);
 e=await paso(A,/Apagar radio/);if(e.ok)nota(!await A.mira(()=>document.getElementById('ocioBar').classList.contains('on')),'La apaga con los ojos');
 await cierra3(A);A.mundo.n=1;A.mundo.mensajes.push({n:1,k:'k1',de:'Aida',texto:'Hola tío, ¿quieres que vaya esta tarde?',t:Date.now()});await espera(3500);
 let v=await A.ve();nota(v.encima==='wam','Un WhatsApp nuevo sale en grande',v.titulo);
 if(v.encima){e=await paso(A,'Sí');e=await paso(A,/No enviar/,{max:4});await espera(4500);nota(!A.mundo.enviados.length,'Le da tiempo a cancelar una respuesta elegida sin querer',A.mundo.enviados);
  if((await A.ve()).encima==='wam'){e=await paso(A,'Sí');await espera(6000);nota(A.mundo.enviados.length===1&&A.mundo.enviados[0].texto==='Sí'&&/600111222$/.test(A.mundo.enviados[0].tel),'Responde a quien le ha escrito',A.mundo.enviados)}}
 nota(!A.errores.length,'Sin errores internos',A.errores);await A.fin()},

/* ---- la tablet lleva días encendida y se publica una versión nueva ---- */
async actualiza(){
 if(URL_)return nota(null,'Se pone sola la versión nueva','solo se puede probar con los archivos, no con --url');
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'antonio-ver-'));for(const n of fs.readdirSync(RAIZ))if(n!=='index.html'&&n!=='.git')fs.symlinkSync(path.join(RAIZ,n),path.join(dir,n));
 const h=fs.readFileSync(path.join(RAIZ,'index.html'),'utf8'),pub=v=>fs.writeFileSync(path.join(dir,'index.html'),v?h.replace(/const VERSION='[^']*'/,`const VERSION='${v}'`):h);pub('');
 const A=await nueva({raiz:dir,datos:{scanSpd:RAPIDO},antes:"{const D=Date.now.bind(Date);window.__sk=0;Date.now=()=>D()+window.__sk;window.__vida=Math.random()}"});A.mundo.ayudante=true;
 const f24=async()=>{for(const type of ['rawKeyDown','keyUp'])await A.cdp.send('Input.dispatchKeyEvent',{type,key:'F24',code:'F24',windowsVirtualKeyCode:135})};
 const vida=()=>A.mira(()=>window.__vida).catch(()=>0),pasa=m=>A.mira(m=>{window.__sk+=m*60000},m),mas=()=>A.mira(()=>{document.querySelector('.bar .home').click();document.querySelector('main [data-v=mas]').click();return document.querySelector('main').innerText});
 const cambia=async(v,s)=>{for(const t=Date.now();Date.now()-t<s*1000;await espera(300)){const w=await vida();if(w&&w!==v)return true}return false};
 const busca=()=>A.mira(()=>{dispatchEvent(new Event('online'))}); // en vez de esperar un cuarto de hora a que vuelva a mirar
 let v=await vida();pub('prueba 2');await pasa(20);await busca();nota(!await cambia(v,9),'Si al volver se quedaría sin voz, no se actualiza');
 let t=await mas();nota(/versión nueva \(prueba 2\)/.test(t)&&/toca la pantalla/.test(t),'Más opciones dice que hay versión nueva y qué hacer',t.slice(-260));
 await lleva(A,'.bar .home');await f24();await espera(400);let e=await paso(A,'Siento');e=await paso(A,'Te quiero');await busca();nota(!await cambia(v,9),'Con Antonio usándolo, no se actualiza');
 await pasa(20);A.mundo.ayudante=false;await espera(12000);await busca();nota(!await cambia(v,9),'Con el ayudante parado, no se actualiza');
 A.mundo.ayudante=true;await espera(6000);await A.mira(()=>{document.querySelector('.bar .home').click();document.querySelector('main [data-v=ocio]').click();document.querySelector('main [data-v=radio]').click();document.querySelector('main [data-act=radio]').click()});await pasa(20);await busca();nota(!await cambia(v,9),'Con la radio puesta, no se actualiza');
 await A.mira(()=>{document.querySelector('#ocioBar [data-act=ociostop]').click();document.querySelector('.bar .home').click()});const men=(await A.ve()).mensaje;await pasa(20);await busca();nota(await cambia(v,25),'Sin nadie usándolo, se pone sola la versión nueva');
 await hasta(A,x=>/Ojos/.test(x.camara),20000);const s=await A.mira(k=>JSON.parse(localStorage.getItem(k)),A.clave),y=await A.ve();
 nota(s.tel.Aida===TEL.Aida&&s.his.includes('Te quiero')&&s.gest==='blink'&&/Te quiero/.test(y.mensaje)&&y.mensaje===men,'Al actualizarse no se pierde nada, ni lo que había escrito',{men,y:y.mensaje,his:s.his.slice(0,2)});
 await f24();await espera(600);e=await paso(A,'Necesito');e=await paso(A,'Tengo sed');nota(suena(await oye(A,e.desde||0),'Tengo sed'),'Después sigue eligiendo con los ojos y con su voz');
 v=await vida();await pasa(30);await busca();nota(!await cambia(v,9),'Ya actualizada, no se recarga otra vez');t=await mas();nota(/Versión prueba 2/.test(t)&&!/versión nueva/.test(t),'Más opciones pone la versión nueva',t.slice(-160));
 nota(!A.errores.length,'Sin errores internos',A.errores);await A.fin()},

/* ---- la radio con el navegador mudo, emisoras lentas y cortes ---- */
async radio(){
 const A=await nueva({datos:{scanSpd:RAPIDO},antes:"{const O=Audio;window.Audio=function(...a){const x=new O(...a),p=x.play;x.play=function(){if(/^https/.test(this.src))window.__R=this;return p.call(this)};return x}}"});
 let tarda=0,falla=0;await A.ctx.route(/flumotion|streamtheworld|rndfnk|ondacero/,async r=>{await espera(tarda);if(falla>0){falla--;return r.abort()}return r.fallback()});
 const ve=()=>A.mira(()=>({t:document.getElementById('ociotxt').textContent,on:document.getElementById('ocioBar').classList.contains('on'),mudo:document.getElementById('mudo').classList.contains('on'),s:window.__R&&!__R.paused&&__R.currentTime>0}));
 const hastaR=async(c,ms=12000)=>{const t=Date.now();let v=await ve();while(!c(v)&&Date.now()-t<ms){await espera(100);v=await ve()}return v};
 const pon=n=>A.mira(n=>{[...document.querySelectorAll('main [data-act=radio]')].find(b=>b.dataset.n===n).click()},n);
 await paso(A,'Ocio');await paso(A,'Radio');await paso(A,'COPE');let v=await hastaR(v=>v.mudo,3000);
 nota(v.on&&v.mudo&&!v.s&&/toca la pantalla/.test(v.t),'Radio sin sonido: avisa de que hay que tocar y no dice que suena',v);await A.foto('radio-muda');
 await despierta(A);v=await hastaR(v=>v.s&&v.t==='📻 COPE');nota(v.s&&!v.mudo&&v.t==='📻 COPE','La radio arranca sola al tocar la pantalla',v);
 tarda=4000;await pon('Radio Marca');v=await hastaR(v=>/Poniendo/.test(v.t),1500);await pon('Radio Marca');await espera(300);const w=await ve();
 nota(/Poniendo/.test(v.t)&&w.on&&/Poniendo/.test(w.t),'Mientras una emisora tarda dice «Poniendo…» y elegirla otra vez no la apaga',[v,w]);v=await hastaR(v=>v.s&&v.t==='📻 Radio Marca');nota(v.s&&v.t==='📻 Radio Marca','La emisora lenta acaba sonando',v);
 tarda=0;falla=2;await A.mira(()=>{__R.dispatchEvent(new Event('error'))});v=await hastaR(v=>/Recuperando/.test(v.t),1500);const x=await hastaR(v=>v.s&&v.t==='📻 Radio Marca');nota(/Recuperando/.test(v.t)&&x.s,'Si la radio se corta, vuelve sola',[v,x]);
 falla=99;await pon('COPE');v=await hastaR(v=>!v.on,15000);const a=(await A.ve()).aviso;nota(!v.on&&/no funciona ahora/.test(a),'Si una emisora no emite, lo dice y se quita',[v,a]);
 nota(!A.errores.length,'Sin errores internos',A.errores);await A.fin()},

/* ---- empezar sin que nadie toque la pantalla ---- */
async reinicio(){
 const A=await nueva({datos:{scanSpd:RAPIDO}});let e=await paso(A,'Necesito');e=await paso(A,'Tengo sed');const o=await oye(A,e.desde||0,3000),v=await A.ve();
 const mudo=!suena(o,'Tengo sed');nota(mudo?null:true,'Tras reiniciar la tablet habla sin que nadie toque la pantalla','no: el navegador pide un toque. En la tablet lo da el ayudante de Windows, que aquí no está',mudo?await A.foto('reinicio-mudo'):'');
 if(mudo){const txt=await A.mira(()=>[...document.querySelectorAll('body *')].filter(e=>!e.children.length&&/sonido|toca una vez|sin voz/i.test(e.textContent)&&e.getClientRects().length&&getComputedStyle(e).opacity>0).map(e=>[e.textContent.trim(),parseFloat(getComputedStyle(e).fontSize)]));
  nota(txt.some(x=>x[1]>=24),'Si está mudo, lo avisa en grande mientras dure',txt.length?txt:'no hay ningún aviso de que no suena')}
 await despierta(A);await espera(600);await cierra3(A);e=await paso(A,'Necesito');e=await paso(A,'Tengo sed');nota(suena(await oye(A,e.desde||0),'Tengo sed'),'Con un toque recupera la voz');
 await A.pg.reload();await espera(6000);const s=await A.mira(k=>JSON.parse(localStorage.getItem(k)),A.clave);nota(s.tel.Aida===TEL.Aida&&s.his.includes('Tengo sed')&&s.gest==='blink','Al reiniciar no se pierde nada guardado',{tel:s.tel,gest:s.gest});await A.fin()},

/* ---- su cara no es perfecta ---- */
...Object.fromEntries(['normal','temblor','semiperdida','cansado'].map(c=>['cara_'+c,async()=>{
 const A=await nueva({cara:c==='cansado'?'normal':c,datos:{scanSpd:2500}});await despierta(A);const NOM={normal:'cara normal',temblor:'la cámara lee mal un instante',semiperdida:'la cámara pierde la cara un instante',cansado:'no cierra los ojos del todo'}[c];
 if(c==='cansado'){await A.cara({cara:{cierre:.8,ruido:14,mueve:6}});const a=await A.elige('Escribir',{max:20,ms:1300});nota((await A.ve()).titulo==='Escribir'?true:null,`Con ${NOM} y sin calibrar, le reconoce`,'no le reconoce: hay que calibrar');
  await A.pg.click('#scanstop');await espera(400);await A.toca('main [data-v=mas]');await espera(700);await A.toca('main [data-v=cfg]');await espera(700);await A.toca('[data-act=gest],[data-act=cfg][data-k=gest][data-v=blink]');await espera(900);await A.toca('.bar .home').catch(()=>{});
  await A.pg.click('#scanstop').catch(()=>{});await espera(700);await lleva(A,'main [data-v=mas]');await espera(300);await lleva(A,'main [data-v=cfg]');await espera(300);const p=lleva(A,'[data-act=calib]');
  for(let i=0;i<80;i++){const t=await A.mira(()=>document.querySelector('#calib p').textContent);if(/cierra/.test(t)){await A.ojos(1);break}await espera(100)}await espera(4200);const t=await A.mira(()=>document.querySelector('#calib p').textContent);await A.ojos(0);nota(/Listo/.test(t),'Calibrar funciona con sus ojos',t);await espera(2500);
  await A.mira(k=>{const s=JSON.parse(localStorage.getItem(k));s.scan=true;s.gest='blink';localStorage.setItem(k,JSON.stringify(s))},A.clave);await A.pg.reload();await espera(7000)}
 let mal=[];const N=c==='normal'?3:2;
 for(let i=0;i<N;i++){const e=await A.elige('Necesito',{max:70});const v=await A.ve();if(v.titulo!=='Necesito')mal.push(`eligió Necesito y salió ${v.titulo}`);const x=await cierra3(A);if(x.ve.titulo!=='Inicio'||x.oyo.length)mal.push(`3 s: acabó en ${x.ve.titulo}${x.oyo.length?' y dijo '+di(x.oyo):''}`);if((await A.ve()).titulo!=='Inicio')await lleva(A,'.bar [data-v=home]');await espera(700)}
 nota(!mal.length,`Con ${NOM}: elige lo que quiere y vuelve a Inicio con 3 segundos (${N} veces)`,mal.join(' · '),mal.length?await A.foto('cara-'+c):'');
 // dentro de una lista larga, los 3 segundos no deben decir ninguna frase
 await lleva(A,'main [data-v=humor]');await espera(3500);const x=await cierra3(A);nota(x.ve.titulo==='Inicio'&&!x.oyo.length,`Con ${NOM}: desde Humor vuelve sin soltar una frase`,`${x.ve.titulo}, ${di(x.oyo)}`);
 if(c==='normal'){const r=await A.reloj();let cambios=0;for(let i=0;i<8;i++){await A.cierra(130);await espera(900);if((await A.ve()).titulo!=='Inicio')cambios++}nota(!cambios&&!(await A.oido(r)).length,'Parpadear normal no elige nada',cambios);
  // se admite 1 de 10: con todo el ordenador atascado, la cara simulada también se congela. Sin el arreglo fallaban 7
  let malos=0;for(let i=0;i<10;i++){await A.mira(()=>{const a=window.__A;a.cerrados=1;a.desde=performance.now();setTimeout(()=>{a.cerrados=0;a.desde=0},130);setTimeout(()=>{const t=performance.now();while(performance.now()-t<600);},190)});await espera(1500);if((await A.ve()).titulo!=='Inicio'){malos++;await lleva(A,'.bar [data-v=home]');await espera(900)}}
  nota(malos<2,'Parpadear no elige nada aunque la tablet se atasque un instante',malos+' de 10');await lleva(A,'.bar [data-v=home]');
  await A.ojos(1);await espera(12000);await A.ojos(0);await espera(900);nota((await A.ve()).titulo==='Inicio'&&!(await A.oido(r)).length,'Si se duerme con los ojos cerrados, no elige nada',(await A.ve()).titulo);
  await A.cara({sinCara:true});await espera(2500);const a=(await A.ve()).caja.join();await espera(4000);const b=await A.ve();nota(a===b.caja.join()&&/No veo/.test(b.estado),'Si no ve su cara, espera y lo dice',b.estado);await A.cara({sinCara:false});await espera(3500);nota((await A.ve()).caja.join()!==a,'Cuando vuelve a verle, sigue solo')}
 await A.fin()}])),

/* ---- que nunca se quede atrapado: los 3 segundos desde cada sitio ---- */
async salidas(){
 const A=await nueva({datos:{scanSpd:2500,videos:'Goles | https://www.youtube.com/watch?v=abcdefghijk',waMsgs:[{k:'a',de:'Aida',x:'Hola',t:Date.now(),l:1}]}});A.mundo.ayudante=true;await despierta(A);
 const png=await A.pg.screenshot({type:'png',clip:{x:0,y:0,width:200,height:150}});await A.mira(async b=>{const B=await (await fetch('data:image/png;base64,'+b)).blob();const r=indexedDB.open('antonio-fotos',1);await new Promise(o=>{r.onupgradeneeded=()=>r.result.createObjectStore('f',{autoIncrement:true});r.onsuccess=o});const t=r.result.transaction('f','readwrite');t.objectStore('f').add(B);await new Promise(o=>t.oncomplete=o);r.result.close()},png.toString('base64'));
 const h='.bar [data-v=home]',S=[['Escribir',['main [data-v=kb]']],['Escala de dolor',['main [data-v=dol]','main [data-act=dolp]']],['Vídeos',['main [data-v=ocio]','main [data-v=vid]']],['Un vídeo abierto',['main [data-v=ocio]','main [data-v=vid]','main [data-act=video]']],['Las fotos',['main [data-v=ocio]','main [data-act=fotos]']],['Enviar a…',['main [data-v=emo]','main [data-t="Te quiero"]','#call [data-act=sendpick]']],['¿Seguro que quieres enviar?',['main [data-v=emo]','main [data-t="Te quiero"]','#call [data-act=sendpick]','main [data-v=Aida]']],['Mensajes de WhatsApp',['main [data-v=per]','main [data-v=wam]']],['Un mensaje abierto',['main [data-v=per]','main [data-v=wam]','main [data-act=waopen]']],['El mensaje en grande',['main [data-v=emo]','main [data-t="Te quiero"]','.side [data-act=show]']]];
 for(const [n,Q] of S){await lleva(A,h);await espera(200);let ok=true;for(const q of Q){ok=await lleva(A,q)&&ok;await espera(450)}if(!ok){nota(null,'No he podido llegar a: '+n);continue}
  await espera(700);const antes=await A.ve(),x=await cierra3(A);const bien=x.ve.titulo==='Inicio'&&!x.ve.encima;nota(bien,`Sale de «${n}» con los ojos cerrados 3 segundos`,`sigue en ${x.ve.titulo}`,bien?'':await A.foto('salidas-'+norm(n).replace(/\W+/g,'-')));
  if(!bien)for(const q of ['#video [data-act=videoclose]','#fotos [data-act=fotoclose]','#confirm [data-act=cfno]','#wam.on [data-act=wacerrar]'])if(await A.mira(q=>!!document.querySelector(q)?.offsetParent||!!document.querySelector(q)?.getClientRects().length,q))await lleva(A,q);
  await A.mira(()=>document.getElementById('big').classList.remove('on'))}
 nota(!A.mundo.enviados.length,'Volver a Inicio nunca envía nada',A.mundo.enviados);
 for(const [n,Q] of [['Más opciones',['main [data-v=mas]']],['Ajustes',['main [data-v=mas]','main [data-v=cfg]']],['Últimas',['main [data-v=mas]','main [data-v=his]']]]){await lleva(A,h);await espera(300);for(const q of Q){await lleva(A,q);await espera(400)}const x=await cierra3(A);nota(x.ve.titulo==='Inicio'?true:null,`Si alguien se deja abierto «${n}», Antonio puede volver`,`no: ahí la cámara y el barrido están apagados (sigue en ${x.ve.titulo})`)}
 await A.fin()},

/* ---- situaciones difíciles ---- */
async sin_internet(){
 const A=await nueva({datos:{scanSpd:RAPIDO}});A.mundo.ayudante=true;await despierta(A);A.mundo.internet=false;A.mundo.wa='fallo';
 await paso(A,'Sí / No');if((await hasta(A,v=>v.titulo==='Sí / No')).titulo==='Inicio')await paso(A,'Sí / No'); // si el sonido se activa justo entonces, el recuadro vuelve a empezar y hay que repetir
 let e=await paso(A,'Gracias');nota(suena(await oye(A,e.desde||0),'Gracias'),'Sin internet sigue hablando con su voz');
 await cierra3(A);e=await paso(A,'Pedir ayuda');let t='';for(let i=0;i<40&&!/No se pudo/.test(t);i++){await espera(500);t=await A.mira(()=>document.getElementById('sosinfo').textContent)}await A.foto('pantalla-alarma-sin-internet');nota(/No se pudo avisar a Aida y Tonino: no hay internet/.test(t),'Sin internet, la alarma suena y dice que no ha podido avisar',t);await A.fin()},
async ayudante_caido(){ // el ayudante de Windows se para: él no puede arrancarlo ni contestar a una pregunta del navegador
 const A=await nueva({datos:{scanSpd:RAPIDO}});A.mundo.ayudante=true;await despierta(A);await espera(2500);const nav=[];await A.cdp.send('Page.enable');A.cdp.on('Page.frameRequestedNavigation',e=>nav.push(e.url));
 A.mundo.ayudante=false;let v=await hasta(A,v=>/parado/.test(v.franja),20000);nota(/Se arranca solo/.test(v.franja)&&!await A.mira(()=>!!document.querySelector('[data-act=waarranca]')),'Si el ayudante se para, lo dice y no ofrece un botón que él no puede usar',v.franja);await A.foto('pantalla-ayudante-parado');
 await paso(A,'Siento');const e=await paso(A,'Te quiero');nota(suena(await oye(A,e.desde),'Te quiero'),'Con el ayudante parado sigue hablando con su voz');
 await paso(A,/^📤?\s*Enviar a…/);await paso(A,'Aida');await paso(A,/Sí, enviar/);await espera(5000);v=await A.ve();nota(/Enviando a Aida/.test(v.franja)&&!A.mundo.enviados.length,'Un mensaje pedido entonces espera',v.franja);
 A.mundo.ayudante=true;v=await hasta(A,v=>/Enviado a Aida/.test(v.franja),15000);nota(/Enviado a Aida/.test(v.franja)&&A.mundo.enviados.length===1,'Y sale una sola vez cuando el ayudante vuelve',[v.franja,A.mundo.enviados]);
 A.mundo.ayudante=false;A.mundo.enviados.length=0;await espera(7000);await cierra3(A);await paso(A,'Pedir ayuda');await espera(8000);const s=(await A.ve()).encima;A.mundo.ayudante=true;let t='';for(let i=0;i<80&&!/✓ Aviso enviado/.test(t);i++){await espera(500);t=await A.mira(()=>document.getElementById('sosinfo').textContent)}
 nota(s==='alarm'&&/✓ Aviso enviado/.test(t)&&A.mundo.enviados.length===2,'AYUDA suena con el ayudante parado y avisa a la familia en cuanto vuelve',[s,t,A.mundo.enviados]);
 nota(!nav.some(u=>/^antonio-wa/.test(u)),'Nunca abre una pregunta del navegador que no puede contestar',nav);nota(!A.errores.length,'Sin errores internos',A.errores);await A.fin()},
async tablet_lenta(){
 const A=await nueva({datos:{scanSpd:2500},lento:process.env.CI?1.5:4});A.mundo.ayudante=true;await despierta(A);const e=await paso(A,'Necesito');const v=await hasta(A,v=>v.titulo==='Necesito');nota(e.ok&&v.titulo==='Necesito','Con la tablet lenta elige bien',v.titulo);const x=await cierra3(A,4200);nota(x.ve.titulo==='Inicio','Con la tablet lenta, 3 segundos vuelven a Inicio',x.ve.titulo);await A.fin()},
async doble(){
 const A=await nueva({datos:{scanSpd:RAPIDO}});A.mundo.ayudante=true;await despierta(A);await paso(A,'Siento');const e=await paso(A,'Te quiero');await A.cierra(700);await espera(1500);const o=await A.oido(e.desde);nota(o.every(x=>x.que==='te quiero')&&(await A.ve()).titulo==='Siento','Cerrar los ojos dos veces seguidas no elige otra cosa',di(o));await A.fin()},
/* algo aparece en la pantalla justo mientras tiene los ojos cerrados: no puede verlo, así que no debe elegirlo */
async interrupciones(){
 for(const [n,antes,salta] of [['llega un WhatsApp',true,A=>{A.mundo.n=1;A.mundo.mensajes.push({n:1,k:'k9',de:'Aida',texto:'¿Vendo tu coche?',t:Date.now()})}],['le llaman',true,A=>{A.mundo.llamada={estado:'entrante',n:5,quien:'Aida',desde:Date.now(),video:false}}]]){
  const A=await nueva({datos:{scanSpd:2500,waSeen:[]}});A.mundo.ayudante=antes;await despierta(A);await espera(2500);let hubo=false,lanzada=false;
  for(let i=0;i<20&&!hubo;i++){await espera(400);const a=await A.ve();if(!a.caja.length||a.franja)continue;const r=await A.reloj(),t0=Date.now();await A.ojos(1);if(!lanzada){lanzada=true;salta(A)}
   while(Date.now()-t0<2300&&!hubo){await espera(80);const v=await A.ve();hubo=!!((v.franja&&!a.franja)||(v.encima&&!a.encima))}
   if(hubo)await espera(Math.max(100,Math.min(1350,2750-(Date.now()-t0)))); // los abre un poco después, sin llegar a los 3 segundos
   await A.ojos(0);await espera(900);if(!hubo){await lleva(A,'.bar [data-v=home]');continue}
   const eligio=await A.mira(r=>window.__A.actos.filter(x=>x.t>r).map(x=>x.n),r);nota(eligio.every(x=>a.caja.includes(x)),`Si ${n} mientras tiene los ojos cerrados, no elige algo que no ha visto`,`miraba «${a.caja}» y eligió «${eligio}»`);
   await espera(6000);nota(!A.mundo.enviados.length&&!A.mundo.pedidos.length,`Si ${n}, no se envía ni se contesta nada sin querer`,[A.mundo.enviados,A.mundo.pedidos])}
  if(!hubo)nota(null,'No he podido provocar: '+n);await A.fin()}},
async camara(){
 const A=await nueva({camara:'no',datos:{scanSpd:RAPIDO}});await espera(3000);const v=await A.ve();nota(/reintent/i.test(v.camara),'Si la cámara falla, lo dice y lo reintenta',v);const s=await A.mira(k=>JSON.parse(localStorage.getItem(k)).gest,A.clave);nota(s==='blink','No le apaga su forma de elegir',s);await A.foto('sin-camara');await A.fin();
 // largo y tildes
 const B=await nueva({datos:{scan:false,gest:'no',custom:{nec:['Dile a Ramón que mañana, después del desayuno, me gustaría que viniéramos todos juntos a ver el partido, ¿vale? ¡Qué ilusión, coño!','<b>Ñoño</b> "comillas" & más']}}});await despierta(B);await B.toca('main [data-v=nec]');await espera(400);const L=await B.mira(()=>[...document.querySelectorAll('main .tile')].map(e=>[e.textContent.trim(),e.scrollWidth>e.clientWidth+8||e.scrollHeight>e.clientHeight+8]));
 nota(L.some(x=>x[0].includes('<b>Ñoño</b>')),'Frases con tildes, comillas y signos salen tal cual');nota(!L.some(x=>x[1]),'Las frases largas caben en su botón',L.filter(x=>x[1]).map(x=>x[0].slice(0,40)));await B.fin()},

/* ---- mirar todas las pantallas buscando incoherencias ---- */
async pantallas(){
 const A=await nueva({datos:{scanSpd:2500,scan:true,gest:'blink',videos:'Goles | https://www.youtube.com/watch?v=abcdefghijk'}});A.mundo.ayudante=true;const orden=[],tapados=[],peq=[],cort=[],dib=[];
 const P=[['inicio','Inicio',[]],...CATS.map(([i,n])=>[i,n,[`main [data-v=${i}]`]]),['cuanto','¿Cuánto duele?',['main [data-v=dol]','main [data-act=dolp]']],['radio','Radio',['main [data-v=ocio]','main [data-v=radio]']],['musica','Música',['main [data-v=ocio]','main [data-v=mus]']],['videos','Vídeos',['main [data-v=ocio]','main [data-v=vid]']],['enviar','Tras decir una frase',['main [data-v=emo]','main [data-t="Te quiero"]']],['aquien','Enviar a…',['main [data-v=emo]','main [data-t="Te quiero"]','#call [data-act=sendpick]']],['persona','Tras elegir a Aida',['main [data-v=per]','main [data-t=Aida]']],['escribir','Escribir',['main [data-v=kb]']]];
 for(const [id,n,Q] of P){await A.mira(()=>document.querySelector('.bar [data-v=home]').click());await espera(150);for(const q of Q){await lleva(A,q);await espera(350)}await espera(600);await A.foto('pantalla-'+id);
  const D=await A.mira(async()=>{const vis=e=>e.getClientRects().length>0,nom=e=>((e.dataset.act==='say'&&e.dataset.t)||e.getAttribute('aria-label')||e.textContent||'').replace(/\s+/g,' ').trim().slice(0,50);
   const E=[...document.querySelectorAll('main [data-act],#call.on [data-act],.top .side [data-act],.bar [data-act]')].filter(e=>vis(e)&&!e.closest('.noscan'));const fr=[];
   for(const e of E){e.scrollIntoView({block:'nearest'});const r=e.getBoundingClientRect();const pts=[[.5,.5],[.15,.2],[.85,.2],[.15,.8],[.85,.8]];const T=pts.map(([a,b])=>document.elementsFromPoint(r.left+r.width*a,r.top+r.height*b).find(x=>!['scanpad','blinkcam','camst','scanbadge'].includes(x.id))).filter(x=>x&&!e.contains(x)&&!x.contains(e));
    const s=e.querySelector(':scope>span:not(.mic)')||e;fr.push({n:nom(e),w:Math.round(r.width),h:Math.round(r.height),tapa:T.length>=2?(T[0].closest('[id]')||T[0]).id:'',corta:e.scrollWidth>e.clientWidth+2||s.scrollWidth>e.clientWidth+2,dib:e.classList.contains('tile')&&!e.querySelector('img')&&!e.closest('.escala')&&!/^(\+|■|💬)/.test(e.textContent)&&e.querySelectorAll('span').length<2,bar:!!e.closest('.bar'),vol:e.classList.contains('volver')})}
   window.scrollTo(0,0);return fr});
  orden.push([n,Math.round((D.filter(x=>!x.bar).length+1)*2.5)]);
  D.filter(x=>x.tapa).forEach(x=>tapados.push(`${n} › ${x.n} (lo tapa ${x.tapa})`));{const q=D.filter(x=>x.h<56||x.w<56);if(q.length)peq.push(`${n}: ${q.length} botones de ${q[0].w}×${q[0].h} puntos (${q.slice(0,3).map(x=>x.n).join(', ')}…)`)};D.filter(x=>x.corta).forEach(x=>cort.push(`${n} › ${x.n}`));
  if(id!=='inicio'&&!D.some(x=>x.vol)&&id!=='escribir')nota(false,`${n}: falta un botón claro para volver`)}
 nota(!tapados.length,'Ningún botón queda tapado por otra cosa',tapados.join(' · '));nota(peq.length?null:true,'Todos los botones son grandes',peq.join(' · '));nota(!cort.length,'Ningún texto se sale de su botón',cort.join(' · '));
 const lento=orden.filter(x=>x[1]>30&&x[0]!=='Escribir');nota(lento.length?null:true,'El barrido llega a AYUDA en menos de 30 segundos',lento.map(x=>`${x[0]}: ${x[1]} s`).join(' · '));
 // textos
 const F=await A.mira(async()=>{const out={};for(const id of ['nec','dol','sino','emo','per','humor','cui','ocio']){document.querySelector('.bar [data-v=home]').click();await new Promise(r=>setTimeout(r,60));document.querySelector(`main [data-v=${id}]`).click();await new Promise(r=>setTimeout(r,60));out[id]=[...document.querySelectorAll('main [data-act=say]')].map(e=>e.dataset.t)}return out});
 const rep={};for(const c in F)for(const t of F[c])(rep[norm(t)]=rep[norm(t)]||[]).push(CATS.find(x=>x[0]===c)[1]);const dup=Object.entries(rep).filter(x=>x[1].length>1);nota(dup.length?null:true,'Ninguna frase está repetida en dos sitios',dup.map(x=>`«${x[0]}» en ${x[1].join(' y ')}`).join(' · '));
 nota(!A.errores.length,'Sin errores internos en ninguna pantalla',A.errores);await A.fin()},

/* ---- todo lo que se ha ido añadiendo, una cosa detrás de otra (funciones.mjs) ---- */
...Object.fromEntries(Array.from({length:GRUPOS},(_,g)=>['lista'+(g+1),async()=>{
 const pide=arg('funcion','').split(',').filter(Boolean);
 for(const f of FUNCIONES.filter(f=>f.prueba).filter((f,i)=>pide.length?pide.includes(f.id)&&g===0:i%GRUPOS===g)){let A,r;
  try{const d=f.ojos?{scan:true,gest:'blink',scanSpd:2500,...f.datos}:f.datos;A=await abre({raiz:RAIZ,url:URL_,carpeta:SAL,datos:d,mas:f.mas||{},oscuro:!!f.oscuro,antes:f.antes});A.mundo.ayudante=!!f.ayudante;if(!f.mas)await despierta(A);
   r=await f.prueba(A);if(r[0]===true&&A.errores.length)r=[false,'errores internos: '+A.errores]}catch(e){r=[false,'no se ha podido terminar: '+e.message.split('\n').slice(0,2).join(' ')]}
  nota(r[0],`[${f.id}] ${f.que}`,r[0]===true?'':r[1],r[0]===false&&A?await A.foto('funcion-'+f.id).catch(()=>''):'');if(A)await A.fin()}}]))
};

const pedidas=arg('partes','').split(',').filter(Boolean);
if(process.argv.includes('--lista'))console.log(JSON.stringify(Object.keys(PARTES)));
else if(process.argv.includes('--una')){parte=pedidas[0];fs.mkdirSync(SAL,{recursive:true});const t0=Date.now();try{await PARTES[parte]()}catch(e){if(!(e instanceof Corte))nota(false,'La prueba se ha roto: '+parte,e.message.split('\n')[0])}
 console.log(parte,Math.round((Date.now()-t0)/1000)+' s');fs.writeFileSync(path.join(SAL,parte+'.json'),JSON.stringify(R));process.exit(R.some(x=>x.ok===false)?1:0)}
else{ // varias partes a la vez, sin ahogar el ordenador: la cámara necesita ir fluida
 const junta=process.argv.includes('--junta'); // con --junta no prueba nada: reúne lo que ya hay en --salida (en GitHub cada parte va en un equipo)
 const Q=pedidas.length?pedidas:Object.keys(PARTES),T=[];fs.mkdirSync(SAL,{recursive:true});if(!junta)for(const f of fs.readdirSync(SAL).filter(f=>/\.(json|jpg|md)$/.test(f)))fs.unlinkSync(path.join(SAL,f));
 const uno=async()=>{while(Q.length){const p=Q.shift();if(!junta)await new Promise(ok=>{let s='';const h=spawn(process.execPath,[process.argv[1],...process.argv.slice(2).filter(a=>!a.startsWith('--partes')),'--una','--partes='+p],{env:process.env});h.stdout.on('data',d=>s+=d);h.stderr.on('data',d=>s+=d);h.on('close',()=>{console.log(`\n== ${p}\n${s.trim()}`);ok()})});try{T.push(...JSON.parse(fs.readFileSync(path.join(SAL,p+'.json'))))}catch(e){T.push({parte:p,ok:false,que:'La parte no ha terminado',detalle:''})}}};
 await Promise.all(Array.from({length:+arg('a-la-vez',Math.max(1,Math.min(3,os.cpus().length-1)))},uno));
 const mal=T.filter(x=>x.ok===false),ojo=T.filter(x=>x.ok===null),bien=T.filter(x=>x.ok===true);const l=x=>`- ${x.que}${x.detalle?`: ${x.detalle}`:''}${x.foto?` (foto: ${path.basename(x.foto)})`:''}`;
 fs.writeFileSync(path.join(SAL,'informe.md'),`# Antonio ha probado el comunicador\n\n${bien.length} cosas bien, ${mal.length} fallos y ${ojo.length} avisos.\n\n## Fallos\n${mal.map(l).join('\n')||'Ninguno.'}\n\n## Para mirar\n${ojo.map(l).join('\n')||'Nada.'}\n\n## Bien\n${bien.map(x=>'- '+x.que).join('\n')}\n`);
 // la lista de funciones: una línea por cada cosa que se ha pedido
 if(!pedidas.length||pedidas.some(p=>p.startsWith('lista'))){const est=f=>{if(f.fuera)return ['—',f.fuera];const N=f.en?f.en.map(e=>{const i=e.indexOf(':'),L=T.filter(x=>x.parte===e.slice(0,i)&&x.que.includes(e.slice(i+1)));return L.length?L:[{ok:'no',que:e}]}).flat():T.filter(x=>x.que.startsWith(`[${f.id}]`));
   const m=N.find(x=>x.ok===false);if(m)return ['❌ Falla',m.detalle||m.que];if(!N.length||N.some(x=>x.ok==='no'))return ['Sin comprobar',''];const o=N.find(x=>x.ok===null);return o?['⚠ A medias',o.detalle]:['✅ Funciona','']};
  let md='# Lista de funciones\n',cuenta={};for(const g of [...new Set(FUNCIONES.map(f=>f.g))]){md+=`\n## ${g}\n\n| Qué | Desde | Dónde | Estado |\n|---|---|---|---|\n`;for(const f of FUNCIONES.filter(f=>f.g===g)){const [e,d]=est(f);cuenta[e]=(cuenta[e]||0)+1;md+=`| ${f.que} | ${f.f} | ${f.donde} | ${e}${d?': '+String(d).replace(/[|\n]/g,' ').slice(0,220):''} |\n`}}
  fs.writeFileSync(path.join(SAL,'funciones.md'),md);console.log('\nLista de funciones: '+Object.entries(cuenta).map(([k,v])=>`${v} ${k}`).join(' · '))}
 console.log(`\nBien ${bien.length} · Fallos ${mal.length} · Para mirar ${ojo.length}\nInforme: ${path.join(SAL,'informe.md')}`);process.exit(mal.length?1:0)}
