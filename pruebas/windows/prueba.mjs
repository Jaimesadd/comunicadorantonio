import {createRequire} from 'module';import {spawn,spawnSync} from 'child_process';import fs from 'fs';import http from 'http';import path from 'path';
const {chromium}=createRequire(import.meta.url)('playwright');
const R=process.cwd(),D='C:\\falso\\',SH=path.join(R,'capturas');fs.mkdirSync(SH,{recursive:true});
const wait=ms=>new Promise(r=>setTimeout(r,ms));let bien=0,mal=0;
const ck=(n,c,x)=>{c?bien++:mal++;console.log((c?'ok    ':'FALLO ')+n+(c?'':' -> '+JSON.stringify(x)))};
const ps=s=>{const r=spawnSync('powershell',['-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',Buffer.from("$ProgressPreference='SilentlyContinue';[Console]::OutputEncoding=[Text.Encoding]::UTF8;"+s,'utf16le').toString('base64')],{encoding:'utf8',timeout:40000});return ((r.stdout||'')+(r.stderr?' ERR '+r.stderr.slice(0,400):'')).trim()};
const pantalla=n=>ps(`Add-Type -AssemblyName System.Windows.Forms,System.Drawing;$b=[Windows.Forms.Screen]::PrimaryScreen.Bounds;$i=New-Object Drawing.Bitmap $b.Width,$b.Height;[Drawing.Graphics]::FromImage($i).CopyFromScreen(0,0,0,0,$i.Size);$i.Save('${path.join(SH,n+'.jpg')}',[Drawing.Imaging.ImageFormat]::Jpeg);$k=[Math]::Min(1,900/$b.Width);$j=New-Object Drawing.Bitmap $i,([int]($b.Width*$k)),([int]($b.Height*$k));$ms=New-Object IO.MemoryStream;$j.Save($ms,[Drawing.Imaging.ImageFormat]::Jpeg);[IO.File]::WriteAllText('${path.join(SH,n+'.b64')}',[Convert]::ToBase64String($ms.ToArray()))`);
const U=`Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class U{[DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,StringBuilder s,int n);[DllImport("user32.dll")]public static extern bool SetCursorPos(int x,int y);[DllImport("user32.dll")]public static extern void mouse_event(uint f,int x,int y,uint d,UIntPtr e);}';`;
const delante=()=>ps(U+`$s=New-Object Text.StringBuilder 300;[void][U]::GetWindowText([U]::GetForegroundWindow(),$s,300);$s.ToString()`);
const pedir=(ruta)=>new Promise(r=>{http.get('http://localhost:47813'+ruta,{headers:{Origin:'https://jaimesadd.github.io'}},s=>{let b='';s.setEncoding('utf8');s.on('data',d=>b+=d);s.on('end',()=>{try{r(JSON.parse(b))}catch(e){r(null)}})}).on('error',()=>r(null))});
const enviados=()=>{try{return fs.readFileSync(D+'enviados.txt','utf8').trim().split('\n').filter(Boolean)}catch(e){return []}};
const modo=m=>fs.writeFileSync(D+'modo.txt',m);
const aviso=(t,x)=>ps(`[void][Windows.UI.Notifications.ToastNotificationManager,Windows.UI.Notifications,ContentType=WindowsRuntime];[void][Windows.Data.Xml.Dom.XmlDocument,Windows.Data.Xml.Dom.XmlDocument,ContentType=WindowsRuntime];$d=New-Object Windows.Data.Xml.Dom.XmlDocument;$d.LoadXml('<toast><visual><binding template="ToastGeneric"><text>${t}</text><text>${x}</text></binding></visual></toast>');[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('WhatsAppFalso').Show([Windows.UI.Notifications.ToastNotification]::new($d))`);
const reg=()=>{try{return fs.readFileSync(process.env.LOCALAPPDATA+'\\AyudanteComunicador\\registro.txt','utf8')}catch(e){return '(sin registro)'}};
try{
 // 1. instalar como lo haria JAIME: doble clic
 spawn('cmd',['/c','start','','/min',path.join(R,'ayudante','instalar-ayudante-whatsapp.cmd')],{detached:true,stdio:'ignore'}).unref();
 let e=null;for(let i=0;i<60&&!(e&&e.avisos!=='iniciando');i++){await wait(1000);e=await pedir('/mensajes')}
 ck('instala y arranca',!!e,reg());console.log('estado',JSON.stringify(e));await wait(4000);pantalla('01-instalado');
 console.log('ventanas:',ps("Get-Process|?{$_.MainWindowTitle}|%{$_.ProcessName+' = '+$_.MainWindowTitle}"));
 ps("(New-Object -ComObject WScript.Shell).AppActivate('Ayudante de WhatsApp');Start-Sleep 1;(New-Object -ComObject WScript.Shell).SendKeys('{ENTER}')");
 ck('arranca con Windows',fs.existsSync(process.env.APPDATA+'\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\Ayudante WhatsApp comunicador.lnk'),'');
 // 2. comunicador en Edge de verdad
 const cx=await chromium.launchPersistentContext(path.join(process.env.TEMP,'edge'),{channel:'msedge',headless:false,viewport:null,args:['--start-maximized']});
 await cx.route(/^https:/,r=>{const u=new URL(r.request().url());if(u.host!=='jaimesadd.github.io')return r.abort();let p=path.join(R,decodeURIComponent(u.pathname).replace('/comunicadorantonio',''));if(u.pathname.endsWith('/'))p=path.join(p,'index.html');if(!fs.existsSync(p))return r.fulfill({status:404});r.fulfill({body:fs.readFileSync(p),contentType:p.endsWith('.html')?'text/html':p.endsWith('.js')?'text/javascript':'application/octet-stream'})});
 const pg=cx.pages()[0]||await cx.newPage();const errs=[];pg.on('pageerror',x=>errs.push(x.message));
 await pg.addInitScript(()=>{if(!localStorage.getItem('antonio.comunicador.v1'))localStorage.setItem('antonio.comunicador.v1',JSON.stringify({calma:1,calma2:1,waHelper:true,gaze:true,tel:{Aida:'600111222',Tonino:'600333444'}}))});
 await pg.goto('https://jaimesadd.github.io/comunicadorantonio/');await wait(5000);pantalla('02-permiso-navegador');
 try{await cx.grantPermissions(['local-network-access'],{origin:'https://jaimesadd.github.io'})}catch(x){console.log('permiso',x.message.split('\n')[0])}
 await pg.reload();await wait(4000);
 const txt=q=>pg.$eval(q,x=>x.innerText).catch(()=>'');
 const clic=async q=>{await wait(1300);await pg.click(q,{timeout:5000})};
 const final=async()=>{for(let i=0;i<120;i++){await wait(500);const t=await txt('#waBar');if(/✓ Enviado|⚠/.test(t))return t}return 'sin respuesta: '+await txt('#waBar')};
 const manda=async(p='Aida')=>{await pg.evaluate(()=>window.scrollTo(0,0));await clic('.bar .home');await clic('main [data-v=emo]');await clic('[data-act=say][data-t="Te quiero"]');await clic('[data-act=sendpick]');await clic('[data-act=sendto][data-v='+p+']');await clic('[data-act=cfyes]');const t0=Date.now();const t=await final();console.log('      ',Math.round((Date.now()-t0)/100)/10+' s',t.replace(/\n/g,' '));return t};
 if(process.env.PARTE!=='2'){
 // 3. envios
 for(const [m,rx,n] of [['normal',/✓ Enviado/,1],['sinboton',/✓ Enviado/,1],['segunda',/✓ Enviado/,1],['lento',/✓ Enviado/,1],['numero',/no tiene WhatsApp/,0],['borrador',/a medias/,0],['atascado',/no lo ha enviado/,0]]){
  modo(m);const a=enviados().length,t=await manda();if(m==='normal')pantalla('03-enviado');
  ck('envio '+m,rx.test(t)&&enviados().length-a===n,[t,enviados().length-a]);const d=delante();ck('  vuelve al comunicador ('+m+')',/Comunicador/.test(d),d);
  const x=await pg.$('[data-act=waok]');if(x)await clic('[data-act=waok]');else await wait(5000)}
 modo('normal');{const a=enviados().length,t=await manda('Tonino'),n=enviados().slice(a);ck('mismo texto a otra persona tras un fallo',/✓ Enviado a Tonino/.test(t)&&n.join()==='34600333444|Te quiero',[t,n])}
 ck('texto exacto',enviados()[0]==='34600111222|Te quiero',enviados());modo('normal');
 }else{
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
 ps("Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\"|?{$_.CommandLine -like '*Modo Servidor*'}|%{Stop-Process -Id $_.ProcessId -Force}");await wait(1500);ck('parado',!(await pedir('/mensajes')),'');
 const a=enviados().length;ps("Start-Process 'antonio-wa://send/?phone=34600111222&text=S%C3%AD%2C%20%26%20gracias&id=prueba-enlace'");let q=null;for(let i=0;i<60;i++){await wait(1000);q=await pedir('/trabajo?id=prueba-enlace');if(q&&['enviado','fallo','duda'].includes(q.estado))break}
 ck('el enlace arranca el ayudante y envia',q&&q.estado==='enviado'&&enviados().length-a===1&&enviados().pop()==='34600111222|Sí, & gracias',[q,enviados().slice(-1)]);
 }
 ck('sin errores JS',!errs.length,errs);await cx.close();
}catch(x){mal++;console.log('ERROR',x.message);pantalla('99-error')}
if(process.env.FOTOS)for(const f of fs.readdirSync(SH).filter(f=>f.endsWith('.b64'))){const b=fs.readFileSync(path.join(SH,f),'utf8');for(let i=0;i<b.length;i+=6000)console.log('FOTO|'+f.slice(0,-4)+'|'+b.slice(i,i+6000))}
console.log('--- registro del ayudante\n'+reg());console.log(`${bien} bien, ${mal} mal`);process.exit(mal?1:0);
