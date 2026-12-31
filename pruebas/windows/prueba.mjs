import {createRequire} from 'module';import {spawn,spawnSync} from 'child_process';import fs from 'fs';import http from 'http';import path from 'path';import {abre,video} from './ojos.mjs';
const {chromium}=createRequire(import.meta.url)('playwright');
const R=process.cwd(),D='C:\\falso\\',SH=path.join(R,'capturas');fs.mkdirSync(SH,{recursive:true});
const wait=ms=>new Promise(r=>setTimeout(r,ms));let bien=0,mal=0;
const ck=(n,c,x)=>{c?bien++:mal++;console.log((c?'ok    ':'FALLO ')+n+(c?'':' -> '+JSON.stringify(x)))};
const ps=s=>{const r=spawnSync('powershell',['-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',Buffer.from("$ProgressPreference='SilentlyContinue';[Console]::OutputEncoding=[Text.Encoding]::UTF8;"+s,'utf16le').toString('base64')],{encoding:'utf8',timeout:40000});return ((r.stdout||'')+(r.stderr?' ERR '+r.stderr.slice(0,400):'')).trim()};
const pantalla=n=>ps(`Add-Type -Name Q -Namespace Q -MemberDefinition '[DllImport("shcore.dll")]public static extern int SetProcessDpiAwareness(int v);';[void][Q.Q]::SetProcessDpiAwareness(2);Add-Type -AssemblyName System.Windows.Forms,System.Drawing;$b=[Windows.Forms.Screen]::PrimaryScreen.Bounds;$i=New-Object Drawing.Bitmap $b.Width,$b.Height;[Drawing.Graphics]::FromImage($i).CopyFromScreen(0,0,0,0,$i.Size);$i.Save('${path.join(SH,n+'.jpg')}',[Drawing.Imaging.ImageFormat]::Jpeg);$k=[Math]::Min(1,900/$b.Width);$j=New-Object Drawing.Bitmap $i,([int]($b.Width*$k)),([int]($b.Height*$k));$ms=New-Object IO.MemoryStream;$j.Save($ms,[Drawing.Imaging.ImageFormat]::Jpeg);[IO.File]::WriteAllText('${path.join(SH,n+'.b64')}',[Convert]::ToBase64String($ms.ToArray()))`);
const U=`Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class U{[DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,StringBuilder s,int n);[DllImport("user32.dll")]public static extern bool SetCursorPos(int x,int y);[DllImport("user32.dll")]public static extern bool ShowWindow(IntPtr h,int c);[DllImport("user32.dll")]public static extern void mouse_event(uint f,int x,int y,uint d,UIntPtr e);}';`;
const delante=()=>ps(U+`$s=New-Object Text.StringBuilder 300;[void][U]::GetWindowText([U]::GetForegroundWindow(),$s,300);$s.ToString()`);
const pedir=(ruta)=>new Promise(r=>{http.get('http://localhost:47813'+ruta,{headers:{Origin:'https://jaimesadd.github.io'}},s=>{let b='';s.setEncoding('utf8');s.on('data',d=>b+=d);s.on('end',()=>{try{r(JSON.parse(b))}catch(e){r(null)}})}).on('error',()=>r(null))});
const enviados=()=>{try{return fs.readFileSync(D+'enviados.txt','utf8').trim().split('\n').filter(Boolean)}catch(e){return []}};
const modo=m=>{modo.ahora=m;fs.writeFileSync(D+'modo.txt',m)};
const aviso=(t,x)=>ps(`[void][Windows.UI.Notifications.ToastNotificationManager,Windows.UI.Notifications,ContentType=WindowsRuntime];[void][Windows.Data.Xml.Dom.XmlDocument,Windows.Data.Xml.Dom.XmlDocument,ContentType=WindowsRuntime];$d=New-Object Windows.Data.Xml.Dom.XmlDocument;$d.LoadXml('<toast><visual><binding template="ToastGeneric"><text>${t}</text><text>${x}</text></binding></visual></toast>');[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('WhatsAppFalso').Show([Windows.UI.Notifications.ToastNotification]::new($d))`);
const reg=()=>{try{return fs.readFileSync(process.env.LOCALAPPDATA+'\\AyudanteComunicador\\registro.txt','utf8')}catch(e){return '(sin registro)'}};
// un YouTube imitado: video con sonido que se puede poner a pantalla completa
const YT=`<!doctype html><title>YouTube</title><body style="background:#222;color:#fff"><h1>YouTube imitado</h1><button id=fs style="font-size:40px">Pantalla completa</button><video id=v loop controls style="width:80%"></video><script>
const n=8000*30,b=new DataView(new ArrayBuffer(44+n)),w=(o,t)=>[...t].forEach((c,i)=>b.setUint8(o+i,c.charCodeAt(0)));w(0,'RIFF');b.setUint32(4,36+n,1);w(8,'WAVEfmt ');b.setUint32(16,16,1);b.setUint16(20,1,1);b.setUint16(22,1,1);b.setUint32(24,8000,1);b.setUint32(28,8000,1);b.setUint16(32,1,1);b.setUint16(34,8,1);w(36,'data');b.setUint32(40,n,1);for(let i=0;i<n;i++)b.setUint8(44+i,128+60*Math.sin(i/3));
v.src=URL.createObjectURL(new Blob([b],{type:'audio/wav'}));v.play();fs.onclick=()=>v.requestFullscreen()</`+`script>`;
// el boton Volver: donde esta (o null) y pulsarlo con el raton, como hace el lector de ojos
const boton=()=>{const t=ps(U+`Add-Type 'using System;using System.Runtime.InteropServices;public class B{public struct R{public int l,t,r,b;}[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern IntPtr FindWindow(string c,string n);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]public static extern bool GetWindowRect(IntPtr h,out R r);}';Add-Type -AssemblyName System.Windows.Forms;$h=[B]::FindWindow([NullString]::Value,'Volver');if($h -ne [IntPtr]::Zero -and [B]::IsWindowVisible($h)){$r=New-Object B+R;[void][B]::GetWindowRect($h,[ref]$r);$z=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea;"$($r.l),$($r.t),$($r.r),$($r.b),$($z.Width),$($z.Height)"}`);const m=t.match(/^(-?\d+),(-?\d+),(-?\d+),(-?\d+),(\d+),(\d+)$/);return m?{x:(+m[1]+ +m[3])/2|0,y:(+m[2]+ +m[4])/2|0,an:m[3]-m[1],al:m[4]-m[2],W:+m[5],H:+m[6]}:null};
const pulsa=(b,veces=1)=>ps(U+`[void][U]::SetCursorPos(${b.x},${b.y});Start-Sleep -m 300;1..${veces}|%{[U]::mouse_event(2,0,0,0,[UIntPtr]::Zero);[U]::mouse_event(4,0,0,0,[UIntPtr]::Zero);Start-Sleep -m 350}`);
// si se paran los dos hay que repetir, porque uno puede revivir al otro entre medias
const para=(...m)=>ps(`1..${m.length}|%{foreach($x in ${m.map(x=>`'${x}'`)}){Get-CimInstance Win32_Process -Filter "Name='powershell.exe'"|?{$_.CommandLine -like "*-File*Modo $x*"}|%{Stop-Process -Id $_.ProcessId -Force}};Start-Sleep -m 300}`);
const cuantos=m=>+ps(`@(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'"|?{$_.CommandLine -like '*-File*Modo ${m}*'}).Count`);
// de que programa es lo que se ve en el centro de la pantalla (el activo puede estar minimizado)
const centro=()=>ps(`Add-Type 'using System;using System.Runtime.InteropServices;public class C{public struct P{public int x,y;}[DllImport("user32.dll")]public static extern IntPtr WindowFromPoint(P p);[DllImport("user32.dll")]public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);}';Add-Type -AssemblyName System.Windows.Forms;$z=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea;$p=New-Object C+P;$p.x=$z.Width/2;$p.y=$z.Height/2;$n=0;[void][C]::GetWindowThreadProcessId([C]::WindowFromPoint($p),[ref]$n);(Get-Process -Id $n).ProcessName`);
const minimiza=()=>ps(U+'Get-Process msedge|?{$_.MainWindowHandle -ne 0}|%{[void][U]::ShowWindow($_.MainWindowHandle,6)};[void][U]::ShowWindow([U]::GetForegroundWindow(),6)');
// abre el Bloc de notas y lo deja delante (minimizar lo anterior le da el sitio)
const bloc=async()=>{ps('Start-Process notepad;Start-Sleep 2');if(/Comunicador/.test(delante()))minimiza();ps("(New-Object -ComObject WScript.Shell).AppActivate('Notepad')");await wait(500)};
// la instalacion deja abierta la Configuracion de Windows: se quita, y si algo sigue delante se vuelve con el propio boton
const alFrente=async pg=>{ps('Get-Process SystemSettings -ErrorAction SilentlyContinue|Stop-Process -Force');await pg.bringToFront();await wait(4000);if(!/Comunicador/.test(delante())){const b=await espera(boton);await wait(1000);if(b)pulsa(b);await wait(3000)}};
const espera=async(f,s=12)=>{for(let i=0;i<s*2;i++){const x=await f();if(x)return x;await wait(500)}return null};
try{
 // 1. instalar como lo haria JAIME: doble clic
 spawn('cmd',['/c','start','','/min',path.join(R,'ayudante','instalar-ayudante-whatsapp.cmd')],{detached:true,stdio:'ignore'}).unref();
 let e=null;for(let i=0;i<60&&!(e&&e.avisos!=='iniciando');i++){await wait(1000);e=await pedir('/mensajes')}
 ck('instala y arranca',!!e,reg());console.log('estado',JSON.stringify(e));await wait(4000);pantalla('01-instalado');
 console.log('ventanas:',ps("Get-Process|?{$_.MainWindowTitle}|%{$_.ProcessName+' = '+$_.MainWindowTitle}"));
 ps("(New-Object -ComObject WScript.Shell).AppActivate('Ayudante de WhatsApp');Start-Sleep 1;(New-Object -ComObject WScript.Shell).SendKeys('{ENTER}')");
 ck('arranca con Windows',fs.existsSync(process.env.APPDATA+'\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\Ayudante WhatsApp comunicador.lnk'),'');
 if(['7','8','9','10'].includes(process.env.PARTE)){
 // 9. volver con los ojos, por la cámara y sin tocar nada
 ps("Get-Process WhatsApp,SystemSettings -ErrorAction SilentlyContinue|Stop-Process -Force");
 const exe=['C:\\Program Files (x86)','C:\\Program Files'].map(x=>x+'\\Microsoft\\Edge\\Application\\msedge.exe').find(x=>fs.existsSync(x));
 const datos={calma:1,calma2:1,waHelper:true,waV2:1,scan:true,gest:'blink',tel:{Aida:'600111222'}};let puerto=9333;
 const st=()=>[document.visibilityState,(document.querySelector('main h1')||{}).textContent||'',document.querySelector('#call').className,document.querySelector('#camst').textContent,document.querySelector('#blinkcam').readyState];
 const nav=async(L,app)=>{const n=await abre({exe,R,perfil:path.join(process.env.TEMP,'ojos'+puerto),puerto:puerto++,camara:video(R,D+'cara'+puerto+'.mjpeg',L),web:'https://jaimesadd.github.io/comunicadorantonio/',datos,app,args:app?[]:['--autoplay-policy=no-user-gesture-required']}); // el sonido se comprueba como aplicación; aquí hace falta que el vídeo de prueba arranque solo
  const l=await espera(async()=>/Ojos|Abre|Contando/.test((await n.ev(st))[3]),60);ck('la camara ve los ojos',!!l,await n.ev(st));console.log('dentro',JSON.stringify(await n.ev(st)));await wait(3000);return n};
 const matar=()=>ps("Get-Process msedge,notepad,WhatsApp -ErrorAction SilentlyContinue|Stop-Process -Force");
 const seVe=()=>centro()==='msedge'&&/Comunicador/.test(delante()); // activo no basta: puede estar minimizado
 const veces=x=>reg().split(x).length-1;
 const vuelve=async(n,nombre,max=60)=>{const a=veces('Volver con los ojos'),t0=Date.now();const v=await espera(seVe,max);ck(nombre+': vuelve cerrando los ojos',!!v&&veces('Volver con los ojos')>a,[delante(),reg().slice(-400),await n.ev(st)]);console.log('       a los',Math.round((Date.now()-t0)/1000),'s');await wait(2500);ck(nombre+': en Inicio y visible',await n.ev(()=>!!document.querySelector('.homeg')&&document.visibilityState==='visible'),await n.ev(st))};
 if(process.env.PARTE==='7'){
  let n=await nav([[0,3],[1,1]]);ck('el ayudante sabe que elige con los ojos',/ojos/.test(fs.readFileSync(process.env.LOCALAPPDATA+'\\AyudanteComunicador\\camara.txt','utf8')),'');
  await bloc();ck('sale tambien el boton',!!await espera(boton),delante());pantalla('13-boton-con-ojos');await wait(2000);const a=await n.ev(st);await wait(20000);const b=await n.ev(st);ck('parpadeos de 1 segundo: ni vuelve ni elige',!seVe()&&a.slice(1,3).join()===b.slice(1,3).join(),[delante(),a,b]);
  n.cierra();matar();await wait(3000);
  // como aplicación instalada, que es como se usa. En una pestaña que empieza en blanco el teclado está en la barra de direcciones
  n=await nav([[0,14],[1,4.5]],true);const son=()=>n.ev(()=>[navigator.userActivation.hasBeenActive,new AudioContext().state]);ck('tiene sonido sin tocar nada',!!await espera(async()=>(await son()).join()==='true,running',15),[await son(),delante(),centro()]);
  await bloc();console.log('con el Bloc de notas',JSON.stringify(await n.ev(st)));await vuelve(n,'otro programa');ck('y el boton se quita',!boton(),'');
  minimiza();await wait(1500);console.log('minimizado',JSON.stringify(await n.ev(st)));await vuelve(n,'minimizado');
  ck('sin errores JS (ojos)',!n.errores.length,n.errores);
 }else if(process.env.PARTE==='9'){
  // 11. el ayudante falla con otro programa delante. Antonio solo cierra los ojos cada poco, y nadie le ayuda
  const n=await nav([[0,14],[1,4.5]],true);const tarda=async(nombre,max)=>{const t0=Date.now(),v=await espera(seVe,max),s=Math.round((Date.now()-t0)/1000);ck(nombre+`: vuelve él solo en menos de ${max} s`,!!v,[delante(),reg().slice(-500)]);console.log('       a los',s,'s');if(!v)pantalla('15-atrapado-'+Date.now()%1e6);return v};
  await bloc();para('Servidor');await tarda('se cierra el ayudante',90);
  await wait(4000);await bloc();para('Guardian','Servidor');console.log('quedan',cuantos('Guardian'),cuantos('Servidor'),cuantos('Reserva'));await tarda('se cierran el ayudante y el guardián',120);
  await wait(4000);await bloc();para('Reserva','Guardian','Servidor');console.log('quedan',cuantos('Guardian'),cuantos('Servidor'),cuantos('Reserva'));await tarda('se cierra todo',170);
  await wait(4000);await bloc();ps(`Add-Type 'using System;using System.Runtime.InteropServices;public class N{[DllImport("ntdll.dll")]public static extern int NtSuspendProcess(IntPtr h);}';Get-CimInstance Win32_Process -Filter "Name='powershell.exe'"|?{$_.CommandLine -like '*-File*Modo Servidor*'}|%{[N]::NtSuspendProcess((Get-Process -Id $_.ProcessId).Handle)}`);await tarda('el ayudante se queda colgado',150);
  ck('al final hay uno de cada',!!await espera(()=>cuantos('Guardian')===1&&cuantos('Servidor')===1&&cuantos('Reserva')===1,90),[cuantos('Guardian'),cuantos('Servidor'),cuantos('Reserva')]);
  ck('sin errores JS (fallos)',!n.errores.length,n.errores);
 }else if(process.env.PARTE==='10'){
  // 12. ayudante parado con el comunicador delante: elegir con los ojos no es un toque, y el navegador puede preguntar o no hacer nada
  const n=await nav([[0,3]],true);para('Reserva','Guardian','Servidor');const f=()=>n.ev(()=>[document.querySelector('#waBar').className,document.querySelector('#watxt').textContent,[...document.querySelectorAll('#wabtns button')].map(b=>b.textContent).join('|')]);
  const x=await espera(async()=>{const t=await f();return /parad/.test(t[1])&&t},30);ck('avisa de que está parado',!!x,await f());console.log('franja',JSON.stringify(x));pantalla('16-franja-parado');
  ck('no ofrece un botón que él no puede usar',!/Arrancar/.test((x||[])[2]||''),x);
  await n.ev(()=>{const b=document.querySelector('[data-act=waarranca]');if(b)b.click()});await wait(4000);pantalla('17-tras-elegir');console.log('ventanas:',ps("Get-Process|?{$_.MainWindowTitle}|%{$_.ProcessName+' = '+$_.MainWindowTitle}"),'| delante',delante());
  ck('arranca sin que nadie toque nada',!!await espera(()=>pedir('/mensajes'),100),[cuantos('Guardian'),cuantos('Servidor')]);
  ck('la franja se quita sola',!!await espera(async()=>!/parad/.test((await f())[1]),20),await f());pantalla('18-despues');
  // un mensaje pedido con el ayudante parado: sale una sola vez, sin preguntas del navegador
  para('Reserva','Guardian','Servidor');const a=enviados().length;await n.ev(()=>{waEnviar('Aida','34600111222','Te quiero')});await wait(5000);pantalla('19-enviar-parado');
  ck('un mensaje pedido con el ayudante parado sale una vez',!!await espera(async()=>/✓ Enviado/.test((await f())[1]),160)&&enviados().length-a===1,[await f(),enviados().length-a]);
  await wait(1500);ck('y sigue en el comunicador',seVe(),delante());ck('sin errores JS (parado)',!n.errores.length,n.errores);
  // en la tablet se instala sin ser administrador: la reserva se tiene que poder poner igual
  fs.writeFileSync(D+'normal.ps1',"$env:AYUDANTE_PRUEBA='1';. (Join-Path $env:LOCALAPPDATA 'AyudanteComunicador\\ayudante.ps1');$TAREA='Prueba sin administrador';$a=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators');$r=Poner-Reserva;Set-Content C:\\falso\\normal.txt \"admin=$a reserva=$r\"");
  ps(`runas /trustlevel:0x20000 "powershell -NoProfile -ExecutionPolicy Bypass -File ${D}normal.ps1"`);const no=await espera(()=>{try{return fs.readFileSync(D+'normal.txt','utf8').trim()}catch(e){return ''}},40);ck('la reserva se pone sin ser administrador',no==='admin=False reserva=True',[no,reg().slice(-300)]);
 }else{
  const n=await nav([[0,14],[1,4.5]]);
  fs.writeFileSync(D+'yt.html',YT);await n.otra('file:///C:/falso/yt.html');const pv=veces('video en pausa');await wait(1500);console.log('en YouTube',JSON.stringify(await n.ev(st)),delante());pantalla('14-youtube-ojos');await vuelve(n,'YouTube');ck('YouTube: queda en pausa',veces('video en pausa')>pv,reg().slice(-300));
  // por «Ver chat», como lo abre Antonio
  await n.ev(()=>fetch('http://localhost:47813/chat',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id:'prueba-chat',phone:'34600111222',text:''})}).then(r=>r.status));ck('ver chat: WhatsApp delante',!!await espera(()=>/WhatsApp/.test(delante()),20),delante());console.log('en WhatsApp',delante(),JSON.stringify(await n.ev(st)));await vuelve(n,'WhatsApp');
  ck('sin errores JS (ojos)',!n.errores.length,n.errores);
  // la camara deja de funcionar estando fuera
  await n.ev(()=>{navigator.mediaDevices.getUserMedia=()=>Promise.reject(new Error('ocupada'));document.querySelector('#blinkcam').srcObject.getVideoTracks()[0].stop()});await bloc();let t0=Date.now();await wait(30000);ck('sin camara: no vuelve enseguida',!seVe(),[delante(),centro()]);
  ck('sin camara: vuelve solo',!!await espera(seVe,70)&&/Vuelve solo: la camara no funciona/.test(reg()),[delante(),reg().slice(-300)]);console.log('       a los',Math.round((Date.now()-t0)/1000),'s');
  // se cierra el navegador entero y nadie toca nada
  await wait(2500);matar();t0=Date.now();ck('navegador cerrado: lo abre solo',!!await espera(seVe,110),[delante(),reg().slice(-300)]);console.log('       a los',Math.round((Date.now()-t0)/1000),'s');
 }
 matar();
 }else{
 // 2. comunicador en Edge de verdad
 const cx=await chromium.launchPersistentContext(path.join(process.env.TEMP,'edge'),{channel:'msedge',headless:false,viewport:null,args:['--start-maximized','--autoplay-policy=no-user-gesture-required']});
 await cx.route(/^https:/,r=>{const u=new URL(r.request().url());if(u.host==='www.youtube.com')return r.fulfill({body:YT,contentType:'text/html; charset=utf-8'});if(u.host!=='jaimesadd.github.io')return r.abort();let p=path.join(R,decodeURIComponent(u.pathname).replace('/comunicadorantonio',''));if(u.pathname.endsWith('/'))p=path.join(p,'index.html');if(!fs.existsSync(p))return r.fulfill({status:404});r.fulfill({body:fs.readFileSync(p),contentType:p.endsWith('.html')?'text/html':p.endsWith('.js')?'text/javascript':'application/octet-stream'})});
 const pg=cx.pages()[0]||await cx.newPage();const errs=[];pg.on('pageerror',x=>errs.push(x.message));
 await pg.addInitScript(()=>{if(!localStorage.getItem('antonio.comunicador.v1'))localStorage.setItem('antonio.comunicador.v1',JSON.stringify({calma:1,calma2:1,waHelper:true,gaze:true,tel:{Aida:'600111222',Tonino:'600333444'}}))});
 await pg.goto('https://jaimesadd.github.io/comunicadorantonio/');await wait(5000);pantalla('02-permiso-navegador');
 try{await cx.grantPermissions(['local-network-access'],{origin:'https://jaimesadd.github.io'})}catch(x){console.log('permiso',x.message.split('\n')[0])}
 await pg.reload();await wait(4000);
 const txt=q=>pg.$eval(q,x=>x.innerText).catch(()=>'');
 const clic=async q=>{await wait(1300);await pg.click(q,{timeout:5000})};
 const final=async()=>{for(let i=0;i<120;i++){await wait(500);const t=await txt('#waBar');if(/✓ Enviado|⚠/.test(t))return t}return 'sin respuesta: '+await txt('#waBar')};
 const manda=async(p='Aida')=>{await pg.evaluate(()=>window.scrollTo(0,0));await clic('.bar .home');await clic('main [data-v=emo]');await clic('[data-act=say][data-t="Te quiero"]');await clic('[data-act=sendpick]');await clic('[data-act=sendto][data-v='+p+']');await clic('[data-act=cfyes]');const t0=Date.now();const t=await final();console.log('      ',Math.round((Date.now()-t0)/100)/10+' s',t.replace(/\n/g,' '));return t};
 if(process.env.PARTE==='1'){
 // 3. envios
 for(const [m,rx,n] of [['normal',/✓ Enviado/,1],['sinboton',/✓ Enviado/,1],['segunda',/✓ Enviado/,1],['lento',/✓ Enviado/,1],['numero',/no tiene WhatsApp/,0],['borrador',/✓ Enviado/,1],['atascado',/no lo ha enviado/,0]]){
  modo(m);const a=enviados().length,t=await manda();if(m==='normal')pantalla('03-enviado');
  ck('envio '+m,rx.test(t)&&enviados().length-a===n,[t,enviados().length-a]);const d=delante();ck('  vuelve al comunicador ('+m+')',/Comunicador/.test(d),d);
  const x=await pg.$('[data-act=waok]');if(x)await clic('[data-act=waok]');else await wait(5000)}
 modo('normal');{const a=enviados().length,t=await manda('Tonino'),n=enviados().slice(a);ck('mismo texto a otra persona tras un fallo',/✓ Enviado a Tonino/.test(t)&&n.join()==='34600333444|Te quiero',[t,n])}
 ck('texto exacto',enviados()[0]==='34600111222|Te quiero',enviados());modo('normal');
 }else if(process.env.PARTE==='11'){
 // 13. como falló en la tablet (29-dic): el texto se ve escrito, pero el ayudante no puede leerlo o el botón no le hace caso
 const libre=async()=>{const x=await pg.$('[data-act=waok]');if(x)await clic('[data-act=waok]');else await wait(5000)};
 for(const m of ['medias','raton','ciega','sinfoco','flecha','raton','nombre']){modo(m);const a=enviados().length,p=manda();const b=await espera(boton,12);ck(m+': «Volver» sale mientras envía',!!b,delante());if(m==='ciega')pantalla('20-enviando');const t=await p,n=enviados().slice(a);
  ck('envio '+m+': sale una vez y a quien es',/✓ Enviado/.test(t)&&n.join()==='34600111222|Te quiero',[t,n]);await wait(1500);ck('  vuelve al comunicador ('+m+')',/Comunicador/.test(delante())&&!boton(),delante());await libre()}
 // no se envía a otra persona aunque el mismo texto siga en el chat anterior
 modo('ciega');for(const q of ['Aida','Tonino','Aida']){const a=enviados().length,t0=Date.now(),t=await manda(q),s=(Date.now()-t0)/1000,n=enviados().slice(a);ck('ciega, seguidos: '+q,/✓ Enviado/.test(t)&&n.join()===(q==='Aida'?'34600111222':'34600333444')+'|Te quiero',[t,n,s]);await libre()}
 modo('ciega');{const a=enviados().length,t=await manda('Tonino'),n=enviados().slice(a);ck('ciega: mismo texto a otra persona',/✓ Enviado a Tonino/.test(t)&&n.join()==='34600333444|Te quiero',[t,n]);await libre()}
 modo('nocarga');{const a=enviados().length,t=await manda();ck('si el chat no carga, no envía y lo dice',/⚠/.test(t)&&enviados().length===a,[t,enviados().slice(a)]);await libre()}
 // Volver antes de que salga: no se envía
 for(const como of ['boton','ojos']){modo('lento');const a=enviados().length,p=manda();const b=await espera(boton,20);await wait(1200);if(como==='boton'){if(b)pulsa(b)}else await pg.evaluate(()=>fetch('http://localhost:47813/volver',{method:'POST',headers:{'content-type':'application/json'},body:'{}'}));
  const t=await p;ck('Volver cancela el envío ('+como+')',/antes de que saliera/.test(t),t);await wait(9000);ck('  y no sale después ('+como+')',enviados().length===a&&/Comunicador/.test(delante()),[enviados().slice(a),delante()]);await libre()}
 modo('normal');{const a=enviados().length,t=await manda('Tonino');ck('después, a otra persona, sale bien',/✓ Enviado/.test(t)&&enviados().slice(a).join()==='34600333444|Te quiero',[t,enviados().slice(a)])}
 console.log('teclado:',ps(`$env:AYUDANTE_PRUEBA='1';. (Join-Path $env:LOCALAPPDATA 'AyudanteComunicador\\ayudante.ps1');Cargar-Windows;try{[Ayu.Teclado]::SeVe()}catch{$_.Exception.Message}`));
 }else if(process.env.PARTE==='2'){
 // 4. ver chat y volver
 await clic('.bar .home');await clic('main [data-v=per]');await clic('[data-act=say][data-t=Aida]');await clic('[data-act=wachat]');await wait(5000);pantalla('04-ver-chat');ck('ver chat delante',/WhatsApp/.test(delante()),delante());
 ps(U+`Add-Type -AssemblyName System.Windows.Forms;$z=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea;[void][U]::SetCursorPos([int]($z.Right-$z.Width*0.15),[int]($z.Top+60+$z.Height*0.09));Start-Sleep -m 300;[U]::mouse_event(2,0,0,0,[UIntPtr]::Zero);[U]::mouse_event(4,0,0,0,[UIntPtr]::Zero)`);await wait(2500);
 ck('boton volver',/Comunicador/.test(delante()),delante());
 // 5. recibir
 await clic('.bar .home');for(const k of ['','\\NonPackaged'])ps(`$k='HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\userNotificationListener${k}';New-Item $k -Force|Out-Null;Set-ItemProperty $k Value Allow`);await wait(23000);console.log('permiso ahora:',(await pedir('/mensajes')).avisos);
 console.log('aviso:',aviso('Aida','Hola tio, ¿como estas?'));await wait(5000);e=await pedir('/mensajes');console.log('mensajes',JSON.stringify(e));pantalla('05-mensaje');
 ck('llega el mensaje',/Hola tio/.test(await txt('#wam')),e&&e.avisos);
 if(/Hola tio/.test(await txt('#wam'))){const a=enviados().length;await clic('[data-act=waresp][data-v="Luego te digo"]');await wait(4500);const t=await final();ck('responde',/✓/.test(t)&&enviados().length-a===1,[t,enviados()])}
 // 6. enlace con el ayudante parado: lo arranca y no duplica
 para('Reserva','Guardian','Servidor');await wait(1500);ck('parado',!(await pedir('/mensajes')),'');
 const a=enviados().length;ps("Start-Process 'antonio-wa://send/?phone=34600111222&text=S%C3%AD%2C%20%26%20gracias&id=prueba-enlace'");let q=null;for(let i=0;i<60;i++){await wait(1000);q=await pedir('/trabajo?id=prueba-enlace');if(q&&['enviado','fallo','duda'].includes(q.estado))break}
 ck('el enlace arranca el ayudante y envia',q&&q.estado==='enviado'&&enviados().length-a===1&&enviados().pop()==='34600111222|Sí, & gracias',[q,enviados().slice(-1)]);
 }else if(['5','6','12','13'].includes(process.env.PARTE)){
 // 10. llamadas
 const lls=()=>{try{return fs.readFileSync(D+'llamadas.txt','utf8').trim().split('\n').filter(Boolean)}catch(e){return []}};
 const est=async()=>((await pedir('/mensajes'))||{}).llamada||{};const est_=async x=>espera(async()=>(await est()).estado===x,15);
 const com=()=>/Comunicador/.test(delante());const entra=q=>fs.writeFileSync(D+'entra.txt',q);
 const pide=async(p='Aida',v='voz')=>{await pg.evaluate(()=>window.scrollTo(0,0));await clic('.bar .home');await clic('main [data-v=per]');await clic(`[data-act=say][data-t=${p}]`);await clic('[data-act=llpide]');await clic('[data-act=ll'+v+']')};
 const cuelga=async()=>{await clic('[data-act=llcolgar]');await clic('[data-act=cfyes]')};
 const libre=async()=>{await est_('nada');const x=await pg.$('[data-act=llok]');if(x)await clic('[data-act=llok]');await wait(2500)};
 if(process.env.PARTE==='5')for(const m of ['normal','menu','titulo','encogida']){modo(m);const a=lls().length;await pide();const e1=await espera(async()=>['llamando','en_curso'].includes((await est()).estado),50);
  ck(m+': llama a su numero, una vez, con voz',!!e1&&lls().slice(a).join()==='llama|34600111222|voz',[lls().slice(a),await txt('#lltxt')]);
  ck(m+': vuelve solo al comunicador',!!await espera(com,10),delante());await wait(5000);ck(m+': y se queda en el comunicador',com(),delante());ck(m+': no queda el boton Volver puesto',!boton(),boton());
  ck(m+': la llamada sigue en curso',(await est()).estado==='en_curso',await est());ck(m+': lo dice en la franja',!!await espera(async()=>/En llamada/.test(await txt('#lltxt')),5),await txt('#lltxt'));if(m==='normal'||m==='encogida')pantalla('10-llamada-'+m);
  if(m==='normal'){await clic('main [data-v=per]').catch(()=>{});await clic('.bar .home');await clic('main [data-v=emo]');await clic('[data-act=say][data-t="Te quiero"]');ck('dice una frase en la llamada',/Te quiero/.test(await txt('#msg')),'');
   await clic('[data-act=llver]');ck('ver la llamada',!!await espera(()=>/Llamada de voz/.test(delante()),8),delante());let b=await espera(boton,8);ck('con el boton Volver encima',!!b,'');pantalla('11-ver-llamada');await wait(1200);if(b)pulsa(b,3);ck('Volver, con triple pulsacion',!!await espera(com,6),delante());ck('sin colgar',(await est()).estado==='en_curso',lls().slice(a));
   const q=enviados().length,t=await manda();ck('manda un WhatsApp sin cortar la llamada',/Enviado/.test(t)&&enviados().length===q+1&&(await est()).estado==='en_curso'&&com(),[t,await est(),delante()])}
  await cuelga();ck(m+': cuelga',!!await est_('nada')&&lls().slice(a).pop()==='fin',lls().slice(a));await wait(1500);ck(m+': sigue en el comunicador',com(),delante());await libre()}
 // videollamada: la mira hasta que cuelgan, y vuelve solo
 if(process.env.PARTE==='5')for(const m of ['normal','menu']){modo(m);const a=lls().length,v=()=>/Videollamada/.test(delante());await pide('Aida','video');await est_('en_curso');
  ck(m+': videollamada a su numero, una vez',lls().slice(a).join()==='llama|34600111222|video',[lls().slice(a),await txt('#lltxt')]);ck(m+': se queda viendola',!!await espera(v,8),delante());
  await wait(m==='normal'?130000:6000);ck(m+': sigue viendola',v()&&(await est()).estado==='en_curso',[delante(),await est()]);ck(m+': con el boton Volver encima',!!boton(),'');pantalla('13-video-'+m);
  if(m==='menu'){const b=boton();if(b)pulsa(b);ck(m+': puede volver sin colgar',!!await espera(com,6)&&(await est()).estado==='en_curso',delante());await wait(2500);await clic('[data-act=llver]');ck(m+': y verla otra vez',!!await espera(v,8),delante());await wait(3500)}
  entra('fin');ck(m+': cuando cuelgan, vuelve solo',!!await espera(com,12),delante());await wait(3000);ck(m+': y se queda en el comunicador, sin boton',com()&&!boton(),[delante(),boton()]);await libre()}
 if(['12','13'].includes(process.env.PARTE)){ // la 13 es la 12 con la pantalla ampliada, como la de la tablet
  // WhatsApp que no deja leer nada: el boton de llamar se encuentra mirando la pantalla
  const toc=()=>{try{return fs.readFileSync(D+'tocado.txt','utf8')}catch(e){return ''}},v=()=>/Videollamada|^Aida$/.test(delante().trim())||(modo.ahora==='cabdentro'&&/WhatsApp/.test(delante()));
  for(const [m,q] of [['cabmenu','video'],['cabdos','video'],['cabmenu','voz'],['cabmuda','video'],['cabflota','video'],['cabdentro','video'],['engana','video']]){modo(m);const a=lls().length,n=m+' '+q;const ic=()=>(reg().match(/iconos, se prueba/g)||[]).length,i0=ic();await pide('Aida',q);if(m!=='engana'&&await espera(()=>ic()>i0,40))pantalla('15-busca-'+m+'-'+q);await espera(async()=>lls().length>a,60);
   ck(n+': llama a su numero, una vez',lls().slice(a).join()==='llama|34600111222|'+q,[lls().slice(a),await txt('#lltxt'),toc()]);ck(n+': la llamada se ve',!!await espera(async()=>['en_curso','llamando'].includes((await est()).estado),12),await est());
   ck(n+': '+(q==='video'?'se queda viendola':'vuelve al comunicador'),!!await espera(q==='video'?v:com,10),delante());await wait(6000);ck(n+': y sigue ahi',q==='video'?v():com(),delante());pantalla('14-'+m+'-'+q);
   entra('fin');ck(n+': al colgar esta en el comunicador',!!await espera(com,15),delante());ck(n+': sin enviar nada',!enviados().some(x=>/comprobando/.test(x)),enviados());await libre()}
  {const r=await pedir('/informe');ck('da el informe, sin telefonos',!!r&&/Llamar/.test(r.texto||'')&&!/\d{9}/.test(r.texto),r&&String(r.texto).slice(-300))}ck('no toca el menu del chat ni los mensajes',!/MENU|MENSAJE/.test(toc()),toc());modo('cabaviso');{const a=lls().length;await pide('Aida','video');ck('sale algo que no es la llamada: lo dice y vuelve',!!await espera(async()=>/No se ha podido/.test(await txt('#lltxt')),110)&&!!await espera(com,6),[await txt('#lltxt'),delante()]);ck('y no deja nada abierto',/aviso cerrado/.test(lls().slice(a).pop()||''),lls().slice(a));await libre()}modo('ciega');{const a=lls().length;await pide('Aida','video');ck('sin iconos: lo dice, no llama y vuelve',!!await espera(async()=>/No se ha podido/.test(await txt('#lltxt')),75)&&!!await espera(com,6)&&lls().length===a,[await txt('#lltxt'),delante()]);await libre()}modo('normal')}
 if(process.env.PARTE==='5'){modo('sinllamar');await pide('Aida','video');ck('videollamada que no empieza: vuelve',!!await espera(async()=>/No se ha podido/.test(await txt('#lltxt')),40)&&!!await espera(com,6),delante());await libre();modo('normal')}
 if(process.env.PARTE==='6'){
 // no cuelga ni a tiros: se cierra WhatsApp
 modo('nocuelga');await pide();await est_('en_curso');await wait(5000);await cuelga();ck('si WhatsApp no cuelga, se corta igual',!!await espera(async()=>(await est()).estado==='nada',40),reg().slice(-600));modo('normal');await wait(12000);ck('y vuelve al comunicador',!!await espera(com,20),delante());ck('y WhatsApp vuelve a abrirse',!!(await pedir('/mensajes')).whatsapp,'');await libre();
 // no contesta: la ventana de WhatsApp se quita sola
 modo('nocontesta');{const a=lls().length;await pide('Aida','voz');await est_('llamando');ck('no contesta: se cierra sola',!!await espera(async()=>(await est()).estado==='nada',20)&&!lls().slice(a).includes('OTRA VEZ'),lls().slice(a));await wait(2000);ck('no contesta: en el comunicador',com(),delante());await libre()}
 // sin boton de llamar
 modo('sinllamar');{const a=lls().length;await pide();const t=await espera(async()=>{const x=await txt('#lltxt');return /No se ha podido/.test(x)&&x},40);ck('sin boton de llamar: lo dice y no llama',/no encuentro/.test(t||'')&&lls().length===a,t);ck('sin boton de llamar: en el comunicador',!!await espera(com,6),delante());await libre()}
 // cancelar con Volver mientras se abre el chat
 modo('lento');{const a=lls().length;await pide();const b=await espera(boton,12);ck('mientras abre WhatsApp hay boton Volver',!!b,delante());await wait(900);if(b)pulsa(b);const t=await espera(async()=>{const x=await txt('#lltxt');return /cancelada/.test(x)&&x},15);ck('Volver cancela antes de llamar',!!t&&lls().length===a,[t,lls().slice(a)]);ck('y vuelve',!!await espera(com,6),delante());await libre()}
 {const a=lls().length;await pide();await espera(boton,12);await wait(900);await pg.evaluate(()=>fetch('http://localhost:47813/volver',{method:'POST',headers:{'content-type':'application/json'},body:'{}'}));const t=await espera(async()=>{const x=await txt('#lltxt');return /cancelada/.test(x)&&x},15);ck('cerrar los ojos 3 s cancela antes de llamar',!!t&&lls().length===a,[t,lls().slice(a)]);ck('y vuelve (ojos)',!!await espera(com,6),delante());await libre()}
 modo('normal');
 // entrante con el comunicador delante, y en otro programa
 for(const donde of ['comunicador','otro programa','minimizado']){const a=lls().length;if(donde==='otro programa')await bloc();if(donde==='minimizado')minimiza();await wait(1500);entra('Aida');ck('entrante ('+donde+'): el comunicador pasa delante',!!await espera(com,15),delante());await espera(async()=>/Te llama/.test(await txt('#ll')),8);await wait(3000);
  ck('entrante ('+donde+'): dice quien',/Te llama Aida/.test(await txt('#ll')),await txt('#ll'));ck('entrante ('+donde+'): sigue delante',com(),delante());if(donde==='comunicador')pantalla('12-entrante');
  if(donde==='otro programa'){await clic('[data-act=llrechaza]');ck('no contestar',!!await est_('nada')&&lls().slice(a).includes('rechazada'),lls().slice(a))}
  else{await clic('[data-act=llcontesta]');ck('contesta ('+donde+')',!!await est_('en_curso')&&lls().slice(a).includes('contestada'),lls().slice(a));await wait(4000);ck('tras contestar, en el comunicador ('+donde+')',com(),delante());
   if(donde==='minimizado'){await clic('[data-act=llver]');await wait(3000);entra('fin');ck('si cuelgan mientras mira la llamada, vuelve solo',!!await espera(com,12),delante())}else await cuelga()}
  await libre()}
 ps("Get-Process notepad -ErrorAction SilentlyContinue|Stop-Process -Force");
 // el ayudante se cae en plena llamada: el guardian lo revive y la llamada se puede colgar
 {const a=lls().length;await pide();await est_('en_curso');await wait(3000);para('Servidor');ck('ayudante caido en plena llamada: vuelve y la ve',!!await espera(async()=>(await est()).estado==='en_curso',60),await est());await wait(4000);await pg.bringToFront();await cuelga();ck('y se puede colgar',!!await est_('nada')&&lls().slice(a).pop()==='fin',lls().slice(a));ck('sin tener que cerrar WhatsApp',(reg().match(/se cierra WhatsApp/g)||[]).length===1,reg().slice(-500));await libre()}}
 }else if(process.env.PARTE==='4'){
 // 8. que Antonio no se quede nunca sin el boton
 ps("Get-Process WhatsApp -ErrorAction SilentlyContinue|Stop-Process -Force");await alFrente(pg);
 const cur=async(n,s)=>{const t0=Date.now(),b=await espera(boton,s);ck(n,!!b,b||[delante(),centro(),reg().slice(-300)]);if(!b)pantalla('90-'+Date.now()%1e6);console.log('       a los',Math.round((Date.now()-t0)/1000),'s');return b};
 await bloc();await cur('sale el boton',12);ck('un guardian y un ayudante',cuantos('Guardian')===1&&cuantos('Servidor')===1,[cuantos('Guardian'),cuantos('Servidor')]);
 para('Servidor');await cur('si se cierra el ayudante, revive y vuelve el boton',60);
 para('Guardian');await wait(12000);ck('si se cierra el guardian, revive',cuantos('Guardian')===1&&cuantos('Servidor')===1,[cuantos('Guardian'),cuantos('Servidor')]);
 // otra ventana «siempre encima» lo tapa
 fs.writeFileSync(D+'tapa.ps1',"Add-Type -AssemblyName System.Windows.Forms;$f=New-Object Windows.Forms.Form;$f.Text='Tapa';$f.TopMost=$true;$f.WindowState='Maximized';$f.FormBorderStyle='None';$f.BackColor='Maroon';[Windows.Forms.Application]::Run($f)");
 spawn('powershell',['-ExecutionPolicy','Bypass','-File',D+'tapa.ps1'],{detached:true,stdio:'ignore'}).unref();await wait(6000);pantalla('10-tapado');let b=await cur('encima de una ventana a pantalla completa',5);
 await wait(1000);if(b)pulsa(b);await wait(1500);ck('y vuelve desde ella',/Comunicador/.test(delante()),delante());ck('se ve el comunicador, no la otra ventana',await pg.evaluate(()=>document.visibilityState)==='visible','');pantalla('11-vuelve-de-tapa');
 ps("Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\"|?{$_.CommandLine -like '*tapa.ps1*'}|%{Stop-Process -Id $_.ProcessId -Force}");
 // comunicador en una ventana pequena: al volver ocupa la pantalla
 await wait(1500);ps(U+'[void][U]::ShowWindow([U]::GetForegroundWindow(),9)');await pg.evaluate(()=>0);const chica=ps(U.replace("SetCursorPos(int x,int y);","SetCursorPos(int x,int y);[DllImport(\"user32.dll\")]public static extern bool MoveWindow(IntPtr h,int x,int y,int w,int a,bool r);")+"Get-Process msedge|?{$_.MainWindowHandle -ne 0}|%{[void][U]::ShowWindow($_.MainWindowHandle,9);[U]::MoveWindow($_.MainWindowHandle,0,0,500,400,$true)}");
 b=await cur('con el comunicador en pequeno, sale el boton',12);await wait(1000);if(b)pulsa(b);await wait(2500);const an=await pg.evaluate(()=>[innerWidth,screen.width]);ck('y se pone a pantalla completa',an[0]>an[1]*.9&&!boton(),[an,chica]);pantalla('12-agrandado');
 // el navegador se cierra de golpe
 ps("Get-Process msedge|Stop-Process -Force");await wait(1500);ps("Get-Process notepad -ErrorAction SilentlyContinue|Stop-Process -Force");b=await cur('si el navegador se cierra de golpe, sale el boton',12);await wait(1000);if(b)pulsa(b);ck('y lo abre otra vez',!!await espera(()=>/Comunicador/.test(delante()),40),delante());
 // sin WhatsApp instalado, el boton sigue funcionando
 ps("Get-Process msedge,WhatsApp -ErrorAction SilentlyContinue|Stop-Process -Force;Remove-Item HKCU:\\Software\\Classes\\whatsapp -Recurse -Force");para('Servidor');await cur('sin WhatsApp instalado, sale el boton',60);await wait(6000);ck('y el ayudante no se cierra',!!boton()&&cuantos('Servidor')===1,reg().slice(-300));
 // instalar encima, como hara JAIME
 spawn('cmd',['/c','start','','/min',path.join(R,'ayudante','instalar-ayudante-whatsapp.cmd')],{detached:true,stdio:'ignore'}).unref();await wait(25000);ck('instalar encima no duplica',cuantos('Guardian')===1&&cuantos('Servidor')===1,[cuantos('Guardian'),cuantos('Servidor')]);
 }else{
 // 7. boton Volver encima de cualquier programa
 ps("Get-Process WhatsApp -ErrorAction SilentlyContinue|Stop-Process -Force");await alFrente(pg);
 ck('con el comunicador delante no hay boton',!boton(),[boton(),delante()]);
 const fuera=bloc;const cierra=()=>ps("Get-Process notepad -ErrorAction SilentlyContinue|Stop-Process -Force");
 await fuera();let b=await espera(boton);ck('sale encima de otro programa',!!b&&centro()==='notepad',[b,centro()]);console.log('boton',JSON.stringify(b));
 ck('grande y arriba a la derecha',b&&b.an>=b.W*.2&&b.al>=b.H*.14&&b.x>b.W*.8&&b.y<b.H*.3,b);pantalla('06-boton-volver');
 const antes=await txt('main');await wait(1000);if(b)pulsa(b,3);ck('triple pulsacion: vuelve',/Comunicador/.test(delante()),delante());await wait(2500);ck('y el boton se quita',!boton(),boton());ck('y no se ha pulsado nada del comunicador',antes===await txt('main')&&!await pg.$('#alarm.on'),(await txt('main')).slice(0,80));cierra();
 // comunicador minimizado
 minimiza();b=await espera(boton);ck('sale en el escritorio',!!b,delante());await wait(1000);if(b)pulsa(b);await wait(1500);ck('vuelve estando minimizado',/Comunicador/.test(delante()),delante());await wait(1500);
 // YouTube en otra pestana del mismo navegador, a pantalla completa y sonando
 for(const lleno of [false,true]){const n=lleno?'YouTube a pantalla completa':'YouTube';
  await clic('.bar .home');await clic('main [data-v=ocio]');await clic('main [data-v=vid]').catch(()=>{});const [yt]=await Promise.all([cx.waitForEvent('page',{timeout:15000}),clic('[data-act=ytopen]')]);await wait(3000);
  if(lleno){await yt.click('#fs');await wait(2500);ck('  esta a pantalla completa',await yt.evaluate(()=>!!document.fullscreenElement),'')}
  b=await espera(boton);ck(n+': sale el boton',!!b,delante());pantalla('07-youtube'+(lleno?'-completo':''));const son=await yt.evaluate(()=>!v.paused);await wait(1000);if(b)pulsa(b);await wait(5000);
  ck(n+': vuelve a su pestana',/Comunicador/.test(delante()),delante());ck(n+': el video estaba sonando y queda en pausa',son&&await yt.evaluate(()=>v.paused),son);ck(n+': no abre otro comunicador',cx.pages().filter(p=>/comunicadorantonio/.test(p.url())).length===1,cx.pages().map(p=>p.url()));await yt.close();await pg.bringToFront();await wait(2500)}
 // la guia de instalacion se titula casi igual: no es el comunicador
 const g=await cx.newPage();await g.setContent('<title>Comunicador de Antonio: instalacion en la tablet</title>guia');await g.bringToFront();b=await espera(boton);ck('la guia no se confunde con el comunicador',!!b,delante());await wait(1000);if(b)pulsa(b);await wait(4000);ck('desde la guia vuelve',/Comunicador de Antonio(?!:)/.test(delante()),delante());await g.close();
 // ajuste
 await pg.bringToFront();await clic('.bar .home');await clic('main [data-v=mas]');await clic('main [data-v=cfg]');await clic('details.more summary');
 const ajusta=async v=>{await clic('[data-k=volver][data-v='+v+']');await wait(3500)};
 await ajusta('bi');await fuera();b=await espera(boton);ck('cambia de esquina',b&&b.x<b.W*.2&&b.y>b.H*.8,b);await pg.bringToFront();cierra();await wait(1500);
 await ajusta('ad');ck('el ajuste se guarda',await pg.evaluate(()=>JSON.parse(localStorage.getItem('antonio.comunicador.v1')).volver)==='ad','');pantalla('08-ajuste');
 // comunicador cerrado: lo abre con el mismo navegador (sin sus datos de prueba, porque es otro perfil)
 ck('sin errores JS (volver)',!errs.length,errs);await cx.close();await wait(2000);b=await espera(boton);ck('sale con el comunicador cerrado',!!b,delante());await wait(1000);if(b)pulsa(b,2);
 const ab=await espera(()=>/Comunicador/.test(delante()),40);ck('lo vuelve a abrir',!!ab,delante());pantalla('09-reabierto');
 // reinicio del ayudante con el comunicador cerrado
 ps("Get-Process msedge -ErrorAction SilentlyContinue|Stop-Process -Force");para('Reserva','Guardian','Servidor');await wait(2000);ck('sin ayudante no hay boton',!boton(),'');
 ps("Invoke-Item ([Environment]::GetFolderPath('Startup')+'\\Ayudante WhatsApp comunicador.lnk')");b=await espera(boton,60);ck('tras reiniciar sale sin abrir antes el comunicador',!!b,reg().slice(-400));
 }
 ck('sin errores JS',!errs.length,errs);await cx.close().catch(()=>{});
 }
}catch(x){mal++;console.log('ERROR',x.message);pantalla('99-error')}
if(process.env.FOTOS)for(const f of fs.readdirSync(SH).filter(f=>f.endsWith('.b64'))){const b=fs.readFileSync(path.join(SH,f),'utf8');for(let i=0;i<b.length;i+=6000)console.log('FOTO|'+f.slice(0,-4)+'|'+b.slice(i,i+6000))}
console.log('--- registro del ayudante\n'+reg());console.log(`${bien} bien, ${mal} mal`);process.exit(mal?1:0);
