<# : Ayudante de WhatsApp para el Comunicador. Doble clic para instalarlo.
@echo off
title Ayudante de WhatsApp
echo Instalando el ayudante de WhatsApp...
set "AYUDANTE_ORIGEN=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$d=Join-Path $env:LOCALAPPDATA 'AyudanteComunicador'; New-Item -ItemType Directory -Force $d | Out-Null; $u=[Text.Encoding]::UTF8; $f=Join-Path $d 'ayudante.ps1'; [IO.File]::WriteAllText($f,[IO.File]::ReadAllText($env:AYUDANTE_ORIGEN,$u),(New-Object Text.UTF8Encoding $true)); & $f -Modo Instalar"
if errorlevel 1 pause
exit /b
#>
# =====================================================================
#  Ayudante de WhatsApp para el Comunicador (tablet Windows)
#
#  Solo usa lo que ya trae Windows (PowerShell 5.1). No hace falta AutoHotkey.
#   - Envia: abre el chat, COMPRUEBA que el texto esta en la casilla, lo envia
#     y COMPRUEBA que ha salido. Nunca pulsa Enviar a ciegas.
#   - Recibe: lee los avisos (notificaciones) de WhatsApp de Windows y se los
#     pasa al comunicador.
#   - Vuelve: un boton grande, siempre visible encima de cualquier programa,
#     devuelve al comunicador. No necesita internet.
#   - Se vigila solo: si el ayudante se cierra o se cuelga, el guardian lo
#     vuelve a arrancar, y al reves.
#  Habla con el comunicador por http://localhost:47813, solo dentro de esta
#  tablet y solo con la web del comunicador. No envia nada a otro sitio.
#
#  Registro de fallos: %LOCALAPPDATA%\AyudanteComunicador\registro.txt
#  (sin el texto de los mensajes).
# =====================================================================
param([string]$Modo = 'Servidor', [string]$Url = '')

$VERSION_AY = '2.2'
$PUERTO     = 47813
$ORIGENES   = @('https://jaimesadd.github.io')
$PROTO      = 'antonio-wa'
$CARPETA    = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'AyudanteComunicador'
$RX_WA      = '^(\(\d+\)\s*)?WhatsApp( Beta)?$'
$RX_COM     = 'Comunicador (de Antonio|ELA)(?![:\w])'   # «:» = la guia de instalacion, que se llama casi igual
$WEB_COM    = 'https://jaimesadd.github.io/comunicadorantonio/'
$RX_NAV     = '^(msedge|chrome|firefox|brave|opera|vivaldi)$'
$RX_OJOS    = 'Hiru|Irisbond|OSKOL'   # el programa de la mirada
$ESPERA_CHAT   = 45    # segundos: WhatsApp puede tardar mucho si estaba cerrado
$ESPERA_SALIDA = 5     # segundos que espera a que la casilla se vacie tras enviar
$VOLVER_SOLO   = 120   # segundos sin actividad en «Ver chat» para volver solo
$SIN_CAMARA    = 60    # si elige con la camara y deja de funcionar estando fuera, vuelve solo
$SIN_CARA      = 300   # si funciona, pero no le ve la cara

function Registrar([string]$t) {
    try {
        $f = Join-Path $CARPETA 'registro.txt'
        if ((Test-Path $f) -and ((Get-Item $f).Length -gt 200KB)) { Remove-Item $f }
        Add-Content -Path $f -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $t) -Encoding UTF8
    } catch { }
}

# ---------- texto ----------
function Limpiar-Texto([string]$t) {
    # solo letras y numeros: WhatsApp cambia espacios, comillas y emojis
    $r = ($t.ToLowerInvariant() -replace '[^\p{L}\p{Nd}]', '')
    if ($r -eq '') { $r = ($t -replace '[\s\u200b-\u200f\ufeff]', '') }
    return $r
}

# ---------- estado compartido entre el servidor y el trabajo ----------
$S = [hashtable]::Synchronized(@{
    version  = $VERSION_AY
    sesion   = [guid]::NewGuid().ToString('N')
    trabajos = [hashtable]::Synchronized(@{})
    cola     = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    mensajes = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    n        = 0
    whatsapp = $null
    avisos   = 'iniciando'
    fin      = $false
    error    = ''
    latido   = [DateTime]::UtcNow   # ultima vuelta del bucle principal: el guardian lo mira
    volver   = 'ad'   # esquina del boton Volver (a/b = arriba/abajo, d/i = derecha/izquierda)
    camara   = 'no'   # como elige: no, ojos (cerrarlos) o up (mirar arriba). Lo dice el comunicador
    ojosEn   = [DateTime]::MinValue   # ultima vez que la camara miraba estando fuera
    ojosVe   = [DateTime]::MinValue   # ... y le veia la cara
    pedirVolver = $false   # ha cerrado los ojos 3 segundos
    mudo     = $false      # el navegador no le deja sonar hasta que haya una pulsacion
    fuera    = $false      # el comunicador no esta delante
})

function Poner-Trabajo([string]$id, [string]$estado, [string]$motivo = '') {
    $S.trabajos[$id] = @{ id = $id; estado = $estado; motivo = $motivo }
}

# ---------- servidor local (en su propio hilo, para contestar mientras se envia) ----------
$CODIGO_SERVIDOR = {
    param($S, $puerto, $origenes)
    $h = New-Object System.Net.HttpListener
    $h.Prefixes.Add("http://localhost:$puerto/")
    try { $h.Start() } catch { $S.error = 'puerto: ' + $_.Exception.Message; return }
    $S.listener = $h
    $utf = New-Object System.Text.UTF8Encoding $false
    while (-not $S.fin) {
        try { $c = $h.GetContext() } catch { if ($S.fin) { break }; Start-Sleep -Milliseconds 200; continue }
        try {
            $q = $c.Request; $p = $c.Response; $origen = $q.Headers['Origin']; $sal = @{ ok = $false }
            $p.Headers.Add('Cache-Control', 'no-store')
            if ($origenes -notcontains $origen) { $p.StatusCode = 403 }
            else {
                $p.Headers.Add('Access-Control-Allow-Origin', $origen)
                $p.Headers.Add('Vary', 'Origin')
                $ruta = $q.Url.AbsolutePath
                $d = $null
                if ($q.HttpMethod -eq 'POST') {
                    $lector = New-Object System.IO.StreamReader($q.InputStream, $utf)
                    $d = $lector.ReadToEnd() | ConvertFrom-Json
                }
                if ($q.HttpMethod -eq 'OPTIONS') {
                    $p.Headers.Add('Access-Control-Allow-Methods', 'GET, POST')
                    $p.Headers.Add('Access-Control-Allow-Headers', 'content-type')
                    $p.Headers.Add('Access-Control-Allow-Private-Network', 'true')
                    $sal = @{ ok = $true }
                }
                elseif ($ruta -eq '/mensajes') {
                    $desde = 0; [void][int]::TryParse($q.QueryString['desde'], [ref]$desde)
                    if ($q.QueryString['sesion'] -ne $S.sesion) { $desde = 0 }
                    $lista = @($S.mensajes.ToArray() | Where-Object { $_.n -gt $desde })
                    $vo = [string]$q.QueryString['volver']; if ($vo -match '^[ab][di]$') { $S.volver = $vo }
                    $ca = [string]$q.QueryString['camara']; if ($ca -match '^(no|ojos|up)$') { $S.camara = $ca; $S.mudo = $q.QueryString['mudo'] -eq '1' }
                    $sal = @{ ok = $true; version = $S.version; latido = [int]([DateTime]::UtcNow - $S.latido).TotalSeconds; fuera = $S.fuera; sesion = $S.sesion; n = $S.n; whatsapp = $S.whatsapp; avisos = $S.avisos; mensajes = $lista }
                }
                elseif ($q.HttpMethod -eq 'POST' -and $ruta -eq '/volver') { $S.pedirVolver = $true; $sal = @{ ok = $true } }
                elseif ($q.HttpMethod -eq 'POST' -and $ruta -eq '/ojos') {
                    $S.ojosEn = Get-Date; if ($d.ve) { $S.ojosVe = $S.ojosEn }
                    $sal = @{ ok = $true }
                }
                elseif ($ruta -eq '/trabajo') {
                    $t = $S.trabajos[[string]$q.QueryString['id']]
                    if ($t) { $sal = @{ ok = $true; estado = $t.estado; motivo = $t.motivo } } else { $sal = @{ ok = $true; estado = 'desconocido'; motivo = '' } }
                }
                elseif ($q.HttpMethod -eq 'POST' -and @('/enviar', '/chat', '/abrir') -contains $ruta) {
                    $id = [string]$d.id; $tel = [string]$d.phone; $txt = [string]$d.text
                    if ($id -notmatch '^[\w-]{4,60}$' -or ($ruta -ne '/abrir' -and $tel -notmatch '^\d{9,15}$') -or ($ruta -eq '/enviar' -and $txt.Trim() -eq '')) { $p.StatusCode = 400 }
                    else {
                        # el mismo id nunca se hace dos veces: asi no se duplica un mensaje
                        if (-not $S.trabajos.ContainsKey($id)) {
                            $S.trabajos[$id] = @{ id = $id; estado = 'en_cola'; motivo = '' }
                            $S.cola.Enqueue(@{ id = $id; accion = $ruta.Substring(1); phone = $tel; text = $txt })
                        }
                        $sal = @{ ok = $true; estado = $S.trabajos[$id].estado }
                    }
                }
                else { $p.StatusCode = 404 }
            }
            $b = $utf.GetBytes((ConvertTo-Json $sal -Depth 5 -Compress))
            $p.ContentType = 'application/json; charset=utf-8'
            $p.ContentLength64 = $b.Length
            $p.OutputStream.Write($b, 0, $b.Length)
            $p.OutputStream.Close()
        } catch { try { $c.Response.StatusCode = 500; $c.Response.Close() } catch { } }
    }
}
function Iniciar-Servidor {
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript($CODIGO_SERVIDOR.ToString()).AddArgument($S).AddArgument($PUERTO).AddArgument($ORIGENES)
    [void]$ps.BeginInvoke()
    $S.hilo = $ps
}

# ---------- ventanas ----------
function Cargar-Windows {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
    if (-not ('Ayu.Ven' -as [type])) {
        Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
namespace Ayu {
 public class Ficha { public IntPtr H; public string Titulo; public uint Pid; }
 public class BotonFlotante : System.Windows.Forms.Form {
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override System.Windows.Forms.CreateParams CreateParams { get { var c = base.CreateParams; c.ExStyle |= 0x08000000 | 0x00000080 | 0x00000008; return c; } }
 }
 public static class Ven {
  delegate bool EnumP(IntPtr h, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] struct LII { public uint cb; public uint t; }
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumP f, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool on);
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII i);
  [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
  [StructLayout(LayoutKind.Sequential)] struct PT { public int x; public int y; }
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(PT p);
  [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint q);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr d, int x, int y, int w, int a, uint f);
  public static IntPtr Principal(IntPtr h) { return h == IntPtr.Zero ? h : GetAncestor(h, 3); } // la ventana a la que pertenece un dialogo
  public static IntPtr EnPunto(int x, int y) { return Principal(WindowFromPoint(new PT { x = x, y = y })); }
  public static void Encima(IntPtr h) { SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x13); }
  public static string Titulo(IntPtr h) { var s = new StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }
  public static uint Proceso(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return p; }
  public static List<Ficha> Lista() {
   var r = new List<Ficha>();
   EnumWindows(delegate(IntPtr h, IntPtr l) {
    if (!IsWindowVisible(h)) return true;
    var s = new StringBuilder(512); GetWindowText(h, s, 512); if (s.Length == 0) return true;
    uint p; GetWindowThreadProcessId(h, out p); r.Add(new Ficha { H = h, Titulo = s.ToString(), Pid = p }); return true; }, IntPtr.Zero);
   return r; }
  public static bool Activar(IntPtr h) {
   if (IsIconic(h)) ShowWindow(h, 9);
   if (GetForegroundWindow() == h) return true;
   uint x; uint a = GetWindowThreadProcessId(GetForegroundWindow(), out x), yo = GetCurrentThreadId();
   bool u = a != 0 && a != yo && AttachThreadInput(yo, a, true);
   BringWindowToTop(h); SetForegroundWindow(h);
   if (u) AttachThreadInput(yo, a, false);
   if (GetForegroundWindow() != h) { // Windows solo deja cambiar de ventana a quien acaba de usar el teclado
    keybd_event(0x87, 0, 0, UIntPtr.Zero); keybd_event(0x87, 0, 2, UIntPtr.Zero); SetForegroundWindow(h); } // F24, no hace nada
   System.Threading.Thread.Sleep(120);
   return GetForegroundWindow() == h; }
  public static void Despertar() { keybd_event(0x87, 0, 0, UIntPtr.Zero); keybd_event(0x87, 0, 2, UIntPtr.Zero); } // F24
  public static void PararMusica() { keybd_event(0xB2, 0, 1, UIntPtr.Zero); keybd_event(0xB2, 0, 3, UIntPtr.Zero); } // tecla Detener: nunca pone en marcha nada
  public static void Maximizar(IntPtr h) { ShowWindow(h, 3); }
  public static void Minimizar(IntPtr h) { ShowWindow(h, 6); }
  public static double Inactivo() { var i = new LII(); i.cb = 8; GetLastInputInfo(ref i); return unchecked((uint)Environment.TickCount - i.t) / 1000.0; }
 }
}
'@
    }
}
function Buscar-Ventana([string]$rx, [switch]$App) {
    foreach ($v in [Ayu.Ven]::Lista()) {
        $t = $v.Titulo -replace '[\u200b-\u200f\u202a-\u202e]', ''   # WhatsApp mete marcas invisibles en el titulo
        if ($t -notmatch $rx) { continue }
        if ($App) {
            $n = ''; try { $n = (Get-Process -Id $v.Pid -ErrorAction Stop).ProcessName } catch { }
            if ($n -notmatch '^(WhatsApp|ApplicationFrameHost)') { continue }
        }
        return $v.H
    }
    return [IntPtr]::Zero
}
function Ventana-WA { Buscar-Ventana $RX_WA -App }
function Hay-WhatsApp { [bool](Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue) }
function Esta-Delante($h) { [Ayu.Ven]::GetForegroundWindow() -eq $h }
function Volver-Comunicador($com) {
    $w = Ventana-WA
    if ($w -ne [IntPtr]::Zero) { [Ayu.Ven]::Minimizar($w) }
    if (-not $com -or $com -eq [IntPtr]::Zero) { $com = Buscar-Ventana $RX_COM }
    if ($com -ne [IntPtr]::Zero) { [void][Ayu.Ven]::Activar($com) }
}
function Abrir-Enlace([string]$u) { Start-Process $u }
function Hay-Internet {
    $c = New-Object System.Net.Sockets.TcpClient
    try { return ($c.ConnectAsync('web.whatsapp.com', 443).Wait(4000) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}

# ---------- leer lo que hay dentro de WhatsApp (accesibilidad de Windows) ----------
function Buscar-Tipo($h, $tipo) {
    $raiz = [System.Windows.Automation.AutomationElement]::FromHandle($h)
    $cond = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::ControlTypeProperty), $tipo
    return $raiz.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
}
function Leer-Cajas($h) {
    # devuelve las casillas de escribir con su texto
    $sal = @()
    try {
        foreach ($e in (Buscar-Tipo $h ([System.Windows.Automation.ControlType]::Edit))) {
            $t = ''; $pat = $null
            try {
                if ($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$pat)) { $t = $pat.Current.Value }
                if (-not $t -and $e.TryGetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern, [ref]$pat)) { $t = $pat.DocumentRange.GetText(5000) }
            } catch { continue }
            $n = ''; try { $n = [string]$e.Current.Name } catch { }
            $sal += @{ el = $e; texto = [string]$t; nombre = $n }
        }
    } catch { }
    return $sal   # quien la usa la mete en @( )
}
function Pulsar-BotonEnviar($h) {
    try {
        foreach ($b in (Buscar-Tipo $h ([System.Windows.Automation.ControlType]::Button))) {
            if ($b.Current.Name -match '^(Enviar|Send)$' -and $b.Current.IsEnabled) {
                $pat = $null
                if ($b.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pat)) { $pat.Invoke(); return $true }
            }
        }
    } catch { }
    return $false
}
function Pulsar-Intro($h, $caja) {
    # Intro solo si WhatsApp esta delante y el cursor esta en la casilla
    try {
        if (-not [Ayu.Ven]::Activar($h)) { Registrar 'Intro: WhatsApp no pasa delante'; return $false }
        $foco = $false
        for ($i = 0; $i -lt 12 -and -not $foco; $i++) {
            if ($i % 4 -eq 0) { $caja.el.SetFocus() }
            Start-Sleep -Milliseconds 150
            $foco = $caja.el.Current.HasKeyboardFocus
        }
        if (-not (Esta-Delante $h) -or -not $foco) { Registrar "Intro: no se pulsa (delante=$(Esta-Delante $h) foco=$foco)"; return $false }
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
        return $true
    } catch { Registrar ('Intro: ' + $_.Exception.Message); return $false }
}
function Buscar-Problema($h) {
    try {
        foreach ($e in (Buscar-Tipo $h ([System.Windows.Automation.ControlType]::Text))) {
            $n = [string]$e.Current.Name
            if ($n -match 'no est. en WhatsApp|no es v.lido|isn.t on WhatsApp|is not on WhatsApp|url is invalid') { return 'numero' }
            if ($n -match 'c.digo QR|QR code') { return 'sin_sesion' }
        }
    } catch { }
    return ''
}

# ---------- enviar comprobando ----------
$script:Resto = ''   # texto de un envio que fallo y que puede seguir en alguna casilla
function Abrir-Texto([string]$tel, [string]$texto, $fin) {
    # abre el chat con el texto y espera a verlo en la casilla
    $quiero = Limpiar-Texto $texto
    Abrir-Enlace ('whatsapp://send?phone=' + $tel + '&text=' + [Uri]::EscapeDataString($texto))
    $h = [IntPtr]::Zero; $mezcla = $false; $vista = $false; $activada = $false; $vuelta = 0
    while ((Get-Date) -lt $fin) {
        $h = Ventana-WA
        if ($h -ne [IntPtr]::Zero) {
            if (-not $activada) { $activada = [Ayu.Ven]::Activar($h) }
            $mezcla = $false; $cajas = @(Leer-Cajas $h)
            foreach ($c in $cajas) {
                $vista = $true; $x = Limpiar-Texto $c.texto
                if ($x -eq $quiero) { return @{ h = $h; caja = $c; cajas = $cajas.Count } }
                if ($x -and $x.Contains($quiero)) { $mezcla = $true }
            }
            if (++$vuelta % 8 -eq 0) { $p = Buscar-Problema $h; if ($p) { return @{ motivo = $p } } }
        }
        Start-Sleep -Milliseconds 350
    }
    if ($h -eq [IntPtr]::Zero) { return @{ motivo = 'no_abre' } }
    $p = Buscar-Problema $h
    if ($p) { return @{ motivo = $p } }
    if ($mezcla) { return @{ motivo = 'borrador' } }
    if ($vista) { return @{ motivo = 'chat_no_carga' } }
    return @{ motivo = 'no_veo' }
}
function Enviar-Mensaje($t) {
    $quiero = Limpiar-Texto $t.text
    if (-not (Hay-Internet)) { return @('fallo', 'sin_internet') }
    Poner-Trabajo $t.id 'abriendo'
    $fin = (Get-Date).AddSeconds($ESPERA_CHAT)
    # Si ese mismo texto ya estaba en una casilla (de un envio que fallo, quiza a OTRA persona),
    # primero se abre el chat bueno con una marca unica. Verla prueba que el chat ha cambiado.
    $h = Ventana-WA; $viejo = $script:Resto -eq $quiero
    if (-not $viejo -and $h -ne [IntPtr]::Zero) { $viejo = (Estado-Caja $h $quiero).estado -eq 'dentro' }
    $script:Resto = $quiero
    if ($viejo) {
        $m = Abrir-Texto $t.phone ('(comprobando ' + (Get-Random -Minimum 10000 -Maximum 99999) + ')') $fin
        if ($m.motivo) { return @('fallo', $m.motivo) }
    }
    $a = Abrir-Texto $t.phone $t.text $fin
    if ($a.motivo) { return @('fallo', $a.motivo) }
    $h = $a.h
    Poner-Trabajo $t.id 'enviando'
    $pulsado = $false
    foreach ($modo in 'boton', 'intro', 'boton') {
        # solo se reintenta si el texto SIGUE en la casilla, o sea, si no ha salido
        $e = Estado-Caja $h $quiero $a
        if ($e.estado -ne 'dentro') { break }
        if ($modo -eq 'boton') { $ok = Pulsar-BotonEnviar $h } else { $ok = Pulsar-Intro $h $e.caja }
        if (-not $ok) { continue }
        $pulsado = $true
        $f2 = (Get-Date).AddSeconds($ESPERA_SALIDA)
        do { Start-Sleep -Milliseconds 250; $e = Estado-Caja $h $quiero $a } while ($e.estado -ne 'fuera' -and (Get-Date) -lt $f2)
        if ($e.estado -eq 'fuera') { break }
    }
    $e = Estado-Caja $h $quiero $a
    if ($e.estado -eq 'fuera' -and $pulsado) { $script:Resto = ''; return @('enviado', '') }
    if ($e.estado -eq 'dentro' -or -not $pulsado) { return @('fallo', 'no_sale') }
    return @('duda', '')
}
function Estado-Caja($h, [string]$quiero, $antes = $null) {
    # dentro = el texto sigue sin salir; fuera = la casilla del chat esta y ya no lo tiene; nose = no se ve esa casilla
    $cajas = @(Leer-Cajas $h); $misma = $false
    foreach ($c in $cajas) {
        $x = Limpiar-Texto $c.texto
        if ($x -and $x.Contains($quiero)) { return @{ estado = 'dentro'; caja = $c } }
        if ($antes -and $antes.caja.nombre -and $c.nombre -eq $antes.caja.nombre) { $misma = $true }
    }
    # no basta con ver otra casilla (la de buscar): tiene que seguir la del chat
    if ($cajas.Count -and ($misma -or ($antes -and $cajas.Count -ge $antes.cajas))) { return @{ estado = 'fuera' } }
    return @{ estado = 'nose' }
}

# ---------- boton grande «Volver», encima de cualquier programa ----------
$script:Boton = $null; $script:Chat = $null; $script:PedirVolver = $false; $script:QuitarEn = $null
$script:Fuera = $null; $script:UltDelante = [IntPtr]::Zero; $script:EsperaAbrir = [DateTime]::MinValue; $script:Conocido = $null; $script:UltEncima = [DateTime]::MinValue; $script:UltTapa = [DateTime]::MinValue; $script:Tapado = $false; $script:UltSolo = [DateTime]::MinValue; $script:UltDespierta = [DateTime]::MinValue; $script:Despertares = 0
function Quitar-Boton { if ($script:Boton) { $script:Boton.Close(); $script:Boton.Dispose(); $script:Boton = $null }; $script:Chat = $null; $script:QuitarEn = $null; $script:PedirVolver = $false }
function Sitio-Boton([string]$esq) {
    $z = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $an = [int]($z.Width * 0.22); $al = [int]($z.Height * 0.16)
    # arriba baja un poco, para no tapar los botones de cerrar y minimizar
    if ($esq[1] -eq 'i') { $x = $z.Left + 10 } else { $x = $z.Right - $an - 10 }
    if ($esq[0] -eq 'b') { $y = $z.Bottom - $al - 10 } else { $y = $z.Top + 60 }
    return New-Object System.Drawing.Rectangle $x, $y, $an, $al
}
function Poner-Boton {
    $r = Sitio-Boton $S.volver
    $f = New-Object Ayu.BotonFlotante
    $f.FormBorderStyle = 'None'; $f.TopMost = $true; $f.ShowInTaskbar = $false; $f.StartPosition = 'Manual'; $f.AutoScaleMode = 'None'
    $f.Text = 'Volver'; $f.Bounds = $r
    $b = New-Object System.Windows.Forms.Button
    $b.Dock = 'Fill'; $b.FlatStyle = 'Flat'; $b.Text = [char]0x2190 + ' Volver'; $b.TabStop = $false
    $b.BackColor = [System.Drawing.Color]::FromArgb(11, 91, 211); $b.ForeColor = [System.Drawing.Color]::White
    $b.FlatAppearance.BorderSize = [Math]::Max(4, [int]($r.Height * 0.05)); $b.FlatAppearance.BorderColor = [System.Drawing.Color]::White
    $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(4, 48, 120)   # se nota que lo esta mirando
    $b.Font = New-Object System.Drawing.Font 'Segoe UI', ([single]([Math]::Min($r.Height * 0.34, $r.Width * 0.16))), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
    # recien aparecido no hace caso: quiza ya estaba mirando ahi
    $b.Add_Click({ if ($script:Boton -and -not $script:QuitarEn -and ((Get-Date) - $script:BotonDesde).TotalMilliseconds -gt 800) { $script:PedirVolver = $true } })
    # recuerda en el propio boton que tambien puede volver sin pulsarlo
    $b.Add_Paint({ param($quien, $e)
        if ($S.camara -eq 'no' -or $quien.Text -notlike '*Volver') { return }
        $txt = 'o cierra los ojos 3 s'; if ($S.camara -eq 'up') { $txt = 'o mira arriba 3 s' }
        $al = [int]($quien.Height * 0.3); $le = New-Object System.Drawing.Font 'Segoe UI', ([single][Math]::Min($quien.Height * 0.16, $quien.Width * 0.08)), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $txt, $le, (New-Object System.Drawing.Rectangle 0, ($quien.Height - $al - 4), $quien.Width, $al), $quien.ForeColor)
        $le.Dispose()
    })
    $f.Controls.Add($b); $f.Show(); $f.Bounds = $r
    $script:Boton = $f; $script:BotonDesde = Get-Date
}
function Texto-Boton([string]$t) {
    if ($script:Boton) { $b = $script:Boton.Controls[0]; $b.Text = $t; $b.Refresh() }
}
function Ver-Chat($t, $com) {
    Quitar-Boton
    Abrir-Enlace ('whatsapp://send?phone=' + $t.phone)
    $fin = (Get-Date).AddSeconds(30)
    do { Start-Sleep -Milliseconds 300; $h = Ventana-WA } while ($h -eq [IntPtr]::Zero -and (Get-Date) -lt $fin)
    if ($h -eq [IntPtr]::Zero) { Volver-Comunicador $com; return @('fallo', 'no_abre') }
    [void][Ayu.Ven]::Activar($h)
    Poner-Boton
    $script:Chat = @{ desde = Get-Date }
    return @('hecho', '')
}

# --- encontrar el comunicador: su ventana, su pestana o su acceso directo ---
function Es-Comunicador($h) { [Ayu.Ven]::Titulo($h) -match $RX_COM }
function Buscar-Pestana($h) {
    # recorre solo los mandos del navegador, sin entrar en la pagina (seria lento)
    $cola = New-Object System.Collections.Queue
    $cola.Enqueue(@([System.Windows.Automation.AutomationElement]::FromHandle($h), 0)); $n = 0
    while ($cola.Count -and $n -lt 600) {
        $el, $nivel = $cola.Dequeue()
        foreach ($c in $el.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)) {
            $n++
            try {
                $tipo = $c.Current.ControlType
                if ($tipo -eq [System.Windows.Automation.ControlType]::Document) { continue }
                if ($tipo -eq [System.Windows.Automation.ControlType]::TabItem) {
                    if ($c.Current.Name -match $RX_COM) { return $c }
                    continue
                }
                if ($nivel -lt 14) { $cola.Enqueue(@($c, ($nivel + 1))) }
            } catch { }
        }
    }
    return $null
}
function Volver-Pestana {
    foreach ($v in [Ayu.Ven]::Lista()) {
        $n = ''; try { $n = (Get-Process -Id $v.Pid -ErrorAction Stop).ProcessName } catch { }
        if ($n -notmatch $RX_NAV) { continue }
        for ($i = 0; $i -lt 2; $i++) {
            try {
                $p = Buscar-Pestana $v.H
                if ($p) {
                    [void][Ayu.Ven]::Activar($v.H); $pat = $null
                    if ($p.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$pat)) { $pat.Select() }
                    elseif ($p.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pat)) { $pat.Invoke() }
                    for ($k = 0; $k -lt 15; $k++) { if (Es-Comunicador $v.H) { return $true }; Start-Sleep -Milliseconds 100 }
                }
            } catch { Registrar ('Pestana: ' + $_.Exception.Message) }
            # con un video a pantalla completa no se ven las pestanas: Escape la quita
            if ($i -or [Ayu.Ven]::GetForegroundWindow() -ne $v.H) { break }
            [System.Windows.Forms.SendKeys]::SendWait('{ESC}'); Start-Sleep -Milliseconds 700
        }
    }
    return $false
}
function Buscar-Acceso {
    # el icono de la aplicacion instalada
    foreach ($d in 'Programs', 'Startup', 'DesktopDirectory') {
        $l = Get-ChildItem ([Environment]::GetFolderPath($d)) -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -match $RX_COM } | Select-Object -First 1
        if ($l) { return $l.FullName }
    }
    return ''
}
function Leer-Conocido {
    # como volver a abrirlo si esta cerrado: con el mismo navegador, que es donde estan sus ajustes
    $c = @{ exe = ''; web = '' }
    try { $x = [IO.File]::ReadAllLines((Join-Path $CARPETA 'comunicador.txt')); if ($x.Count -ge 2) { $c.exe = $x[0]; $c.web = $x[1] } } catch { }
    $c.acceso = Buscar-Acceso
    $script:Conocido = $c
}
function Apuntar-Comunicador($h) {
    try {
        $p = Get-Process -Id ([Ayu.Ven]::Proceso($h)) -ErrorAction Stop
        if ($p.ProcessName -notmatch $RX_NAV) { return }
        $web = $WEB_COM; if ([Ayu.Ven]::Titulo($h) -match 'Comunicador ELA') { $web += 'general/' }
        if ($script:Conocido.exe -eq $p.Path -and $script:Conocido.web -eq $web) { return }
        $script:Conocido.exe = $p.Path; $script:Conocido.web = $web
        [IO.File]::WriteAllLines((Join-Path $CARPETA 'comunicador.txt'), [string[]]@($p.Path, $web))
    } catch { }
}
function Abrir-Comunicador {
    Leer-Conocido; $c = $script:Conocido
    if ($c.acceso) { Start-Process $c.acceso }
    elseif ($c.exe -and (Test-Path $c.exe)) { Start-Process $c.exe -ArgumentList $c.web }
    else { return $false }
    return $true
}
function Pausar-Videos {
    # para que un video que se queda detras no tape su voz
    $n = 0
    try {
        [void][Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
        $g = Esperar-WinRT ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) 2000
        foreach ($x in $g.GetSessions()) {
            if ("$($x.GetPlaybackInfo().PlaybackStatus)" -eq 'Playing') { [void](Esperar-WinRT ($x.TryPauseAsync()) ([bool]) 1500); $n++; Registrar 'Volver: video en pausa' }
        }
    } catch { Registrar ('Pausar: ' + $_.Exception.Message) }
    if (-not $n) { [Ayu.Ven]::PararMusica() }
}
function Buscar-Tapa {
    # la ventana que ocupa la mayor parte de la pantalla sin ser el comunicador, o cero.
    # Deja en $script:Tapado si el comunicador no se ve bien.
    $z = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $tapan = @()
    foreach ($q in @(0.5, 0.5), @(0.25, 0.4), @(0.75, 0.4), @(0.25, 0.75), @(0.75, 0.75)) {
        $x = [Ayu.Ven]::EnPunto($z.X + $z.Width * $q[0], $z.Y + $z.Height * $q[1])
        if ($x -eq [IntPtr]::Zero -or (Es-Comunicador $x) -or ($script:Boton -and $x -eq $script:Boton.Handle)) { continue }
        $tapan += $x
    }
    $script:Tapado = $false
    if ($tapan.Count -lt 3) { return [IntPtr]::Zero }
    $x = ($tapan | Group-Object | Sort-Object Count -Descending | Select-Object -First 1).Group[0]
    $n = ''; try { $n = (Get-Process -Id ([Ayu.Ven]::Proceso($x)) -ErrorAction Stop).ProcessName } catch { }
    if ($n -match $RX_OJOS) { return [IntPtr]::Zero }
    $script:Tapado = $true
    if ($n -eq 'explorer') { return [IntPtr]::Zero }   # el escritorio no se minimiza
    return $x
}
function Destapar-Comunicador($com) {
    # una ventana «siempre encima» puede seguir tapandolo aunque ya este activo
    for ($i = 0; $i -lt 4; $i++) {
        $x = Buscar-Tapa
        if ($x -eq [IntPtr]::Zero) {
            # nada lo tapa, pero su ventana es pequena: se agranda
            if ($script:Tapado -and $com) { [Ayu.Ven]::Maximizar($com) }
            return
        }
        [Ayu.Ven]::Minimizar($x); Start-Sleep -Milliseconds 300
    }
}
function Sin-Ojos {
    # elige con la camara y la camara no le ve: no podria volver, asi que se vuelve solo.
    # No si alguien esta usando el raton, la pantalla o el teclado.
    if ($S.camara -eq 'no' -or -not $script:Boton -or $script:EsperaAbrir -gt (Get-Date)) { return $false }
    $quieto = [Ayu.Ven]::Inactivo(); $ya = Get-Date
    foreach ($x in @($S.ojosEn, $SIN_CAMARA, 'la camara no funciona'), @($S.ojosVe, $SIN_CARA, 'la camara no ve la cara')) {
        $desde = $x[0]; foreach ($o in $script:BotonDesde, $script:UltSolo) { if ($o -gt $desde) { $desde = $o } }
        if ($quieto -gt $x[1] -and ($ya - $desde).TotalSeconds -gt $x[1]) { $script:UltSolo = $ya; Registrar ('Vuelve solo: ' + $x[2]); return $true }
    }
    return $false
}
function Volver-Ahora {
    $script:PedirVolver = $false
    Texto-Boton 'Volviendo…'
    $wa = Ventana-WA; $deWA = $wa -ne [IntPtr]::Zero -and (Esta-Delante $wa)
    $como = ''
    $com = Buscar-Ventana $RX_COM
    if ($com -ne [IntPtr]::Zero) {
        if ($deWA) { [Ayu.Ven]::Minimizar($wa) }
        for ($i = 0; $i -lt 3 -and -not $como; $i++) { 
            if ([Ayu.Ven]::Activar($com)) { $como = 'ventana' }
            else { $x = [Ayu.Ven]::GetForegroundWindow(); if ($x -ne $com) { [Ayu.Ven]::Minimizar($x) } }   # algo no se deja quitar de delante
        }
    }
    elseif (Volver-Pestana) { $como = 'pestana'; if ($deWA) { [Ayu.Ven]::Minimizar($wa); [void][Ayu.Ven]::Activar((Buscar-Ventana $RX_COM)) } }
    if ($como) {
        $com = Buscar-Ventana $RX_COM; if ($com -ne [IntPtr]::Zero) { Destapar-Comunicador $com }
        $script:Chat = $null; $script:Tapado = $false
        # el boton se queda un momento tapando su sitio: una segunda pulsacion no toca nada del comunicador
        $script:QuitarEn = (Get-Date).AddMilliseconds(1500)
        if (-not $deWA) { Pausar-Videos }
    }
    elseif ($com -eq [IntPtr]::Zero -and (Abrir-Comunicador)) {
        # puede tardar: mientras tanto otra pulsacion no abre otro
        $como = 'abierto'; $script:EsperaAbrir = (Get-Date).AddSeconds(20); Texto-Boton 'Abriendo…'
        Pausar-Videos
    }
    else { $como = 'NO'; Texto-Boton ([char]0x2190 + ' Volver') }
    Registrar "Volver: $como"
}
function Despertar-Sonido {
    # el navegador deja el comunicador mudo hasta que alguien toca la pantalla o una tecla. Quien elige con la
    # camara no toca nada: si el comunicador avisa de que esta mudo, se pulsa F24, que solo sirve para eso
    # y solo unas pocas veces: cada pulsacion cuenta como uso de la tablet y no deja que otra ventana se ponga delante
    $ya = Get-Date; $del = [Ayu.Ven]::GetForegroundWindow()
    if (-not $S.mudo -or [Ayu.Ven]::IsIconic($del) -or -not (Es-Comunicador $del)) { $script:Despertares = 0; return }
    if ($script:Despertares -ge 4 -or ($ya - $script:UltDespierta).TotalSeconds -lt 2) { return }
    $script:UltDespierta = $ya; $script:Despertares++
    [Ayu.Ven]::Despertar()
}
function Vigilar-Boton {
    $ya = Get-Date
    Despertar-Sonido
    if ($S.pedirVolver) {
        # ha vuelto con los ojos. Si el comunicador ya esta delante no se toca nada
        $S.pedirVolver = $false
        if ($script:Boton -or -not (Es-Comunicador ([Ayu.Ven]::GetForegroundWindow()))) { Registrar 'Volver con los ojos'; $script:PedirVolver = $true }
    }
    elseif (Sin-Ojos) { $script:PedirVolver = $true }
    if ($script:QuitarEn) { if ($ya -ge $script:QuitarEn) { Quitar-Boton }; return }
    if ($script:EsperaAbrir -gt $ya) {
        $script:PedirVolver = $false
        # el navegador puede abrirse detras de lo que hay delante
        if (($ya - $script:UltEncima).TotalMilliseconds -ge 500) {
            $script:UltEncima = $ya; $com = Buscar-Ventana $RX_COM
            if ($com -ne [IntPtr]::Zero -and [Ayu.Ven]::Activar($com)) { Destapar-Comunicador $com }
        }
    }
    elseif ($script:EsperaAbrir -ne [DateTime]::MinValue) { $script:EsperaAbrir = [DateTime]::MinValue; Texto-Boton ([char]0x2190 + ' Volver') }
    if ($script:PedirVolver) { Volver-Ahora; return }
    if ($script:Chat) {
        $lleva = ($ya - $script:Chat.desde).TotalSeconds
        if ($lleva -gt $VOLVER_SOLO -and [Ayu.Ven]::Inactivo() -gt $VOLVER_SOLO) { Volver-Ahora; return }
        if ($lleva -lt 3) { return }
    }
    $del = [Ayu.Ven]::GetForegroundWindow()
    # si Windows no tiene ninguna ventana activa ($del a cero), tambien hace falta el boton
    $cambia = $del -ne $script:UltDelante; $script:UltDelante = $del
    if ((Es-Comunicador $del) -or (Es-Comunicador ([Ayu.Ven]::Principal($del)))) {
        if ($cambia -or -not $script:Conocido.exe) { Apuntar-Comunicador $del }
        # activo no es lo mismo que visible: algo «siempre encima» puede estar tapandolo
        if (($ya - $script:UltTapa).TotalSeconds -ge 1) { $script:UltTapa = $ya; [void](Buscar-Tapa); if ([Ayu.Ven]::IsIconic($del)) { $script:Tapado = $true } }
        if (-not $script:Tapado) {
            $script:Fuera = $null; $script:EsperaAbrir = [DateTime]::MinValue
            if ($script:Boton) { Quitar-Boton }
            return
        }
    }
    if ($script:Boton) {
        $r = Sitio-Boton $S.volver
        if ($script:Boton.Bounds -ne $r) { $c = $script:Chat; Quitar-Boton; Poner-Boton; $script:Chat = $c }   # otra esquina o tablet girada
        elseif ($cambia -or ($ya - $script:UltEncima).TotalSeconds -ge 1) {
            # si otra ventana lo tapa, vuelve a ponerse encima
            $script:UltEncima = $ya
            if ($cambia -or [Ayu.Ven]::EnPunto($r.X + $r.Width / 2, $r.Y + $r.Height / 2) -ne $script:Boton.Handle) { [Ayu.Ven]::Encima($script:Boton.Handle) }
        }
        return
    }
    if (-not $script:Fuera) { $script:Fuera = $ya }
    if (($ya - $script:Fuera).TotalMilliseconds -lt 700) { return }   # un cambio de un instante no cuenta
    if (-not $script:Conocido.exe -and -not $script:Conocido.acceso) {
        # recien instalado: quiza el comunicador esta abierto detras y aun no se ha apuntado
        if (($ya - $script:UltTapa).TotalSeconds -lt 1) { return }
        $script:UltTapa = $ya; $com = Buscar-Ventana $RX_COM
        if ($com -ne [IntPtr]::Zero) { Apuntar-Comunicador $com }
        if (-not $script:Conocido.exe) { return }   # aun no se ha usado el comunicador: no hay adonde volver
    }
    $r = Sitio-Boton $S.volver
    if ($script:OjosDe -ne $del) {
        $script:OjosDe = $del
        $n = ''; try { $n = (Get-Process -Id ([Ayu.Ven]::Proceso($del)) -ErrorAction Stop).ProcessName } catch { }
        $script:EsOjos = $n -match $RX_OJOS
    }
    # la barra del lector de ojos puede ponerse delante con el comunicador a la vista: ahi no hace falta
    if ($script:EsOjos -and (Es-Comunicador ([Ayu.Ven]::EnPunto($r.X + $r.Width / 2, $r.Y + $r.Height / 2)))) { return }
    Poner-Boton
}
function Abrir-WhatsApp($com) {
    # abre WhatsApp y lo deja minimizado, para que lleguen los avisos
    if (-not (Hay-WhatsApp) -or (Ventana-WA) -eq [IntPtr]::Zero) {
        Abrir-Enlace 'whatsapp:'
        $fin = (Get-Date).AddSeconds(30)
        do { Start-Sleep -Milliseconds 500 } while ((Ventana-WA) -eq [IntPtr]::Zero -and (Get-Date) -lt $fin)
        Start-Sleep -Seconds 2
    }
    $ok = (Ventana-WA) -ne [IntPtr]::Zero
    Volver-Comunicador $com
    if ($ok) { return @('hecho', '') } else { return @('fallo', 'no_abre') }
}

$script:AbreWA = $null
function Vigilar-ArranqueWA {
    # WhatsApp recien abierto al arrancar: se minimiza y queda delante lo que habia
    if (-not $script:AbreWA) { return }
    $a = $script:AbreWA; $h = Ventana-WA
    if ($h -ne [IntPtr]::Zero) {
        if (-not $a.visto) { $a.visto = Get-Date; return }
        if (((Get-Date) - $a.visto).TotalSeconds -lt 2) { return }   # deja que termine de abrirse
        $script:AbreWA = $null; $estaba = Esta-Delante $h
        if ($script:Chat) { return }   # ya lo esta usando
        [Ayu.Ven]::Minimizar($h)
        if ($estaba -and $a.delante -ne [IntPtr]::Zero -and -not [Ayu.Ven]::IsIconic($a.delante)) { [void][Ayu.Ven]::Activar($a.delante) }
    }
    elseif ((Get-Date) -gt $a.fin) { $script:AbreWA = $null }
}

# ---------- mensajes que llegan: avisos de Windows ----------
$script:Oyente = $null; $script:Vistos = @{}
function Esperar-WinRT($op, $tipo, [int]$ms = 8000) {
    $m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    $tarea = $m.MakeGenericMethod($tipo).Invoke($null, @($op))
    if (-not $tarea.Wait($ms)) { throw 'Windows no contesta' }
    return $tarea.Result
}
function Preparar-Avisos {
    try {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        [void][Windows.UI.Notifications.Management.UserNotificationListener, Windows.UI.Notifications.Management, ContentType = WindowsRuntime]
        [void][Windows.UI.Notifications.UserNotification, Windows.UI.Notifications, ContentType = WindowsRuntime]
        $o = [Windows.UI.Notifications.Management.UserNotificationListener]::Current
        $r = Esperar-WinRT ($o.RequestAccessAsync()) ([Windows.UI.Notifications.Management.UserNotificationListenerAccessStatus])
        if ("$r" -eq 'Allowed') { $script:Oyente = $o; $S.avisos = 'permitido' } else { $S.avisos = 'denegado' }
    } catch { $S.avisos = 'error'; Registrar ('Avisos: ' + $_.Exception.Message) }
}
function Leer-Avisos {
    # lista de @{ id; app; hora (ms); textos }
    $tipo = [System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]
    $lista = Esperar-WinRT ($script:Oyente.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)) $tipo
    foreach ($n in $lista) {
        if ($script:Vistos.ContainsKey("$($n.Id)|$($n.CreationTime.Ticks)")) { continue }
        $app = ''
        try { $app = [string]$n.AppInfo.AppUserModelId } catch { }
        try { $app += ' ' + [string]$n.AppInfo.DisplayInfo.DisplayName } catch { }
        $txt = @()
        try { $txt = @($n.Notification.Visual.Bindings | ForEach-Object { $_.GetTextElements() } | ForEach-Object { [string]$_.Text }) } catch { }
        @{ id = "$($n.Id)|$($n.CreationTime.Ticks)"; app = $app.Trim(); hora = $n.CreationTime.ToUnixTimeMilliseconds(); textos = $txt }
    }
}
function Recoger-Avisos {
    try { $lista = @(Leer-Avisos) } catch { $S.avisos = 'error'; Registrar ('Leer avisos: ' + $_.Exception.Message); $script:Oyente = $null; return }
    foreach ($a in ($lista | Sort-Object { $_.hora })) {
        $script:Vistos[$a.id] = $a.hora
        if (-not $a.app) { Registrar 'Aviso de una app sin identificar: no se muestra'; continue }
        if ($a.app -notmatch 'WhatsApp') { continue }
        $t = @($a.textos | ForEach-Object { ($_ -replace '[\u200b-\u200f\u202a-\u202e\u2066-\u2069]', '').Trim() } | Where-Object { $_ })
        while ($t.Count -gt 1 -and $t[-1] -match '^(WhatsApp( Beta)?|web\.whatsapp\.com)$') { $t = @($t[0..($t.Count - 2)]) }
        if ($t.Count -lt 2 -or $t[0] -match '^WhatsApp( Beta)?$') { continue }   # avisos de la propia app («Buscando mensajes…»)
        $S.n = $S.n + 1
        [void]$S.mensajes.Add(@{ n = $S.n; k = $a.id; de = $t[0]; texto = ($t[1..($t.Count - 1)] -join "`n"); t = $a.hora })
        while ($S.mensajes.Count -gt 60) { $S.mensajes.RemoveAt(0) }
    }
    if ($script:Vistos.Count -gt 3000) { # olvida los de hace mas de una semana
        $lim = [DateTimeOffset]::Now.AddDays(-7).ToUnixTimeMilliseconds()
        foreach ($k in @($script:Vistos.Keys)) { if ($script:Vistos[$k] -lt $lim) { $script:Vistos.Remove($k) } }
    }
}

# ---------- trabajos ----------
function Hacer-Trabajo($t) {
    $script:AbreWA = $null
    $com = [Ayu.Ven]::GetForegroundWindow()
    if ($com -ne (Buscar-Ventana $RX_COM)) { $com = [IntPtr]::Zero }
    $r = @('duda', '')
    try {
        if ($t.accion -eq 'chat') { $r = Ver-Chat $t $com }
        elseif ($t.accion -eq 'abrir') { Quitar-Boton; $r = Abrir-WhatsApp $com }
        else {
            Quitar-Boton
            try { $r = Enviar-Mensaje $t } finally { Volver-Comunicador $com }
        }
    } catch {
        Registrar ("Fallo en $($t.accion): " + $_.Exception.Message)
        if ($S.trabajos[$t.id].estado -eq 'enviando') { $r = @('duda', '') } else { $r = @('fallo', 'error') }
    }
    Poner-Trabajo $t.id $r[0] $r[1]
    Registrar ("$($t.accion): $($r[0]) $($r[1])")
}

function Bucle-Principal {
    $ultAv = [DateTime]::MinValue; $ultRev = [DateTime]::MinValue; $ultPrep = Get-Date; $volver = $S.volver; $camara = $S.camara
    while (-not $S.fin) {
        $S.latido = [DateTime]::UtcNow
        $t = $null
        if ($S.cola.TryDequeue([ref]$t)) { Hacer-Trabajo $t }
        [System.Windows.Forms.Application]::DoEvents()
        # un fallo del boton no puede parar los mensajes, ni al reves
        try { Vigilar-ArranqueWA } catch { $script:AbreWA = $null; Registrar ('Arranque: ' + $_.Exception.Message) }
        try { Vigilar-Boton } catch { Registrar ('Boton: ' + $_.Exception.Message); try { Quitar-Boton } catch { }; Start-Sleep -Milliseconds 500 }
        $S.fuera = [bool]$script:Boton -and -not $script:QuitarEn
        if ($S.camara -ne $camara) { $camara = $S.camara; if ($script:Boton) { $script:Boton.Controls[0].Invalidate() }; try { [IO.File]::WriteAllText((Join-Path $CARPETA 'camara.txt'), $camara) } catch { } }
        if ($S.volver -ne $volver) { $volver = $S.volver; try { [IO.File]::WriteAllText((Join-Path $CARPETA 'volver.txt'), $volver) } catch { } }
        $ya = Get-Date
        if (($ya - $ultAv).TotalSeconds -ge 1.5) {
            $ultAv = $ya
            if ($script:Oyente) { Recoger-Avisos }
            elseif (($ya - $ultPrep).TotalSeconds -ge 20) { $ultPrep = $ya; Preparar-Avisos }   # por si acaban de dar el permiso
        }
        if (($ya - $ultRev).TotalSeconds -ge 5) { $ultRev = $ya; $S.whatsapp = Hay-WhatsApp; if (-not (Esta-Vivo $MX_GUARDIAN)) { Arrancar 'Guardian' } }
        if ($S.error) { Registrar $S.error; break }
        Start-Sleep -Milliseconds 80
    }
}

# ---------- instalar ----------
function Orden-Ps([string]$resto) { '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $CARPETA 'ayudante.ps1') + '" ' + $resto }
function Arrancar([string]$modo) { Start-Process (Join-Path $PSHOME 'powershell.exe') -ArgumentList (Orden-Ps "-Modo $modo") -WindowStyle Hidden }
function Parar-Modo([string]$modo) {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*AyudanteComunicador\ayudante.ps1*-Modo $modo*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}
function Parar-Otros {
    # dos veces: se reviven el uno al otro
    1..2 | ForEach-Object { Parar-Modo 'Guardian'; Parar-Modo 'Servidor'; Start-Sleep -Milliseconds 300 }
}

# ---------- guardian: Antonio no puede quedarse sin el boton de volver ----------
$MX_SERVIDOR = 'Local\AyudanteComunicadorWhatsApp'; $MX_GUARDIAN = 'Local\AyudanteComunicadorGuardian'
$COLGADO = 180   # segundos sin dar una vuelta: mas que el envio mas lento
function Esta-Vivo([string]$nombre) {
    $m = $null
    if ([System.Threading.Mutex]::TryOpenExisting($nombre, [ref]$m)) { $m.Dispose(); return $true }
    return $false
}
function Vigilar-Servidor {
    $fallos = 0; $arranques = 0; $desde = [DateTime]::MinValue
    while ($true) {
        if (-not (Esta-Vivo $MX_SERVIDOR)) {
            # da tiempo a arrancar; si falla una y otra vez, espera mas entre intentos
            if (((Get-Date) - $desde).TotalSeconds -ge [Math]::Min(60, 10 + 5 * $arranques)) {
                if ($desde -ne [DateTime]::MinValue) { Registrar 'Guardian: el ayudante estaba cerrado, se arranca' }
                Arrancar 'Servidor'; $desde = Get-Date; $arranques++; $fallos = 0
            }
        }
        else {
            $e = Pedir '/mensajes'
            if ($e -and $e.latido -lt $COLGADO) { $fallos = 0; $arranques = 0; $desde = (Get-Date).AddSeconds(-60) }
            elseif (++$fallos -ge 15) { Registrar 'Guardian: el ayudante no contesta, se reinicia'; Parar-Modo 'Servidor'; $fallos = 0; $desde = (Get-Date).AddSeconds(-60) }
        }
        Start-Sleep -Seconds 2
    }
}
function Instalar {
    Add-Type -AssemblyName System.Windows.Forms
    try {
        $ps = Join-Path $PSHOME 'powershell.exe'
        Parar-Otros
        $base = "HKCU:\Software\Classes\$PROTO"
        New-Item -Path "$base\shell\open\command" -Force | Out-Null
        Set-ItemProperty -Path $base -Name '(default)' -Value 'URL:Ayudante WhatsApp del comunicador'
        Set-ItemProperty -Path $base -Name 'URL Protocol' -Value ''
        Set-ItemProperty -Path "$base\shell\open\command" -Name '(default)' -Value ('"' + $ps + '" ' + (Orden-Ps '-Modo Enlace -Url "%1"'))
        $l = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Ayudante WhatsApp comunicador.lnk'))
        $l.TargetPath = $ps; $l.Arguments = (Orden-Ps '-Modo Guardian'); $l.WindowStyle = 7; $l.Save()
        Arrancar 'Guardian'
        $ok = $false
        for ($i = 0; $i -lt 40 -and -not $ok; $i++) { Start-Sleep -Milliseconds 500; $e = Pedir '/mensajes'; $ok = $e -and $e.avisos -ne 'iniciando' }
        if (-not $ok) { throw 'el ayudante no ha arrancado. Mira registro.txt en ' + $CARPETA }
        $av = 'Leer mensajes: permitido.'
        if ($e.avisos -ne 'permitido') {
            $av = "FALTA UN PERMISO para leer los mensajes. Se abre ahora Windows: activa «Acceso a las notificaciones» (tambien para aplicaciones de escritorio)."
            Start-Process 'ms-settings:privacy-notifications'
        }
        [void][System.Windows.Forms.MessageBox]::Show("Ayudante instalado. Arranca solo al encender la tablet.`n`nEl botón azul «Volver» sale encima de cualquier programa cuando el comunicador no está delante.`n`n$av`n`nAhora, en el comunicador: Más opciones › Ajustes › Más ajustes › «Ayudante de WhatsApp» = Sí. Si el navegador pregunta por la red local o por aplicaciones de este dispositivo, pulsa Permitir.", 'Ayudante de WhatsApp')
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show('No se ha podido instalar: ' + $_.Exception.Message, 'Ayudante de WhatsApp')
        exit 1
    }
}
function Pedir([string]$ruta, $datos = $null) {
    try {
        $q = @{ Uri = "http://localhost:$PUERTO$ruta"; Headers = @{ Origin = $ORIGENES[0] }; UseBasicParsing = $true; TimeoutSec = 3 }
        if ($datos) { $q.Method = 'Post'; $q.ContentType = 'application/json; charset=utf-8'; $q.Body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $datos -Compress)) }
        return Invoke-RestMethod @q
    } catch { return $null }
}

# ---------- enlace antonio-wa:// (arranca el ayudante si estaba parado) ----------
function Leer-Enlace([string]$u) {
    if ($u -notmatch '^antonio-wa://(send|chat|abrir)/?(\?(.*))?$') { return $null }
    $accion = $Matches[1]; $q = @{}
    foreach ($par in ([string]$Matches[3]).Split('&')) { $i = $par.IndexOf('='); if ($i -gt 0) { $q[$par.Substring(0, $i)] = [Uri]::UnescapeDataString($par.Substring($i + 1)) } }
    $id = $q['id']; if (-not $id) { $id = [guid]::NewGuid().ToString('N') }
    $ruta = @{ send = '/enviar'; chat = '/chat'; abrir = '/abrir' }[$accion]
    return @{ ruta = $ruta; datos = @{ id = $id; phone = [string]$q['phone']; text = [string]$q['text'] } }
}
function Atender-Enlace([string]$u) {
    $e = Leer-Enlace $u
    if (-not $e) { return }
    if (-not (Pedir '/mensajes')) {
        Arrancar 'Guardian'
        for ($i = 0; $i -lt 40; $i++) { Start-Sleep -Milliseconds 500; if (Pedir '/mensajes') { break } }
    }
    try { Cargar-Windows; [void][Ayu.Ven]::AllowSetForegroundWindow(-1) } catch { }
    [void](Pedir $e.ruta $e.datos)
}

if ($env:AYUDANTE_PRUEBA) { return }   # las pruebas cargan solo las funciones
if ($Modo -eq 'Instalar') { Instalar }
elseif ($Modo -eq 'Enlace') { Atender-Enlace $Url }
elseif ($Modo -eq 'Guardian') {
    $unico = $false
    $mutex = New-Object System.Threading.Mutex $true, $MX_GUARDIAN, ([ref]$unico)
    if (-not $unico) { exit }
    Vigilar-Servidor
}
else {
    $unico = $false
    $mutex = New-Object System.Threading.Mutex $true, $MX_SERVIDOR, ([ref]$unico)
    if (-not $unico) { exit }
    try {
        Registrar "Arranca v$VERSION_AY"
        Cargar-Windows
        try { $v = [IO.File]::ReadAllText((Join-Path $CARPETA 'volver.txt')).Trim(); if ($v -match '^[ab][di]$') { $S.volver = $v } } catch { }
        try { $v = [IO.File]::ReadAllText((Join-Path $CARPETA 'camara.txt')).Trim(); if ($v -match '^(no|ojos|up)$') { $S.camara = $v } } catch { }
        Leer-Conocido
        Iniciar-Servidor
        Preparar-Avisos
        if (-not (Hay-WhatsApp)) {
            # sin esperar: el boton Volver tiene que estar listo cuanto antes
            $script:AbreWA = @{ delante = [Ayu.Ven]::GetForegroundWindow(); fin = (Get-Date).AddSeconds(60) }
            try { Abrir-Enlace 'whatsapp:' } catch { $script:AbreWA = $null; Registrar 'WhatsApp no esta instalado' }   # el boton funciona igual
        }
        Bucle-Principal
    } catch { Registrar ('Error grave: ' + $_.Exception.Message) }
    finally { $S.fin = $true; try { $S.listener.Stop() } catch { }; $mutex.ReleaseMutex(); [Environment]::Exit(0) }
}
