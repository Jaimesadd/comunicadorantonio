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
#  Habla con el comunicador por http://localhost:47813, solo dentro de esta
#  tablet y solo con la web del comunicador. No envia nada a otro sitio.
#
#  Registro de fallos: %LOCALAPPDATA%\AyudanteComunicador\registro.txt
#  (sin el texto de los mensajes).
# =====================================================================
param([string]$Modo = 'Servidor', [string]$Url = '')

$VERSION_AY = '2.0'
$PUERTO     = 47813
$ORIGENES   = @('https://jaimesadd.github.io')
$PROTO      = 'antonio-wa'
$CARPETA    = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'AyudanteComunicador'
$RX_WA      = '^(\(\d+\)\s*)?WhatsApp( Beta)?$'
$RX_COM     = 'Comunicador (de Antonio|ELA)'
$ESPERA_CHAT   = 45    # segundos: WhatsApp puede tardar mucho si estaba cerrado
$ESPERA_SALIDA = 5     # segundos que espera a que la casilla se vacie tras enviar
$VOLVER_SOLO   = 120   # segundos sin actividad en «Ver chat» para volver solo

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
                    $sal = @{ ok = $true; version = $S.version; sesion = $S.sesion; n = $S.n; whatsapp = $S.whatsapp; avisos = $S.avisos; mensajes = $lista }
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
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool on);
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LII i);
  [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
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

# ---------- ver el chat, con un boton grande para volver ----------
$script:Boton = $null
function Quitar-Boton { if ($script:Boton) { $script:Boton.Close(); $script:Boton.Dispose(); $script:Boton = $null } }
function Ver-Chat($t, $com) {
    Quitar-Boton
    Abrir-Enlace ('whatsapp://send?phone=' + $t.phone)
    $fin = (Get-Date).AddSeconds(30)
    do { Start-Sleep -Milliseconds 300; $h = Ventana-WA } while ($h -eq [IntPtr]::Zero -and (Get-Date) -lt $fin)
    if ($h -eq [IntPtr]::Zero) { Volver-Comunicador $com; return @('fallo', 'no_abre') }
    [void][Ayu.Ven]::Activar($h)
    $f = New-Object Ayu.BotonFlotante
    $f.FormBorderStyle = 'None'; $f.TopMost = $true; $f.ShowInTaskbar = $false; $f.StartPosition = 'Manual'; $f.AutoScaleMode = 'None'
    $zona = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $an = [int]($zona.Width * 0.30); $al = [int]($zona.Height * 0.18)
    $f.Size = New-Object System.Drawing.Size $an, $al
    # arriba a la derecha: abajo taparia la casilla de escribir
    $f.Location = New-Object System.Drawing.Point ($zona.Right - $an - 10), ($zona.Top + 60)
    $b = New-Object System.Windows.Forms.Button
    $b.Dock = 'Fill'; $b.FlatStyle = 'Flat'; $b.Text = 'Volver al comunicador'
    $b.BackColor = [System.Drawing.Color]::FromArgb(17, 17, 17); $b.ForeColor = [System.Drawing.Color]::White
    $b.Font = New-Object System.Drawing.Font 'Segoe UI', ([single]($al * 0.2)), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
    $f.Tag = $com
    $b.Add_Click({ $script:PedirVolver = $true })
    $f.Controls.Add($b); $f.Show()
    $script:Boton = $f; $script:BotonDesde = Get-Date
    return @('hecho', '')
}
$script:PedirVolver = $false
function Vigilar-Boton {
    if (-not $script:Boton) { return }
    $com = $script:Boton.Tag
    $lleva = ((Get-Date) - $script:BotonDesde).TotalSeconds
    if ($script:PedirVolver -or ([Ayu.Ven]::Inactivo() -gt $VOLVER_SOLO -and $lleva -gt $VOLVER_SOLO)) { $script:PedirVolver = $false; Quitar-Boton; Volver-Comunicador $com; return }
    $del = [Ayu.Ven]::GetForegroundWindow()
    if ($lleva -gt 3 -and $del -eq (Buscar-Ventana $RX_COM)) { Quitar-Boton }  # ya ha vuelto por su cuenta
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

# ---------- mensajes que llegan: avisos de Windows ----------
$script:Oyente = $null; $script:Vistos = @{}
function Esperar-WinRT($op, $tipo) {
    $m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    $tarea = $m.MakeGenericMethod($tipo).Invoke($null, @($op))
    if (-not $tarea.Wait(8000)) { throw 'Windows no contesta' }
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
    $com = [Ayu.Ven]::GetForegroundWindow()
    if ($com -ne (Buscar-Ventana $RX_COM)) { $com = [IntPtr]::Zero }
    $r = @('duda', '')
    try {
        if ($t.accion -eq 'chat') { $r = Ver-Chat $t $com }
        elseif ($t.accion -eq 'abrir') { $r = Abrir-WhatsApp $com }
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
    $ultAv = [DateTime]::MinValue; $ultRev = [DateTime]::MinValue; $ultPrep = Get-Date
    while (-not $S.fin) {
        $t = $null
        if ($S.cola.TryDequeue([ref]$t)) { Hacer-Trabajo $t }
        [System.Windows.Forms.Application]::DoEvents()
        Vigilar-Boton
        $ya = Get-Date
        if (($ya - $ultAv).TotalSeconds -ge 1.5) {
            $ultAv = $ya
            if ($script:Oyente) { Recoger-Avisos }
            elseif (($ya - $ultPrep).TotalSeconds -ge 20) { $ultPrep = $ya; Preparar-Avisos }   # por si acaban de dar el permiso
        }
        if (($ya - $ultRev).TotalSeconds -ge 5) { $ultRev = $ya; $S.whatsapp = Hay-WhatsApp }
        if ($S.error) { Registrar $S.error; break }
        Start-Sleep -Milliseconds 80
    }
}

# ---------- instalar ----------
function Orden-Ps([string]$resto) { '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $CARPETA 'ayudante.ps1') + '" ' + $resto }
function Parar-Otros {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*AyudanteComunicador\ayudante.ps1*-Modo Servidor*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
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
        $l.TargetPath = $ps; $l.Arguments = (Orden-Ps '-Modo Servidor'); $l.WindowStyle = 7; $l.Save()
        Start-Process $ps -ArgumentList (Orden-Ps '-Modo Servidor') -WindowStyle Hidden
        $ok = $false
        for ($i = 0; $i -lt 40 -and -not $ok; $i++) { Start-Sleep -Milliseconds 500; $e = Pedir '/mensajes'; $ok = $e -and $e.avisos -ne 'iniciando' }
        if (-not $ok) { throw 'el ayudante no ha arrancado. Mira registro.txt en ' + $CARPETA }
        $av = 'Leer mensajes: permitido.'
        if ($e.avisos -ne 'permitido') {
            $av = "FALTA UN PERMISO para leer los mensajes. Se abre ahora Windows: activa «Acceso a las notificaciones» (tambien para aplicaciones de escritorio)."
            Start-Process 'ms-settings:privacy-notifications'
        }
        [void][System.Windows.Forms.MessageBox]::Show("Ayudante instalado. Arranca solo al encender la tablet.`n`n$av`n`nAhora, en el comunicador: Más opciones › Ajustes › Más ajustes › «Ayudante de WhatsApp» = Sí. Si el navegador pregunta por la red local o por aplicaciones de este dispositivo, pulsa Permitir.", 'Ayudante de WhatsApp')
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
        Start-Process (Join-Path $PSHOME 'powershell.exe') -ArgumentList (Orden-Ps '-Modo Servidor') -WindowStyle Hidden
        for ($i = 0; $i -lt 40; $i++) { Start-Sleep -Milliseconds 500; if (Pedir '/mensajes') { break } }
    }
    try { Cargar-Windows; [void][Ayu.Ven]::AllowSetForegroundWindow(-1) } catch { }
    [void](Pedir $e.ruta $e.datos)
}

if ($env:AYUDANTE_PRUEBA) { return }   # las pruebas cargan solo las funciones
if ($Modo -eq 'Instalar') { Instalar }
elseif ($Modo -eq 'Enlace') { Atender-Enlace $Url }
else {
    $unico = $false
    $mutex = New-Object System.Threading.Mutex $true, 'Local\AyudanteComunicadorWhatsApp', ([ref]$unico)
    if (-not $unico) { exit }
    try {
        Registrar "Arranca v$VERSION_AY"
        Cargar-Windows
        Iniciar-Servidor
        Preparar-Avisos
        if (-not (Hay-WhatsApp)) { [void](Abrir-WhatsApp ([Ayu.Ven]::GetForegroundWindow())) }
        Bucle-Principal
    } catch { Registrar ('Error grave: ' + $_.Exception.Message) }
    finally { $S.fin = $true; try { $S.listener.Stop() } catch { }; $mutex.ReleaseMutex(); [Environment]::Exit(0) }
}
