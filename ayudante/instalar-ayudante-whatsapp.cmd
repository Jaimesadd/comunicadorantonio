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
#   - Llama: abre el chat, COMPRUEBA que es el de esa persona, pulsa llamar y
#     vuelve al comunicador. Tambien contesta y cuelga, sin tocar WhatsApp.
#   - Se vigila solo: si el ayudante se cierra o se cuelga, el guardian lo
#     vuelve a arrancar, y al reves. Si se cierran los dos, lo hace la reserva,
#     que es una tarea de Windows: si se cierra todo, Windows la abre otra vez
#     en un minuto.
#  Habla con el comunicador por http://localhost:47813, solo dentro de esta
#  tablet y solo con la web del comunicador. No envia nada a otro sitio.
#
#  Registro de fallos: %LOCALAPPDATA%\AyudanteComunicador\registro.txt
#  (sin el texto de los mensajes).
# =====================================================================
param([string]$Modo = 'Servidor', [string]$Url = '')

$VERSION_AY = '2.9'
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
$ESPERA_LEER  = 12    # segundos sin poder leer la casilla antes de comprobar con copiar y pegar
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
    registro = (Join-Path $CARPETA 'registro.txt')
    sesion   = [guid]::NewGuid().ToString('N')
    trabajos = [hashtable]::Synchronized(@{})
    cola     = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    mensajes = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    n        = 0
    whatsapp = $null
    avisos   = 'iniciando'
    fin      = $false
    error    = ''
    llamada  = @{ estado = 'nada'; n = 0; quien = ''; h = [IntPtr]::Zero; desde = 0; ventana = $false }
    colaLl   = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    quien    = $null   # quien llama, segun el aviso de Windows
    vigia    = Get-Date
    reabrir  = $false
    esperaLl = [DateTime]::MinValue   # cuando se ha pulsado llamar
    ocupado  = $false   # enviando o llamando: puede tardar mas en dar una vuelta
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
                    $sal = @{ ok = $true; version = $S.version; latido = [int]([DateTime]::UtcNow - $S.latido).TotalSeconds; ocupado = $S.ocupado; fuera = $S.fuera; sesion = $S.sesion; n = $S.n; whatsapp = $S.whatsapp; avisos = $S.avisos; mensajes = $lista
                        llamada = @{ estado = $S.llamada.estado; n = $S.llamada.n; quien = $S.llamada.quien; desde = $S.llamada.desde } }
                }
                elseif ($q.HttpMethod -eq 'POST' -and $ruta -eq '/volver') { $S.pedirVolver = $true; $sal = @{ ok = $true } }
                elseif ($q.HttpMethod -eq 'POST' -and $ruta -eq '/ojos') {
                    $S.ojosEn = Get-Date; if ($d.ve) { $S.ojosVe = $S.ojosEn }
                    $sal = @{ ok = $true }
                }
                elseif ($ruta -eq '/informe') {
                    # lo ultimo que ha hecho el ayudante, para poder arreglar fallos. No lleva mensajes ni telefonos
                    $l = @(Get-Content -LiteralPath $S.registro -Tail 150 -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object { ([string]$_) -replace '\d{9,}', '(numero)' })
                    $sal = @{ ok = $true; version = $S.version; texto = ($l -join "`n") }
                }
                elseif ($ruta -eq '/trabajo') {
                    $t = $S.trabajos[[string]$q.QueryString['id']]
                    if ($t) { $sal = @{ ok = $true; estado = $t.estado; motivo = $t.motivo } } else { $sal = @{ ok = $true; estado = 'desconocido'; motivo = '' } }
                }
                elseif ($q.HttpMethod -eq 'POST' -and @('/enviar', '/chat', '/abrir', '/llamar', '/verllamada', '/contestar', '/rechazar', '/colgar') -contains $ruta) {
                    $id = [string]$d.id; $tel = [string]$d.phone; $txt = [string]$d.text
                    if ($id -notmatch '^[\w-]{4,60}$' -or (@('/enviar', '/chat', '/llamar') -contains $ruta -and $tel -notmatch '^\d{9,15}$') -or ($ruta -eq '/enviar' -and $txt.Trim() -eq '')) { $p.StatusCode = 400 }
                    else {
                        # el mismo id nunca se hace dos veces: asi no se duplica un mensaje
                        if (-not $S.trabajos.ContainsKey($id)) {
                            $S.trabajos[$id] = @{ id = $id; estado = 'en_cola'; motivo = '' }
                            $o = @{ id = $id; accion = $ruta.Substring(1); phone = $tel; text = $txt; video = [bool]$d.video; n = [int]$d.n; hora = Get-Date }
                            # contestar y colgar van aparte: no esperan a que acabe un envio
                            if (@('/contestar', '/rechazar', '/colgar') -contains $ruta) { $S.colaLl.Enqueue($o) } else { $S.cola.Enqueue($o) }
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
 // el teclado tactil de Windows: saber si se ve y esconderlo
 [ComImport, Guid("5752238B-24F0-495A-82F1-2FD593056796"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface IPanel { void A(IntPtr h, IntPtr p, out uint c); void B(IntPtr h, IntPtr p, out uint c); void C(uint c); [PreserveSig] int Sitio(out Ven.RC r); }
 [ComImport, Guid("37c994e7-432b-4834-a2f7-dce1f13b834b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
 interface ITecla { void Cambiar(IntPtr h); }
 public static class Teclado {
  [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
  public static bool SeVe() { object o = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("D5120AA3-46BA-44C5-822D-CA8092C1FC72")));
   try { Ven.RC r; return ((IPanel)o).Sitio(out r) == 0 && r.b > r.t && r.r > r.l; } finally { Marshal.ReleaseComObject(o); } }
  public static void Cambiar() { object o = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("4ce576fa-83dc-4F88-951c-9d0782b4e376")));
   try { ((ITecla)o).Cambiar(GetDesktopWindow()); } finally { Marshal.ReleaseComObject(o); } }
 }
 public static class Ven {
  [StructLayout(LayoutKind.Sequential)] public struct RC { public int l; public int t; public int r; public int b; }
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, EnumP f, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern bool GetCursorPos(out PT p);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
  public static List<IntPtr> Paginas(IntPtr h) { // la pagina web que WhatsApp lleva dentro
   var r = new List<IntPtr>(); EnumChildWindows(h, delegate(IntPtr c, IntPtr l) { var s = new StringBuilder(100); GetClassName(c, s, 100); if (s.ToString().StartsWith("Chrome_")) r.Add(c); return true; }, IntPtr.Zero); return r; }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RC r);
  public static bool PincharFlecha(IntPtr h) { // la flecha de enviar, al final de la casilla. Solo con el texto ya comprobado
   RC r; if (!GetWindowRect(h, out r)) return false;
   return Pinchar(h, r.r - Math.Max(34, (int)((r.r - r.l) * 0.025)), r.b - Math.Max(34, (int)((r.b - r.t) * 0.042))); }
  public static bool PincharCasilla(IntPtr h) { // donde WhatsApp tiene siempre la casilla de escribir: abajo, en la parte del chat
   RC r; if (!GetWindowRect(h, out r)) return false;
   return Pinchar(h, r.l + (int)((r.r - r.l) * 0.68), r.b - Math.Max(34, (int)((r.b - r.t) * 0.042))); }
  // iconos de la cabecera del chat (arriba a la derecha), sacados de una foto de esa parte: centros, de derecha a izquierda
  public static List<System.Drawing.Point> Iconos(IntPtr h, double e) {
   var sal = new List<System.Drawing.Point>(); RC r; if (!GetWindowRect(h, out r)) return sal;
   int an = Math.Min((int)(290 * e), (r.r - r.l) / 2), x0 = r.r - an - (int)(8 * e), y0 = r.t + (int)(36 * e), al = (int)(84 * e), c = Math.Max(1, (int)Math.Round(2 * e));
   int[] px; int paso;
   using (var b = new System.Drawing.Bitmap(an, al, System.Drawing.Imaging.PixelFormat.Format32bppRgb)) {
    using (var g = System.Drawing.Graphics.FromImage(b)) g.CopyFromScreen(x0, y0, 0, 0, b.Size);
    var d = b.LockBits(new System.Drawing.Rectangle(0, 0, an, al), System.Drawing.Imaging.ImageLockMode.ReadOnly, b.PixelFormat);
    paso = d.Stride / 4; px = new int[paso * al]; Marshal.Copy(d.Scan0, px, 0, px.Length); b.UnlockBits(d); }
   int W = an / c, H = al / c; var m = new bool[W, H];
   for (int j = 0; j < H; j++) { // el fondo se mira en cada linea: la cabecera y la conversacion no son del mismo color
    var cu = new Dictionary<int, int>(); int fondo = 0, mas = 0;
    for (int x = 0; x < an; x++) { int v = px[j * c * paso + x] & 0xF8F8F8, n; cu.TryGetValue(v, out n); cu[v] = ++n; if (n > mas) { mas = n; fondo = v; } }
    for (int i = 0; i < W; i++) for (int k = 0; k < c * c && !m[i, j]; k++) { int v = px[(j * c + k / c) * paso + i * c + k % c];
     if (Math.Abs((v >> 16 & 255) - (fondo >> 16 & 255)) + Math.Abs((v >> 8 & 255) - (fondo >> 8 & 255)) + Math.Abs((v & 255) - (fondo & 255)) > 110) m[i, j] = true; } }
   var cajas = new List<int[]>();
   for (int i = 0; i < W; i++) for (int j = 0; j < H; j++) { if (!m[i, j]) continue;
    int a = i, b2 = i, t = j, f = j; var q = new Queue<int>(); q.Enqueue(i * H + j); m[i, j] = false;
    while (q.Count > 0) { int z = q.Dequeue(), zi = z / H, zj = z % H; a = Math.Min(a, zi); b2 = Math.Max(b2, zi); t = Math.Min(t, zj); f = Math.Max(f, zj);
     for (int u = Math.Max(0, zi - 2); u <= Math.Min(W - 1, zi + 2); u++) for (int w = Math.Max(0, zj - 2); w <= Math.Min(H - 1, zj + 2); w++) if (m[u, w]) { m[u, w] = false; q.Enqueue(u * H + w); } }
    int ca = b2 - a + 1, cf = f - t + 1; if (ca >= 1 && ca <= 24 && cf >= 3 && cf <= 16) cajas.Add(new int[] { a, b2, t, f }); }
   // la fila: la primera, de arriba abajo, con dos iconos o mas y uno cerca del borde derecho
   cajas.Sort(delegate(int[] p, int[] q) { return (p[2] + p[3]).CompareTo(q[2] + q[3]); });
   foreach (var o in cajas) { if (o[3] - o[2] < 5) continue; var fila = cajas.FindAll(delegate(int[] q) { return Math.Abs(q[2] + q[3] - o[2] - o[3]) <= 8; });
    fila.Sort(delegate(int[] p, int[] q) { return q[1].CompareTo(p[1]); });
    if (fila.Count < 2 || (W - fila[0][1]) * c > 80 * e) continue;
    foreach (var q in fila) sal.Add(new System.Drawing.Point(x0 + (q[0] + q[1] + 1) * c / 2, y0 + (q[2] + q[3] + 1) * c / 2));
    break; }
   return sal; }
  // con la pantalla ampliada (la Surface va al 200 %), Windows engana sobre los sitios a los programas que no avisan de que saben de ello:
  // las fotos y los clics irian a otro punto
  [DllImport("shcore.dll")] static extern int SetProcessDpiAwareness(int v);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
  [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int t, out uint x, out uint y);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(PT p, uint f);
  public static void Nitido() { try { if (SetProcessDpiAwareness(2) != 0) SetProcessDPIAware(); } catch { try { SetProcessDPIAware(); } catch { } } try { SetThreadDpiAwarenessContext(new IntPtr(-3)); } catch { } }
  public static double Escala() { try { uint x, y; if (GetDpiForMonitor(MonitorFromPoint(new PT(), 1), 0, out x, out y) == 0 && x > 0) return x / 96.0; } catch { } return 1; }
  public static RC Sitio(IntPtr h) { RC r; GetWindowRect(h, out r); return r; }
  public static bool Pinchar(IntPtr h, int x, int y) { // clic de raton, solo si en ese punto esta esa ventana
   if (GetForegroundWindow() != h || EnPunto(x, y) != h) return false;
   PT a; GetCursorPos(out a); SetCursorPos(x, y); System.Threading.Thread.Sleep(60);
   mouse_event(2, 0, 0, 0, UIntPtr.Zero); mouse_event(4, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60); SetCursorPos(a.x, a.y); return true; }
  public static bool PincharDe(IntPtr h, int x, int y) { // igual, pero vale cualquier ventana del mismo programa: el menu de llamar puede ser una aparte
   uint p = Proceso(h); if (Proceso(GetForegroundWindow()) != p || Proceso(EnPunto(x, y)) != p) return false;
   PT a; GetCursorPos(out a); SetCursorPos(x, y); System.Threading.Thread.Sleep(60);
   mouse_event(2, 0, 0, 0, UIntPtr.Zero); mouse_event(4, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60); SetCursorPos(a.x, a.y); return true; }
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
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr a, IntPtr b);
  [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
  public static bool EsEncima(IntPtr h) { return (GetWindowLong(h, -20) & 8) != 0; }
  public static void NoEncima(IntPtr h) { SetWindowPos(h, new IntPtr(-2), 0, 0, 0, 0, 0x13); }
  public static void Cerrar(IntPtr h) { PostMessage(h, 0x10, IntPtr.Zero, IntPtr.Zero); }
  public static bool Existe(IntPtr h) { return IsWindow(h) && IsWindowVisible(h); }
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
  public static void Restaurar(IntPtr h) { ShowWindow(h, 9); }
  public static void Minimizar(IntPtr h) { ShowWindow(h, 6); }
  public static double Inactivo() { var i = new LII(); i.cb = 8; GetLastInputInfo(ref i); return unchecked((uint)Environment.TickCount - i.t) / 1000.0; }
 }
}
'@
    }
    [Ayu.Ven]::Nitido()
}
function Buscar-Ventana([string]$rx, [switch]$App) {
    foreach ($v in [Ayu.Ven]::Lista()) {
        $t = $v.Titulo -replace '[\u200b-\u200f\u202a-\u202e]', ''   # WhatsApp mete marcas invisibles en el titulo
        if ($t -notmatch $rx) { continue }
        if ($App) {
            if ($v.H -eq $S.llamada.h) { continue }   # la ventana de la llamada no es la de los chats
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
    Quitar-Teclado
}
function Quitar-Teclado {
    # el teclado de Windows sale solo al escribir en WhatsApp y puede quedarse tapando el comunicador
    try {
        for ($i = 0; $i -lt 6; $i++) { if (-not [Ayu.Teclado]::SeVe()) { return }; Start-Sleep -Milliseconds 150 }   # suele irse solo
        [Ayu.Teclado]::Cambiar(); Registrar 'Teclado de Windows: se esconde'
    } catch { }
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
    $l = $raiz.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
    if ($l.Count -eq 0) {   # segun la version, la pagina de WhatsApp no cuelga de su ventana: se le pregunta a ella
        foreach ($p in [Ayu.Ven]::Paginas($h)) {
            try { $x = [System.Windows.Automation.AutomationElement]::FromHandle($p).FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond); if ($x.Count) { return $x } } catch { }
        }
    }
    return $l
}
function Leer-Cajas($h) {
    # devuelve las casillas de escribir con su texto
    $sal = @()
    try {
        foreach ($e in (Buscar-Tipo $h ([System.Windows.Automation.ControlType]::Edit))) {
            $t = ''; $t2 = ''; $pat = $null
            try {
                if ($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$pat)) { $t = $pat.Current.Value }
                if ($e.TryGetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern, [ref]$pat)) { $t2 = $pat.DocumentRange.GetText(5000) }
                if (-not $t) { $t = $t2 }
            } catch { continue }
            $n = ''; try { $n = [string]$e.Current.Name } catch { }
            $sal += @{ el = $e; texto = [string]$t; texto2 = [string]$t2; nombre = $n }
        }
    } catch { }
    return $sal   # quien la usa la mete en @( )
}
function Boton-Enviar($h) {
    try {
        foreach ($b in (Buscar-Tipo $h ([System.Windows.Automation.ControlType]::Button))) {
            if ((Limpiar-Nombre ([string]$b.Current.Name)) -match '^(Enviar|Send)( (el )?mensaje| message)?$' -and $b.Current.IsEnabled) { return $b }
        }
    } catch { }
    return $null
}
function Pulsar-BotonEnviar($h) {
    $b = Boton-Enviar $h; $pat = $null
    try { if ($b -and $b.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pat)) { $pat.Invoke(); return $true } } catch { }
    return $false
}
function Pinchar-El($h, $el) {
    try {
        if (-not [Ayu.Ven]::Activar($h)) { return $false }
        $r = $el.Current.BoundingRectangle
        if ($r.IsEmpty) { return $false }
        if ($script:Boton) { $script:Boton.Visible = $false }   # que «Volver» no este justo encima
        return [Ayu.Ven]::Pinchar($h, [int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2))
    } catch { return $false } finally { if ($script:Boton) { $script:Boton.Visible = $true } }
}
function Pulsar-RatonEnviar($h) { $b = Boton-Enviar $h; if ($b) { return (Pinchar-El $h $b) }; return $false }
function Pinchar-Casilla($h) {
    Quitar-Teclado
    if ($script:Boton) { $script:Boton.Visible = $false }
    try { [void][Ayu.Ven]::PincharCasilla($h) } finally { if ($script:Boton) { $script:Boton.Visible = $true } }
}
function Pinchar-Flecha($h) {
    if ($script:Boton) { $script:Boton.Visible = $false }
    try { return [Ayu.Ven]::PincharFlecha($h) } finally { if ($script:Boton) { $script:Boton.Visible = $true } }
}
function Pulsar-Intro($h, $caja) {
    # Intro solo si WhatsApp esta delante y el cursor esta en la casilla
    try {
        if (-not [Ayu.Ven]::Activar($h)) { Registrar 'Intro: WhatsApp no pasa delante'; return $false }
        $foco = $false
        for ($i = 0; $i -lt 12 -and -not $foco; $i++) {
            if ($i % 4 -eq 0) { try { $caja.el.SetFocus() } catch { } }
            if ($i -eq 8) { [void](Pinchar-El $h $caja.el) }
            Start-Sleep -Milliseconds 150
            $foco = $caja.el.Current.HasKeyboardFocus
        }
        if (-not (Esta-Delante $h) -or -not $foco) { Registrar "Intro: no se pulsa (delante=$(Esta-Delante $h) foco=$foco)"; return $false }
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
        return $true
    } catch { Registrar ('Intro: ' + $_.Exception.Message); return $false }
}

# ---------- si WhatsApp no deja leer su casilla: se comprueba copiando lo que hay escrito ----------
function Teclas($h, [string]$k) {
    if (-not (Esta-Delante $h)) { throw 'WhatsApp no esta delante' }
    [System.Windows.Forms.SendKeys]::SendWait($k); Start-Sleep -Milliseconds 90
}
function Copiar-Casilla($h) {
    # lo que hay escrito donde esta el cursor; '' si no hay nada
    $nada = 'nada-' + [guid]::NewGuid().ToString('N')
    [System.Windows.Forms.Clipboard]::SetText($nada)
    Teclas $h '^a'; Teclas $h '^c'
    for ($i = 0; $i -lt 6; $i++) {
        $t = [System.Windows.Forms.Clipboard]::GetText()
        if ($t -cne $nada) { return [string]$t }
        Start-Sleep -Milliseconds 60
    }
    return ''
}
function Esperar-Marca([string]$tel, [string]$marca, $fin) {
    # abre el chat con una marca unica y espera a verla: prueba que el chat abierto es el de ese numero.
    # WhatsApp no quita lo que hubiera a medias en la casilla: la anade detras. Devuelve el motivo si no lo consigue
    $quiero = Limpiar-Texto $marca
    Abrir-Enlace ('whatsapp://send?phone=' + $tel + '&text=' + [Uri]::EscapeDataString($marca))
    $vuelta = 0; $letras = -1; $delante = $false
    while ((Get-Date) -lt $fin) {
        Pausa 500
        if (Pide-Volver) { return 'cancelado' }
        $h = Ventana-WA
        if ($h -eq [IntPtr]::Zero) { continue }
        $delante = [Ayu.Ven]::Activar($h)
        if (-not $delante) { continue }
        try { $c = Copiar-Casilla $h; $letras = $c.Length; if ((Limpiar-Texto $c).Contains($quiero)) { $script:VenCopia = $h; return '' } } catch { Registrar ('Copiar: ' + $_.Exception.Message) }
        if ($vuelta % 4 -eq 3) { Pinchar-Casilla $h }   # el cursor puede no estar en la casilla
        if (++$vuelta % 6 -eq 0) { $p = Buscar-Problema $h; if ($p) { return $p } }
    }
    Registrar "Copiando: no se ve la marca (vueltas=$vuelta letras=$letras delante=$delante)"
    return 'no'
}
function Enviar-Copiando($t, $fin) {
    $antes = ''; try { $antes = [System.Windows.Forms.Clipboard]::GetText() } catch { }
    try {
        $m = Esperar-Marca $t.phone ('(comprobando ' + (Get-Random -Minimum 10000 -Maximum 99999) + ')') $fin
        if ($m) { return @('fallo', $m) }
        # ya esta en su chat: se cambia todo lo que haya en la casilla por el mensaje
        $h = $script:VenCopia; $quiero = Limpiar-Texto $t.text; $c = ''
        for ($i = 0; $i -lt 8; $i++) {
            if (Pide-Volver) { try { Teclas $h '^a'; Teclas $h '{DEL}' } catch { }; return @('fallo', 'cancelado') }
            try {
                [System.Windows.Forms.Clipboard]::SetText($t.text)
                Teclas $h '^a'; Teclas $h '^v'; Start-Sleep -Milliseconds 200
                $c = Copiar-Casilla $h
                if ((Limpiar-Texto $c) -eq $quiero) { break }
                Pinchar-Casilla $h
            } catch { [void][Ayu.Ven]::Activar($h) }
            Start-Sleep -Milliseconds 200
        }
        if ((Limpiar-Texto $c) -ne $quiero) { Registrar "Copiando: no se puede escribir (letras=$($c.Length))"; return @('fallo', 'no_sale') }
        Poner-Trabajo $t.id 'enviando'
        Teclas $h '^{END}'; Teclas $h '{ENTER}'
        # comprobar que ha salido: un punto escrito ahora tiene que quedarse solo en la casilla
        for ($i = 0; $i -lt 12; $i++) {
            Start-Sleep -Milliseconds 500
            try {
                $c = Copiar-Casilla $h
                if ((Limpiar-Texto $c) -eq $quiero) {   # justo eso: si el cursor se ha ido, se copia la conversacion entera, que tambien lo lleva
                    # sigue ahi: Intro no ha servido. Se prueba con su boton y despues con el raton
                    Teclas $h '^{END}'
                    if ($i -eq 3) { [void](Pulsar-BotonEnviar $h) }
                    elseif ($i -eq 6) { Quitar-Teclado; if (-not (Pulsar-RatonEnviar $h)) { [void](Pinchar-Flecha $h) } }
                    elseif ($i -eq 9) { [void](Pinchar-Flecha $h) }
                    continue
                }
                if ($c.Trim() -ne '') { Pinchar-Casilla $h; continue }   # el cursor no esta en la casilla
                Teclas $h '.'; $c = Copiar-Casilla $h
                if ($c.Trim() -eq '.') { Teclas $h '^a'; Teclas $h '{DEL}'; return @('enviado', '') }
                Pinchar-Casilla $h
            } catch { [void][Ayu.Ven]::Activar($h) }
        }
        if ((Limpiar-Texto $c) -eq $quiero) { return @('fallo', 'no_sale') }
        return @('duda', '')
    } finally { try { if ($antes) { [System.Windows.Forms.Clipboard]::SetText($antes) } else { [System.Windows.Forms.Clipboard]::Clear() } } catch { } }
}
function Apuntar-Pantalla($h, [string]$por) {
    # para el registro: que se ve en WhatsApp, sin nombres ni textos
    try {
        $c = @(Leer-Cajas $h); $b = @(Buscar-Tipo $h ([System.Windows.Automation.ControlType]::Button)); $f = $null
        try { $f = [System.Windows.Automation.AutomationElement]::FocusedElement.Current.ControlType.ProgrammaticName } catch { }
        Registrar ("WhatsApp ($por): casillas=$($c.Count) letras=$(@($c | ForEach-Object { $_.texto.Length }) -join ',') botones=$($b.Count) enviar=$([bool](Boton-Enviar $h)) cursor=$f paginas=$([Ayu.Ven]::Paginas($h).Count) delante=$(Esta-Delante $h)")
    } catch { Registrar "WhatsApp ($por): $($_.Exception.Message)" }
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
$script:Cancelable = $false   # mientras se prepara una llamada, «Volver» la cancela
function Pide-Volver { if ($S.pedirVolver) { $S.pedirVolver = $false; $script:PedirVolver = $true; Registrar 'Volver con los ojos' }; return $script:PedirVolver }   # con el boton o con los ojos
function Pausa([int]$ms) {
    if (-not $script:Cancelable) { Start-Sleep -Milliseconds $ms; return }
    for ($i = 0; $i -lt $ms; $i += 50) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
}
$script:NoLee = $false     # este WhatsApp no deja leer su casilla: se va directo a copiar
$script:Resto = ''   # texto de un envio que fallo y que puede seguir en alguna casilla
function Abrir-Texto([string]$tel, [string]$texto, $fin, [int]$leer = 0) {
    # con $leer, se rinde antes si WhatsApp ya esta abierto y su casilla no se puede leer
    # abre el chat con el texto y espera a verlo en la casilla
    $quiero = Limpiar-Texto $texto; $marca = $texto -like '(comprobando *'
    Abrir-Enlace ('whatsapp://send?phone=' + $tel + '&text=' + [Uri]::EscapeDataString($texto))
    $h = [IntPtr]::Zero; $mezcla = $false; $vista = $false; $activada = $false; $vuelta = 0; $desde = $null
    while ((Get-Date) -lt $fin) {
        if ($script:Cancelable -and (Pide-Volver)) { return @{ motivo = 'cancelado' } }
        $h = Ventana-WA
        if ($h -ne [IntPtr]::Zero) {
            if (-not $desde) { $desde = Get-Date }
            $van = ((Get-Date) - $desde).TotalSeconds
            if ($leer -and ($van -gt $leer -or (-not $vista -and $van -gt 5) -or ($mezcla -and $van -gt 3))) { break }   # sin ninguna casilla a la vista no merece la pena esperar mas
            if (-not $activada) { $activada = [Ayu.Ven]::Activar($h) }
            $mezcla = $false; $cajas = @(Leer-Cajas $h)
            foreach ($c in $cajas) {
                $vista = $true; $x = Limpiar-Texto $c.texto
                if ($marca -and $x -and $x.Contains($quiero)) { return @{ h = $h; caja = $c; cajas = $cajas.Count } }   # WhatsApp la anade a lo que hubiera a medias
                if ($x -eq $quiero -or (Limpiar-Texto $c.texto2) -eq $quiero) { return @{ h = $h; caja = $c; cajas = $cajas.Count } }
                if ($x -and $x.Contains($quiero)) { $mezcla = $true }
            }
            if (++$vuelta % 8 -eq 0) { $p = Buscar-Problema $h; if ($p) { return @{ motivo = $p } } }
        }
        Pausa 350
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
    $h = Ventana-WA; $viejo = $script:Resto -eq $quiero; $a = @{ motivo = 'no_veo' }
    if (-not $script:NoLee) {
    if (-not $viejo -and $h -ne [IntPtr]::Zero) { $viejo = (Estado-Caja $h $quiero).estado -eq 'dentro' }
    $script:Resto = $quiero
    if ($viejo) {
        $a = Abrir-Texto $t.phone ('(comprobando ' + (Get-Random -Minimum 10000 -Maximum 99999) + ')') $fin $ESPERA_LEER
    }
    if (-not $viejo -or -not $a.motivo) { $a = Abrir-Texto $t.phone $t.text $fin $ESPERA_LEER }
    }
    if (@('chat_no_carga', 'no_veo', 'borrador') -contains $a.motivo) {
        # el texto puede estar escrito y a la vista, pero WhatsApp no deja leerlo
        if (-not $script:NoLee) { Apuntar-Pantalla (Ventana-WA) $a.motivo }
        $f2 = (Get-Date).AddSeconds(25); if ($fin -gt $f2) { $f2 = $fin }
        $script:Resto = $quiero
        $r = Enviar-Copiando $t $f2
        Registrar "Copiando: $($r[0]) $($r[1])"
        if ($r[0] -eq 'enviado') { $script:Resto = ''; $script:NoLee = $a.motivo -ne 'borrador' } else { $script:NoLee = $false }
        if ($r[1] -eq 'no') { $r = @('fallo', $a.motivo) }
        return $r
    }
    if ($a.motivo) { return @('fallo', $a.motivo) }
    if (Pide-Volver) { return @('fallo', 'cancelado') }
    $h = $a.h
    Poner-Trabajo $t.id 'enviando'
    $pulsado = $false
    foreach ($modo in 'boton', 'intro', 'raton') {
        # solo se reintenta si el texto SIGUE en la casilla, o sea, si no ha salido
        $e = Estado-Caja $h $quiero $a
        if ($e.estado -ne 'dentro') { break }
        if ($modo -eq 'boton') { $ok = Pulsar-BotonEnviar $h } elseif ($modo -eq 'raton') { $ok = Pulsar-RatonEnviar $h } else { $ok = Pulsar-Intro $h $e.caja }
        if (-not $ok) { continue }
        $pulsado = $true
        $f2 = (Get-Date).AddSeconds($ESPERA_SALIDA)
        do { Start-Sleep -Milliseconds 250; $e = Estado-Caja $h $quiero $a } while ($e.estado -ne 'fuera' -and (Get-Date) -lt $f2)
        if ($e.estado -eq 'fuera') { break }
        Apuntar-Pantalla $h "sigue tras $modo"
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
    if ($esq[0] -eq 'b') { $y = $z.Bottom - $al - 10 } else { $y = $z.Top + [int](60 * (Escala)) }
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
        if ($i -eq 0 -and $com -and $x -eq $S.llamada.h) { Bajar-Llamada $com }   # la llamada, detras pero sin cortarla
        else { [Ayu.Ven]::Minimizar($x) }
        Start-Sleep -Milliseconds 300
    }
}
function Viendo-Video { return [bool]($script:Chat -and $script:Chat.hastaFin -and $S.llamada.estado -ne 'nada') }   # mira una videollamada: nadie le saca de ella hasta que cuelguen
function Sin-Ojos {
    # elige con la camara y la camara no le ve: no podria volver, asi que se vuelve solo.
    # No si alguien esta usando el raton, la pantalla o el teclado.
    if ($S.camara -eq 'no' -or -not $script:Boton -or $script:EsperaAbrir -gt (Get-Date) -or (Viendo-Video)) { return $false }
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
        if (-not $deWA -and $S.llamada.estado -eq 'nada') { Pausar-Videos }
        Quitar-Teclado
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
        if (-not (Viendo-Video) -and $lleva -gt $VOLVER_SOLO -and [Ayu.Ven]::Inactivo() -gt $VOLVER_SOLO) { Volver-Ahora; return }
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
        if ($t[-1] -match $RX_ENTRA) { $S.quien = @{ nombre = $t[0]; hora = Get-Date }; continue }   # una llamada no es un mensaje: la ensena el vigia
        $S.n = $S.n + 1
        [void]$S.mensajes.Add(@{ n = $S.n; k = $a.id; de = $t[0]; texto = ($t[1..($t.Count - 1)] -join "`n"); t = $a.hora })
        while ($S.mensajes.Count -gt 60) { $S.mensajes.RemoveAt(0) }
    }
    if ($script:Vistos.Count -gt 3000) { # olvida los de hace mas de una semana
        $lim = [DateTimeOffset]::Now.AddDays(-7).ToUnixTimeMilliseconds()
        foreach ($k in @($script:Vistos.Keys)) { if ($script:Vistos[$k] -lt $lim) { $script:Vistos.Remove($k) } }
    }
}

# ---------- llamadas ----------
# WhatsApp ensena cada llamada en una ventana suya. Un hilo aparte (el vigia) la mira
# todo el rato, contesta y cuelga: asi, si WhatsApp se queda parado, el boton «Volver» sigue.
$LL        = '( (la |una )?(llamada|videollamada|llamada de voz|call|voice call|video call))'
$RX_CONT   = "^(aceptar|responder|contestar|accept|answer)${LL}?$"
$RX_RECH   = "^(rechazar|declinar|decline|reject)${LL}?$"
$RX_COLG   = "^(finalizar|terminar|colgar|abandonar|salir de|end|leave)${LL}$"
$RX_COLG2  = '^(colgar|finalizar|terminar|hang up)$'   # solo vale en la ventana de la llamada
$RX_VIDEO  = '^((iniciar |hacer )?(una )?videollamada|(start )?video call)$'
$RX_VOZ    = '^((iniciar |hacer )?(una )?llamada( de voz)?|(start )?(voice|audio) call)$'
$RX_MENU   = '^(llamar|call|llamadas|calls|(menú|opciones) de llamadas?|call (menu|options))$'
$RX_NOLL   = 'perdid|entrante|missed|incoming|grup|group|enlace|link|program|schedul|finaliz|ended'
$RX_VIDEO2 = '^(v[ií]deo|video)$'; $RX_VOZ2 = '^(voz|voice|audio)$'   # dentro del menu de llamar
$RX_ENTRA  = '^\W*((video)?llamada( de (voz|v.deo))? entrante|incoming (voice |video )?call)\W*$'
$RX_SUENA  = '^(llamando|sonando|conectando|calling|ringing|connecting)'
$RX_ACABA  = 'no contesta|sin respuesta|no disponible|no respondi|ocupad|llamada (finalizada|terminada|rechazada)|no answer|unavailable|call (ended|declined)|busy'
$RX_NADIE  = '^(whatsapp.*|.*llamada.*|.*\bcall\b.*|[\d:.,\s]+|cifrad.*|.*extremo a extremo.*|.*end-to-end.*|.*encrypted.*|.*contin.a.*)$'

function Limpiar-Nombre([string]$t) {
    return (($t -replace '[\u200b-\u200f\u202a-\u202e\u2066-\u2069]', '' -replace '\s*\([^)]*\)\s*$', '' -replace '[\s\u00a0]+', ' ').Trim())
}
function Leer-Controles($h, $tipo) {
    # nombres de una vez (en cache): pedirlos uno a uno seria lento
    $cr = New-Object System.Windows.Automation.CacheRequest
    $cr.Add([System.Windows.Automation.AutomationElement]::NameProperty)
    $cr.Add([System.Windows.Automation.AutomationElement]::IsEnabledProperty)
    $cr.Add([System.Windows.Automation.AutomationElement]::BoundingRectangleProperty)
    $a = $cr.Activate()
    try { $l = Buscar-Tipo $h $tipo } finally { $a.Dispose() }
    foreach ($e in $l) { @{ el = $e; nombre = (Limpiar-Nombre $e.Cached.Name); activo = $e.Cached.IsEnabled; x = $e.Cached.BoundingRectangle.X; y = $e.Cached.BoundingRectangle.Y } }
}
function Pulsar($b) {
    $pat = $null
    try {
        if ($b.el.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pat)) { $pat.Invoke(); return $true }
        if ($b.el.TryGetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pat)) { $pat.Expand(); return $true }
        if ($b.el.TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern, [ref]$pat)) { $pat.Toggle(); return $true }
    } catch { Registrar ('Pulsar: ' + $_.Exception.Message) }
    return $false
}
function Ventanas-WhatsApp {
    $ids = @(Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue | ForEach-Object { [uint32]$_.Id })
    foreach ($v in [Ayu.Ven]::Lista()) {
        if ($ids -contains $v.Pid) { $v; continue }
        if (($v.Titulo -replace '[\u200b-\u200f\u202a-\u202e]', '') -match $RX_WA) {
            $n = ''; try { $n = (Get-Process -Id $v.Pid -ErrorAction Stop).ProcessName } catch { }
            if ($n -eq 'ApplicationFrameHost') { $v }
        }
    }
}
function Micro-WhatsApp([DateTime]$desde) {
    # Windows apunta que programa usa el microfono o la camara y desde cuando. Es la prueba de que la llamada ha empezado de verdad
    foreach ($q in 'microphone', 'webcam') {
        $b = "Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\$q"
        foreach ($r in $b, "$b\NonPackaged") {
            $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($r); if (-not $k) { continue }
            try {
                foreach ($n in $k.GetSubKeyNames()) {
                    if ($n -notmatch 'WhatsApp' -and -not ($r -like '*NonPackaged' -and $n -match 'msedgewebview2')) { continue }
                    $c = $k.OpenSubKey($n); if (-not $c) { continue }
                    try {
                        $i = $c.GetValue('LastUsedTimeStart'); $f = $c.GetValue('LastUsedTimeStop')
                        if ($i -and $null -ne $f -and [long]$f -eq 0 -and [DateTime]::FromFileTimeUtc([long]$i) -gt $desde.ToUniversalTime().AddSeconds(-2)) { return $true }
                    } finally { $c.Close() }
                }
            } finally { $k.Close() }
        }
    }
    return $false
}
function Mirar-Ventana($v, [bool]$chats) {
    # que hay en esta ventana: entrante, llamando, en_curso, acaba o nada
    $bot = @(Leer-Controles $v.H ([System.Windows.Automation.ControlType]::Button) | Where-Object { $_.activo })
    $m = @{ h = $v.H; estado = 'nada'; quien = ''; colgar = $null; contestar = $null; rechazar = $null }
    $m.contestar = $bot | Where-Object { $_.nombre -match $RX_CONT } | Select-Object -First 1
    $m.rechazar  = $bot | Where-Object { $_.nombre -match $RX_RECH } | Select-Object -First 1
    $m.colgar    = $bot | Where-Object { $_.nombre -match $RX_COLG -or (-not $chats -and $_.nombre -match $RX_COLG2) } | Select-Object -First 1
    if ($m.contestar -and $m.rechazar) { $m.estado = 'entrante' }   # «Aceptar» suelto puede ser otra cosa
    elseif ($m.colgar) { $m.estado = 'en_curso' }
    if (-not $chats) {
        # la de los chats se conoce porque tiene donde escribir (buscar o mensaje)
        $cond = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::ControlTypeProperty), ([System.Windows.Automation.ControlType]::Edit)
        if ([System.Windows.Automation.AutomationElement]::FromHandle($v.H).FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)) {
            $chats = $true; $script:Chats["$($v.H)"] = $true
            if ($m.colgar -and $m.colgar.nombre -match $RX_COLG2) { $m.colgar = $null; if ($m.estado -eq 'en_curso') { $m.estado = 'nada' } }
        }
    }
    if ($chats) { return $m }   # sus textos son las conversaciones: no se miran
    $txt = @(Leer-Controles $v.H ([System.Windows.Automation.ControlType]::Text) | ForEach-Object { $_.nombre } | Where-Object { $_ })
    if ($m.estado -eq 'en_curso' -and ($txt -match $RX_SUENA)) { $m.estado = 'llamando' }
    if ($m.estado -eq 'nada' -and ($txt -match $RX_ACABA)) { $m.estado = 'acaba' }
    if ($m.estado -eq 'nada') {   # por si WhatsApp cambia los nombres: se apuntan los de sus botones, una vez
        $k = "$($v.H)|$($bot.Count)"
        if ($script:Raras -notcontains $k) { $script:Raras = @($script:Raras) + $k; Registrar ("Ventana de WhatsApp sin reconocer: $($txt.Count) textos, botones: " + (@($bot | ForEach-Object { $_.nombre }) -join ' | ')) }
    }
    $ti = Limpiar-Nombre $v.Titulo
    if ($ti -match '(?:llamada|call) (?:de|con|from|with) (.+)$' -and $Matches[1] -notmatch '^(voz|v.deo)$') { $m.quien = $Matches[1] }
    else { $m.quien = [string](@($ti) + $txt | Where-Object { $_ -match '\p{L}|\d{6}' -and $_ -notmatch $RX_NADIE -and $_ -notmatch $RX_SUENA -and $_ -notmatch $RX_ACABA } | Select-Object -First 1) }
    return $m
}
$script:Mirada = @{}; $script:Chats = @{}; $script:Vista = $null; $script:SinVer = 0; $script:Raras = @(); $script:Previas = @{}; $script:MicVisto = [DateTime]::MinValue; $script:MicDesde = $null
function Mirar-Llamada {
    # junta lo que se ve en todas las ventanas de WhatsApp y lo apunta en $S.llamada
    $ya = Get-Date; $antes = $S.llamada; $viva = $antes.estado -ne 'nada'; $vistas = @{}; $mejor = $null
    # si la llamada no se reconoce por sus botones, se sabe que ha empezado y que sigue por el microfono
    $va = ($ya - $S.esperaLl).TotalSeconds; $mic = $false
    if ($antes.micro -or (-not $viva -and $va -gt 0 -and $va -lt 40)) { $mic = Micro-WhatsApp $S.esperaLl }
    if ($mic) { $script:MicVisto = $ya; if (-not $script:MicDesde) { $script:MicDesde = $ya } } else { $script:MicDesde = $null }
    $sinMic = $antes.micro -and ($ya - $script:MicVisto).TotalSeconds -gt 4
    foreach ($v in @(Ventanas-WhatsApp)) {
        $k = "$($v.H)"; $vistas[$k] = $true
        $c = $script:Mirada[$k]
        if (-not $c -or $ya -ge $c.toca) {
            $r = [Diagnostics.Stopwatch]::StartNew()
            try { $m = Mirar-Ventana $v ([bool]$script:Chats[$k]) } catch { if ($script:Aviso -ne "$_") { $script:Aviso = "$_"; Registrar "Vigia, ventana: $_ (linea $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim()))" }; if ($c) { $c.toca = $ya.AddMilliseconds(500) }; if ($c -and $c.m.estado -ne 'nada') { $mejor = $c.m }; continue }
            # la ventana de los chats es grande: se mira menos, para no gastar la tablet
            $c = @{ m = $m; toca = $ya.AddMilliseconds([Math]::Min(6000, [Math]::Max(300, $r.ElapsedMilliseconds * 15))) }
            $script:Mirada[$k] = $c
        }
        $m = $c.m
        if ($m.estado -eq 'nada') {
            if (-not $viva) {
                # recien pulsado llamar: una ventana nueva de WhatsApp es la de la llamada, aunque no se reconozcan sus botones
                # solo si ya usa el microfono: si no, puede ser un menu o un aviso, y se quedaria esperando a que cuelguen
                if ($va -gt 40 -or $script:Chats[$k]) { $script:Previas[$k] = $true }
                elseif ($mic -and -not $script:Previas[$k]) { $m.estado = 'en_curso'; $m.micro = $true; Registrar 'Llamada: ventana sin reconocer, pero usa el microfono' }
            }
            elseif ($antes.micro) { if (-not $sinMic -and $v.H -eq $antes.h) { $m.estado = 'en_curso'; $m.micro = $true } }
            elseif ($antes.ventana -and -not $script:Chats[$k] -and ($v.H -eq $antes.h -or -not $script:Previas[$k])) { $m.estado = 'en_curso' }   # llamada encogida en pequeno, sin boton de colgar
        }
        if ($m.estado -eq 'acaba') { if (-not $script:Chats[$k] -and $viva) { [Ayu.Ven]::Cerrar($v.H); $c.toca = $ya.AddSeconds(2) }; continue }
        if ($m.estado -ne 'nada' -and (-not $mejor -or $m.estado -eq 'entrante')) { $mejor = $m }
    }
    if (-not $mejor -and $(if ($viva) { $antes.micro -and -not $sinMic } else { $mic -and ($ya - $script:MicDesde).TotalSeconds -gt 4 })) {
        # la llamada va dentro de la ventana de los chats
        if (-not $viva) { Registrar 'Llamada: sin ventana propia, usa el microfono' }
        $script:Chats['0'] = $true
        $mejor = @{ h = [IntPtr]::Zero; estado = 'en_curso'; quien = ''; colgar = $null; contestar = $null; rechazar = $null; micro = $true }
    }
    foreach ($k in @($script:Mirada.Keys)) { if (-not $vistas[$k]) { $script:Mirada.Remove($k); $script:Chats.Remove($k); $script:Previas.Remove($k) } }
    if (-not $mejor) {
        $script:Vista = $null
        # dos veces sin verla antes de darla por terminada: al contestar puede cambiar de ventana
        if ($viva -and ++$script:SinVer -ge 3) { $S.quien = $null; $S.llamada = @{ estado = 'nada'; n = $antes.n; quien = ''; h = [IntPtr]::Zero; desde = 0; ventana = $false }; $S.esperaLl = [DateTime]::MinValue; Registrar 'Llamada: terminada' }
        return
    }
    $script:SinVer = 0; $script:Vista = $mejor; $n = $antes.n; $quien = $mejor.quien; $desde = $antes.desde
    if (-not $viva) { $n++ }
    if (-not $quien) { $quien = $antes.quien }
    if (-not $quien -and $S.quien -and ($ya - $S.quien.hora).TotalSeconds -lt 90) { $quien = $S.quien.nombre }
    if ($mejor.estado -eq 'en_curso') { if ($antes.estado -ne 'en_curso') { $desde = [DateTimeOffset]::Now.ToUnixTimeMilliseconds() } } else { $desde = 0 }
    $prop = -not $script:Chats["$($mejor.h)"]
    if ($antes.estado -ne $mejor.estado) { Registrar "Llamada: $($mejor.estado) (ventana propia: $prop)" }
    $S.llamada = @{ estado = $mejor.estado; n = $n; quien = $quien; h = $(if ($prop) { $mejor.h } else { [IntPtr]::Zero }); desde = $desde; ventana = $prop; micro = [bool]$mejor.micro }
}
function Olvidar-Mirada { foreach ($c in $script:Mirada.Values) { $c.toca = [DateTime]::MinValue } }
function Esperar-Llamada([scriptblock]$listo, [int]$seg) {
    $fin = (Get-Date).AddSeconds($seg)
    do { Start-Sleep -Milliseconds 250; $S.vigia = Get-Date; Olvidar-Mirada; Mirar-Llamada; if (& $listo) { return $true } } while ((Get-Date) -lt $fin)
    return $false
}
function Matar-WhatsApp {
    # ultimo remedio para colgar: no puede quedarse una llamada abierta sin que el lo sepa
    Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Registrar 'Llamada: se cierra WhatsApp para colgar'
}
function Atender-Llamada($o) {
    Olvidar-Mirada; Mirar-Llamada
    if ($S.llamada.estado -eq 'nada' -or $S.llamada.n -ne $o.n) { return @('hecho', 'ya_no') }   # esa llamada ya no esta
    if ($o.accion -eq 'colgar') {
        $fuera = { $S.llamada.estado -eq 'nada' }
        for ($i = 0; $i -lt 2; $i++) {
            $v = $script:Vista
            if ($v -and $v.colgar -and (Pulsar $v.colgar)) { if (Esperar-Llamada $fuera 4) { return @('hecho', '') } }
            elseif ($v -and $v.rechazar -and (Pulsar $v.rechazar)) { if (Esperar-Llamada $fuera 4) { return @('hecho', '') } }
            elseif ($S.llamada.ventana) { [void][Ayu.Ven]::Activar($S.llamada.h); [void](Esperar-Llamada { $script:Vista -and $script:Vista.colgar } 2) }   # encogida: al ponerla delante puede ensenar el boton
        }
        if ($S.llamada.ventana) { [Ayu.Ven]::Cerrar($S.llamada.h); if (Esperar-Llamada $fuera 4) { return @('hecho', '') } }
        Matar-WhatsApp; $ok = Esperar-Llamada $fuera 6; $S.reabrir = $true
        if ($ok) { return @('hecho', '') }
        return @('fallo', 'no_cuelga')
    }
    if ($S.llamada.estado -ne 'entrante') { return @('hecho', 'ya_no') }
    $b = $script:Vista[$o.accion]
    for ($i = 0; $i -lt 2 -and $b; $i++) {
        [void](Pulsar $b)
        if (Esperar-Llamada { $S.llamada.estado -ne 'entrante' } 5) { return @('hecho', '') }
        $b = $script:Vista[$o.accion]
    }
    return @('fallo', $(if ($o.accion -eq 'contestar') { 'no_contesta' } else { 'no_rechaza' }))
}
function Bucle-Vigia([int]$turno) {
    Registrar 'Vigia de llamadas en marcha'
    while (-not $S.fin -and $S.turno -eq $turno) {
        $S.vigia = Get-Date
        $o = $null
        if ($S.colaLl.TryDequeue([ref]$o)) {
            $S.atiende = $o
            try { $r = Atender-Llamada $o } catch { Registrar ("Fallo en $($o.accion): " + $_.Exception.Message); $r = @('fallo', 'error') }
            $S.atiende = $null
            Poner-Trabajo $o.id $r[0] $r[1]; Registrar "$($o.accion): $($r[0]) $($r[1])"
        }
        else { try { Mirar-Llamada } catch { Registrar ('Vigia: ' + $_.Exception.Message); Start-Sleep -Seconds 1 } }
        Start-Sleep -Milliseconds 250
    }
}
function Iniciar-Vigia {
    $S.turno = 1 + [int]$S.turno; $S.vigia = Get-Date
    $ini = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    foreach ($f in 'Micro-WhatsApp', 'Registrar', 'Poner-Trabajo', 'Buscar-Tipo', 'Limpiar-Nombre', 'Leer-Controles', 'Pulsar', 'Ventanas-WhatsApp', 'Mirar-Ventana', 'Mirar-Llamada', 'Olvidar-Mirada', 'Esperar-Llamada', 'Matar-WhatsApp', 'Atender-Llamada', 'Bucle-Vigia') {
        $ini.Commands.Add((New-Object System.Management.Automation.Runspaces.SessionStateFunctionEntry $f, ((Get-Item "function:$f").Definition)))
    }
    foreach ($x in 'S', 'CARPETA', 'RX_WA', 'RX_CONT', 'RX_RECH', 'RX_COLG', 'RX_COLG2', 'RX_SUENA', 'RX_ACABA', 'RX_NADIE') {
        $ini.Variables.Add((New-Object System.Management.Automation.Runspaces.SessionStateVariableEntry $x, (Get-Variable $x -ValueOnly), ''))
    }
    $rs = [runspacefactory]::CreateRunspace($ini); $rs.ApartmentState = 'MTA'; $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript('$script:Mirada = @{}; $script:Chats = @{}; $script:Vista = $null; $script:SinVer = 0; $script:Raras = @(); $script:Previas = @{}; $script:MicVisto = [DateTime]::MinValue; $script:MicDesde = $null; Bucle-Vigia ' + $S.turno)
    [void]$ps.BeginInvoke()
    $S.hiloVigia = $ps
}

$script:LlAntes = 'nada'; $script:LlVideo = $false; $script:Baja = 0; $script:Sostener = [DateTime]::MinValue; $script:LlToca = [DateTime]::MinValue
function Delante-WhatsApp {
    $h = [Ayu.Ven]::GetForegroundWindow()
    if ($h -eq [IntPtr]::Zero) { return $false }
    if ($h -eq $S.llamada.h) { return $true }
    try { return (Get-Process -Id ([Ayu.Ven]::Proceso($h)) -ErrorAction Stop).ProcessName -like 'WhatsApp*' } catch { return $false }
}
function Bajar-Llamada($com) { [Ayu.Ven]::NoEncima($S.llamada.h); [Ayu.Ven]::Encima($com); [Ayu.Ven]::NoEncima($com) }
function Vigilar-Llamada {
    # en cada vuelta, sin esperar nunca: el boton «Volver» vive en este mismo bucle
    $ya = Get-Date
    if ($ya -lt $script:LlToca) { return }
    $script:LlToca = $ya.AddMilliseconds(400)
    if (($ya - $S.vigia).TotalSeconds -gt 25) {   # WhatsApp ha dejado parado al vigia
        Registrar 'Vigia parado: se pone otro'
        $o = $S.atiende; $S.atiende = $null
        if ($o -and $o.accion -eq 'colgar') { Matar-WhatsApp; $S.reabrir = $true; Poner-Trabajo $o.id 'hecho' }
        elseif ($o) { Poner-Trabajo $o.id 'fallo' 'error' }
        Iniciar-Vigia
    }
    $e = $S.llamada.estado; $viendo = $script:Chat -and $script:Chat.llamada
    if ($e -ne $script:LlAntes) {
        $de = $script:LlAntes; $script:LlAntes = $e
        if ($e -eq 'nada') {
            # se ha acabado: si se habia quedado en WhatsApp, vuelve solo
            $script:LlVideo = $false
            if ($viendo -or (Delante-WhatsApp)) { $script:Sostener = $ya.AddSeconds(4) }
        }
        elseif ($e -eq 'entrante') {
            # el comunicador pasa delante para poder contestar, este donde este
            if (-not (Es-Comunicador ([Ayu.Ven]::GetForegroundWindow())) -and $script:EsperaAbrir -lt $ya) { Volver-Ahora }
            $script:Sostener = $ya.AddSeconds(6)
        }
        elseif (-not $viendo -and ($de -eq 'nada' -or $de -eq 'entrante')) { $script:Sostener = $ya.AddSeconds(8) }
    }
    if ($e -eq 'nada' -and $viendo -and $script:EsperaAbrir -lt $ya) { Volver-Ahora }   # aunque al colgar no quede WhatsApp delante
    elseif ($ya -lt $script:Sostener -and $script:EsperaAbrir -lt $ya -and (Delante-WhatsApp)) { Volver-Ahora }
    # la llamada no puede quedarse encima tapando el comunicador
    $h = $S.llamada.h
    $com = [Ayu.Ven]::GetForegroundWindow()
    if ($h -ne [IntPtr]::Zero -and [Ayu.Ven]::EsEncima($h) -and (Es-Comunicador $com)) {
        Bajar-Llamada $com
        if (++$script:Baja -eq 10) { Registrar 'La llamada insiste en ponerse encima: se minimiza'; [Ayu.Ven]::Minimizar($h) }
    }
    elseif ($e -eq 'nada') { $script:Baja = 0 }
    if ($S.reabrir) { $S.reabrir = $false; [void](Abrir-WhatsApp ([IntPtr]::Zero)) }
}
function Ver-Llamada {
    if ($S.llamada.estado -eq 'nada') { return @('fallo', 'ya_no') }
    $h = $S.llamada.h; if ($h -eq [IntPtr]::Zero) { $h = Ventana-WA }
    if ($h -eq [IntPtr]::Zero) { return @('fallo', 'no_abre') }
    Quitar-Boton; $script:Sostener = [DateTime]::MinValue
    [void][Ayu.Ven]::Activar($h)
    if ($script:LlVideo) { [Ayu.Ven]::Maximizar($h) }   # que vea a la otra persona en grande
    Poner-Boton
    $script:Chat = @{ desde = Get-Date; llamada = $true; hastaFin = $script:LlVideo }
    return @('hecho', '')
}
function Buscar-Llamar($h, [bool]$video) {
    # el boton de arriba del chat; en algunas versiones «Llamar» abre antes un menu
    $rx = $(if ($video) { $RX_VIDEO } else { $RX_VOZ }); $rx2 = $(if ($video) { $RX_VIDEO2 } else { $RX_VOZ2 })
    $q = [Ayu.Ven]::Sitio($h); $izq = $q.l + 0.35 * ($q.r - $q.l)   # «Llamadas», a la izquierda, es la lista de llamadas: no es el boton del chat
    $b = @(Leer-Controles $h ([System.Windows.Automation.ControlType]::Button) | Where-Object { $_.activo -and -not ($_.x -lt $izq -and $_.nombre -match '^(llamadas|calls)$') } | Sort-Object { $_.y })
    $x = $b | Where-Object { $_.nombre -match $rx } | Select-Object -First 1
    if ($x) { return $x }
    $alto = [Ayu.Ven]::Sitio($h).t + 150 * (Escala)   # el nombre puede llevar algo mas, pero solo vale arriba, en la cabecera del chat
    $cab = @($b | Where-Object { $_.y -lt $alto -and $_.nombre.Length -lt 60 -and $_.nombre -notmatch $RX_NOLL })
    $x = $cab | Where-Object { $_.nombre -match $(if ($video) { 'videollamada|video call' } else { 'llamada de voz|(voice|audio) call' }) } | Select-Object -First 1
    if ($x) { return $x }
    $x = $b | Where-Object { $_.nombre -match $RX_MENU } | Select-Object -First 1
    if (-not $x) { $x = $cab | Where-Object { $_.nombre -match '\bllama(r|da|das)\b|\bcalls?\b' } | Select-Object -First 1 }
    if ($x -and (Pulsar $x)) {
        for ($i = 0; $i -lt 8; $i++) {
            Pausa 250
            foreach ($tipo in [System.Windows.Automation.ControlType]::MenuItem, [System.Windows.Automation.ControlType]::Button) {
                $y = Leer-Controles $h $tipo | Where-Object { $_.activo -and ($_.nombre -match $rx -or $_.nombre -match $rx2) } | Select-Object -First 1
                if ($y) { return $y }
            }
        }
    }
    # para poder ajustarlo si WhatsApp cambia los nombres
    Registrar ('Sin boton de llamar. Parecidos: ' + ((@($b | ForEach-Object { $_.nombre } | Where-Object { $_ -match 'llam|call|video' }) | Select-Object -Unique) -join ' | '))
    return $null
}
function Rematar-Llamada($h, $b, [bool]$video) {
    # ya se ha pulsado: se espera a que empiece. Si lo que ha salido es un menu, se elige en el; si no pasa nada, se pulsa con el raton
    $rx = $(if ($video) { $RX_VIDEO } else { $RX_VOZ }); $rx2 = $(if ($video) { $RX_VIDEO2 } else { $RX_VOZ2 })
    $r0 = $null; try { $r0 = $b.el.Current.BoundingRectangle } catch { }
    $t0 = Get-Date; $menu = $false; $raton = $false
    while (((Get-Date) - $t0).TotalSeconds -lt 15) {
        if ($S.llamada.estado -ne 'nada') { return $true }
        $va = ((Get-Date) - $t0).TotalSeconds
        if (-not $menu -and $va -gt 1.2 -and -not (Micro-WhatsApp $S.esperaLl)) {
            foreach ($v in @(Ventanas-WhatsApp)) {
                foreach ($tipo in [System.Windows.Automation.ControlType]::MenuItem, [System.Windows.Automation.ControlType]::Button, [System.Windows.Automation.ControlType]::ListItem) {
                    foreach ($y in @(Leer-Controles $v.H $tipo | Where-Object { $_.activo -and ($_.nombre -match $rx -or $_.nombre -match $rx2) })) {
                        if ($menu -or $S.llamada.estado -ne 'nada') { continue }
                        $r = $y.el.Current.BoundingRectangle
                        if ($r.IsEmpty -or ($r0 -and [Math]::Abs($r.X - $r0.X) -lt 4 -and [Math]::Abs($r.Y - $r0.Y) -lt 4)) { continue }   # el mismo boton de antes
                        # la ventana de la llamada tambien puede tener un boton «Video», que la apagaria
                        if ($v.H -ne $h) { $q = [Ayu.Ven]::Sitio($v.H); $w = [Ayu.Ven]::Sitio($h); if (($q.r - $q.l) -gt 0.45 * ($w.r - $w.l)) { continue } }
                        Registrar 'Llamar: habia un menu, se elige en el'; $menu = $true; [void](Pulsar $y)
                    }
                }
            }
        }
        if (-not $menu -and -not $raton -and $va -gt 5 -and (Esta-Delante $h)) { $raton = $true; Registrar "Llamar: no hace caso, se pulsa con el raton: $(Pinchar-El $h $b.el)" }
        Pausa 400
    }
    return ($S.llamada.estado -ne 'nada')
}
function Cerrar-Nuevas($previas) {
    # la llamada no ha empezado: que no quede abierto un menu, un aviso o una llamada que no se ha reconocido
    foreach ($v in @(Ventanas-WhatsApp)) { if ($previas -notcontains "$($v.H)" -and $v.H -ne (Ventana-WA)) { Registrar 'Llamar: se cierra una ventana de WhatsApp que ha quedado abierta'; [Ayu.Ven]::Cerrar($v.H) } }
}
function Vaciar-Caja($a, [string]$marca) {
    # quita la marca de comprobacion, solo si sigue siendo lo unico que hay
    try {
        if (-not (Esta-Delante $a.h)) { [void][Ayu.Ven]::Activar($a.h) }
        $a.caja.el.SetFocus(); Pausa 150
        $e = Estado-Caja $a.h (Limpiar-Texto $marca) $a
        if ($e.estado -eq 'dentro' -and (Limpiar-Texto $e.caja.texto) -eq (Limpiar-Texto $marca) -and $e.caja.el.Current.HasKeyboardFocus -and (Esta-Delante $a.h)) {
            [System.Windows.Forms.SendKeys]::SendWait('^a'); [System.Windows.Forms.SendKeys]::SendWait('{DEL}')
        }
    } catch { }
}
# ---------- si WhatsApp no deja leer su boton de llamar: se busca mirando la pantalla ----------
function Escala { return [Ayu.Ven]::Escala() }
function Leer-Pantalla($h) {
    # palabras que se ven en la parte de arriba del chat, con su sitio. Lo hace Windows, sin internet, y la foto no se guarda
    $sal = @(); $r = [Ayu.Ven]::Sitio($h); $an = [int](($r.r - $r.l) * 0.6); $al = [int](($r.b - $r.t) * 0.6); $x0 = $r.r - $an; $y0 = $r.t
    $z = $(if ((Escala) -lt 1.5 -and $an -lt 1200) { 2 } else { 1 })   # las letras pequenas se leen mejor ampliadas
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    [void][Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
    [void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
    [void][Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics, ContentType = WindowsRuntime]
    $lector = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
    if (-not $lector) { throw 'Windows no tiene lector de texto' }
    $f = New-Object System.Drawing.Bitmap $an, $al; $f2 = New-Object System.Drawing.Bitmap ($an * $z), ($al * $z); $ms = New-Object System.IO.MemoryStream
    try {
        $g = [System.Drawing.Graphics]::FromImage($f); $g.CopyFromScreen($x0, $y0, 0, 0, $f.Size); $g.Dispose()
        $g = [System.Drawing.Graphics]::FromImage($f2); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($f, 0, 0, $an * $z, $al * $z); $g.Dispose()
        $f2.Save($ms, [System.Drawing.Imaging.ImageFormat]::Bmp); $ms.Position = 0
        $d = Esperar-WinRT ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync([System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($ms))) ([Windows.Graphics.Imaging.BitmapDecoder])
        $m = Esperar-WinRT ($d.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        $t = Esperar-WinRT ($lector.RecognizeAsync($m)) ([Windows.Media.Ocr.OcrResult])
        foreach ($l in $t.Lines) { foreach ($w in $l.Words) { $q = $w.BoundingRect; $sal += @{ t = ($w.Text -replace '[^\p{L}]', '').ToLower(); x = [int]($x0 + ($q.X + $q.Width / 2) / $z); y = [int]($y0 + ($q.Y + $q.Height / 2) / $z) } } }
    } finally { $f.Dispose(); $f2.Dispose(); $ms.Dispose() }
    return $sal
}
function Palabras($h) { try { return @(Leer-Pantalla $h) } catch { if (-not $script:SinLector) { $script:SinLector = $true; Registrar ('Leer la pantalla: ' + $_.Exception.Message) }; return @() } }
function Menu-Aparte($h) {
    # delante hay otra ventana de WhatsApp, pequena: el menu de llamar
    $x = [Ayu.Ven]::GetForegroundWindow(); if ($x -eq $h -or $x -eq [IntPtr]::Zero -or [Ayu.Ven]::Proceso($x) -ne [Ayu.Ven]::Proceso($h)) { return $false }
    $q = [Ayu.Ven]::Sitio($x); $w = [Ayu.Ven]::Sitio($h); return ($q.r - $q.l) -lt 0.45 * ($w.r - $w.l)
}
function Llamar-Mirando($t, $fin) {
    # cada intento empieza abriendo su chat con una marca nueva y viendola en la casilla: solo se puede llamar a ese numero
    $rx = $(if ($t.video) { '^v[iíl]de[oóq]$|^videollamada$|^videocall$' } else { '^(voz|voice|audio)$' })
    $antes = ''; try { $antes = [System.Windows.Forms.Clipboard]::GetText() } catch { }
    try {
        $quedan = New-Object System.Collections.Queue; foreach ($n in $(if ($t.video) { 3, 2, 1 } else { 2, 3, 1 })) { $quedan.Enqueue($n) }   # el ultimo de la derecha es el menu del chat: ese no se toca
        $palabra = $true; $e = Escala; $vez = 0
        while ($quedan.Count) {
            $m = Esperar-Marca $t.phone ('(comprobando ' + (Get-Random -Minimum 10000 -Maximum 99999) + ')') $fin
            if ($m) { return $(if ($m -ne 'no') { $m } elseif ($vez) { 'sin_boton' } else { 'no_veo' }) }
            $vez++; $h = $script:VenCopia; $p = $null
            Teclas $h '^a'; Teclas $h '{DEL}'; Quitar-Teclado
            if (Pide-Volver) { return 'cancelado' }
            if ($S.llamada.estado -ne 'nada') { return 'ya_en_llamada' }   # justo ha entrado otra
            if ($script:Boton) { $script:Boton.Visible = $false; [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 250 }   # tapa justo esa esquina
            try {
                $n = $quedan.Peek(); $i = @([Ayu.Ven]::Iconos($h, $e))
                for ($v = 0; $v -lt 4 -and $i.Count -le $n; $v++) {
                    # recien sacado de abajo puede estar en blanco: al cambiar de tamano se vuelve a pintar
                    if ($v -lt 3) { if ($v % 2) { [Ayu.Ven]::Restaurar($h); Start-Sleep -Milliseconds 300 }; [Ayu.Ven]::Maximizar($h) }
                    Pausa 700
                    $i = @([Ayu.Ven]::Iconos($h, $e))
                }
                $viejas = @(Palabras $h); $donde = $null
                if ($palabra) {   # si en la cabecera pone «Llamar», es ahi
                    $palabra = $false; $r = [Ayu.Ven]::Sitio($h)
                    $w = $viejas | Where-Object { $_.t -match '^(llamar|call)$' -and $_.y -lt $r.t + 120 * $e -and $_.x -gt $r.r - 420 * $e } | Select-Object -First 1
                    if ($w) { $donde = @($w.x, $w.y); $n = 'letrero' }
                }
                if (-not $donde) { [void]$quedan.Dequeue(); if ($i.Count -gt $n) { $donde = @($i[$n].X, $i[$n].Y) } }
                Registrar "Llamar mirando: $($i.Count) iconos, se prueba el $n ($($viejas.Count) palabras, escala $e)"
                if (-not $donde) { continue }
                $S.esperaLl = Get-Date
                if (-not [Ayu.Ven]::Pinchar($h, $donde[0], $donde[1])) { Registrar 'Llamar mirando: no se ha podido pulsar ahi'; continue }
                for ($k = 0; $k -lt 4; $k++) {
                    Pausa 700
                    if ($S.llamada.estado -ne 'nada') { return '' }
                    if (Micro-WhatsApp $S.esperaLl) { break }   # ya esta llamando
                    if (-not (Esta-Delante $h) -and -not (Menu-Aparte $h)) { break }   # ya ha salido la ventana de la llamada
                    # solo palabras nuevas: las que ya estaban son de la conversacion
                    $p = @(Palabras $h) | Where-Object { $w = $_; $w.t -match $rx -and -not ($viejas | Where-Object { $_.t -eq $w.t -and [Math]::Abs($_.x - $w.x) -lt 12 * $e -and [Math]::Abs($_.y - $w.y) -lt 12 * $e }) } | Select-Object -First 1
                    if ($p) { $S.esperaLl = Get-Date; Registrar "Llamar mirando: menu de llamar, se elige: $([Ayu.Ven]::PincharDe($h, $p.x, $p.y))"; break }
                }
                $f2 = (Get-Date).AddSeconds($(if ($p -or (Micro-WhatsApp $S.esperaLl) -or -not (Esta-Delante $h)) { 14 } else { 2 }))
                while ((Get-Date) -lt $f2) { if ($S.llamada.estado -ne 'nada') { return '' }; Pausa 250 }
                if ((Esta-Delante $h) -or (Menu-Aparte $h)) { [System.Windows.Forms.SendKeys]::SendWait('{ESC}'); Start-Sleep -Milliseconds 90 }
            } finally { if ($script:Boton) { $script:Boton.Visible = $true } }
        }
        return 'sin_boton'
    } finally { try { if ($antes) { [System.Windows.Forms.Clipboard]::SetText($antes) } else { [System.Windows.Forms.Clipboard]::Clear() } } catch { } }
}
function Hacer-Llamada($t) {
    if ($S.llamada.estado -ne 'nada') { return @('fallo', 'ya_en_llamada') }
    if (-not (Hay-Internet)) { return @('fallo', 'sin_internet') }
    Poner-Trabajo $t.id 'abriendo'
    Quitar-Boton; Poner-Boton; $script:Cancelable = $true; $S.pedirVolver = $false; $S.fuera = $true   # con WhatsApp delante, los ojos solo sirven para volver
    $previas = @(Ventanas-WhatsApp | ForEach-Object { "$($_.H)" }); $r = @('fallo', 'error')
    try { $r = Buscar-Y-Llamar $t }
    finally { if ($r[0] -ne 'hecho') { $S.esperaLl = [DateTime]::MinValue; if ($r[1] -ne 'ya_en_llamada') { Cerrar-Nuevas $previas } } }
    if ($r[0] -eq 'hecho') { $script:Sostener = (Get-Date).AddSeconds(8) }
    return $r
}
function Buscar-Y-Llamar($t) {
    # una marca unica en la casilla prueba que el chat abierto es el de ese numero, y no otro
    $marca = '(comprobando ' + (Get-Random -Minimum 10000 -Maximum 99999) + ')'
    $fin = (Get-Date).AddSeconds($ESPERA_CHAT); $a = @{ motivo = 'no_veo' }; $b = $null
    if (-not $script:NoLee) { $a = Abrir-Texto $t.phone $marca $fin $ESPERA_LEER }
    if (-not $a.motivo) { $b = Buscar-Llamar $a.h $t.video }
    Registrar "Llamar: casilla=$(if ($a.motivo) { $a.motivo } else { 'bien' }) boton=$(if ($b) { $b.nombre } else { 'no' }) escala=$(Escala)"
    if ($b) {
        # justo antes de llamar se mira otra vez que sigue siendo ese chat
        if ((Estado-Caja $a.h (Limpiar-Texto $marca) $a).estado -ne 'dentro') { return @('fallo', 'chat_no_carga') }
        if (Pide-Volver) { Vaciar-Caja $a $marca; return @('fallo', 'cancelado') }
        if ($S.llamada.estado -ne 'nada') { return @('fallo', 'ya_en_llamada') }   # justo ha entrado otra
        Poner-Trabajo $t.id 'llamando'
        $S.esperaLl = Get-Date
        [void](Pulsar $b)
        if (Rematar-Llamada $a.h $b $t.video) { if ($S.llamada.ventana) { Vaciar-Caja $a $marca }; return @('hecho', '') }
        if (Pide-Volver) { return @('fallo', 'cancelado') }
        if (-not (Esta-Delante $a.h) -and -not (Menu-Aparte $a.h)) { return @('fallo', 'no_empieza') }   # hay algo que no se conoce delante: no se insiste
        $S.esperaLl = [DateTime]::MinValue
        Registrar 'Llamar: el boton no la empieza, se busca mirando'
    }
    elseif ($a.motivo -and @('no_veo', 'chat_no_carga') -notcontains $a.motivo) { return @('fallo', $a.motivo) }
    # no se puede leer su boton: se busca mirando la pantalla
    if (-not $a.motivo) { if ((Esta-Delante $a.h) -or (Menu-Aparte $a.h)) { [System.Windows.Forms.SendKeys]::SendWait('{ESC}') }; Vaciar-Caja $a $marca }
    $f2 = (Get-Date).AddSeconds(50); if ($fin -gt $f2) { $f2 = $fin }
    $m = Llamar-Mirando $t $f2
    Registrar "Llamar mirando: $(if ($m) { $m } else { 'hecho' })"
    if ($m) { return @('fallo', $m) }
    Poner-Trabajo $t.id 'llamando'
    return @('hecho', '')
}

# ---------- trabajos ----------
function Hacer-Trabajo($t) {
    $script:AbreWA = $null
    $com = [Ayu.Ven]::GetForegroundWindow()
    if ($com -ne (Buscar-Ventana $RX_COM)) { $com = [IntPtr]::Zero }
    $r = @('duda', '')
    try {
        if ($t.accion -eq 'chat') { $r = Ver-Chat $t $com }
        elseif ($t.accion -eq 'llamar') { 
            $ve = $false
            try { $r = Hacer-Llamada $t } finally {
                $script:Cancelable = $false; $S.fuera = $false
                # videollamada: se queda viendola hasta que cuelguen. Si no ha empezado, vuelve
                if ($t.video -and $r[0] -eq 'hecho') { $script:LlVideo = $true; $ve = (Ver-Llamada)[0] -eq 'hecho' }
                if (-not $ve) { $script:LlVideo = $false; Quitar-Boton; Volver-Comunicador $com }
            }
        }
        elseif ($t.accion -eq 'verllamada') { $r = Ver-Llamada }
        elseif ($t.accion -eq 'abrir') { Quitar-Boton; $r = Abrir-WhatsApp $com }
        else {
            # con WhatsApp delante siempre esta «Volver»: si se pulsa antes de que salga el mensaje, no se envia
            Quitar-Boton; Poner-Boton; $script:Cancelable = $true; $S.pedirVolver = $false; $S.fuera = $true
            try { $r = Enviar-Mensaje $t } finally {
                $script:Cancelable = $false; $S.fuera = $false
                if ($r[1] -eq 'cancelado') { Volver-Ahora } else { Quitar-Boton; Volver-Comunicador $com }
            }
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
        if ($S.cola.TryDequeue([ref]$t)) { $S.ocupado = $true; try { Hacer-Trabajo $t } finally { $S.latido = [DateTime]::UtcNow; $S.ocupado = $false } }
        [System.Windows.Forms.Application]::DoEvents()
        # un fallo del boton no puede parar los mensajes, ni al reves
        try { Vigilar-ArranqueWA } catch { $script:AbreWA = $null; Registrar ('Arranque: ' + $_.Exception.Message) }
        try { Vigilar-Boton } catch { Registrar ('Boton: ' + $_.Exception.Message); try { Quitar-Boton } catch { }; Start-Sleep -Milliseconds 500 }
        try { Vigilar-Llamada } catch { Registrar ('Llamada: ' + $_.Exception.Message); Start-Sleep -Milliseconds 300 }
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
    try { Disable-ScheduledTask -TaskName $TAREA -ErrorAction Stop | Out-Null } catch { }
    1..2 | ForEach-Object { Parar-Modo 'Reserva'; Parar-Modo 'Guardian'; Parar-Modo 'Servidor'; Start-Sleep -Milliseconds 300 }
}

# ---------- guardian: Antonio no puede quedarse sin el boton de volver ----------
$MX_SERVIDOR = 'Local\AyudanteComunicadorWhatsApp'; $MX_GUARDIAN = 'Local\AyudanteComunicadorGuardian'; $MX_RESERVA = 'Local\AyudanteComunicadorReserva'
$TAREA = 'Ayudante WhatsApp comunicador'
$COLGADO = 180   # segundos sin dar una vuelta mientras envia: mas que el envio mas lento
$COLGADO_LIBRE = 60   # ... y cuando no esta enviando nada
function Esta-Vivo([string]$nombre) {
    $m = $null
    if ([System.Threading.Mutex]::TryOpenExisting($nombre, [ref]$m)) { $m.Dispose(); return $true }
    return $false
}
function Vigilar-Servidor {
    $fallos = 0; $arranques = 0; $desde = [DateTime]::MinValue; $contesto = $false
    while ($true) {
        if (-not (Esta-Vivo $MX_SERVIDOR)) {
            # da tiempo a arrancar; si falla una y otra vez, espera mas entre intentos
            if (((Get-Date) - $desde).TotalSeconds -ge [Math]::Min(60, 10 + 5 * $arranques)) {
                if ($desde -ne [DateTime]::MinValue) { Registrar 'Guardian: el ayudante estaba cerrado, se arranca' }
                Arrancar 'Servidor'; $desde = Get-Date; $arranques++; $fallos = 0; $contesto = $false
            }
        }
        else {
            $e = Pedir '/mensajes'
            if ($e -and $e.latido -lt $(if ($e.ocupado) { $COLGADO } else { $COLGADO_LIBRE })) { $contesto = $true; $fallos = 0; $arranques = 0; $desde = (Get-Date).AddSeconds(-60) }
            elseif (++$fallos -ge $(if ($contesto) { 6 } else { 15 })) {   # recien arrancado se le da mas tiempo
                Registrar 'Guardian: el ayudante no contesta, se reinicia'; Parar-Modo 'Servidor'; $fallos = 0; $contesto = $false; $desde = (Get-Date).AddSeconds(-60) }
        }
        Start-Sleep -Seconds 2
    }
}
function Poner-Reserva {
    # Windows mira cada minuto si la reserva esta en marcha. No hace falta ser administrador.
    # Mientras funciona no se abre otra (IgnoreNew), asi que no parpadea nada en la pantalla
    try {
        $a = New-ScheduledTaskAction -Execute (Join-Path $PSHOME 'powershell.exe') -Argument (Orden-Ps '-Modo Reserva')
        $d = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(-1) -RepetitionInterval (New-TimeSpan -Minutes 1)
        $c = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
        $q = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
        Register-ScheduledTask -TaskName $TAREA -Action $a -Trigger $d -Settings $c -Principal $q -Force -ErrorAction Stop | Out-Null
        Start-ScheduledTask -TaskName $TAREA -ErrorAction Stop
        return $true
    } catch { Registrar ('Reserva: ' + $_.Exception.Message); return $false }
}
function Poner-Lectura {
    # pide a WhatsApp que deje siempre leer sus botones y casillas, como a un lector de pantalla para ciegos.
    # Sin esto, segun la version, el ayudante no los ve. Vale desde la proxima vez que se abra WhatsApp
    $n = 'WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS'; $x = '--force-renderer-accessibility'
    try {
        $v = [string][Environment]::GetEnvironmentVariable($n, 'User')
        $nuevo = $v -notlike "*$x*"; if ($nuevo) { $v = ($v + ' ' + $x).Trim(); [Environment]::SetEnvironmentVariable($n, $v, 'User') }
        [Environment]::SetEnvironmentVariable($n, $v, 'Process')
        return $nuevo
    } catch { Registrar ('Lectura: ' + $_.Exception.Message); return $false }
}
function Instalar {
    Add-Type -AssemblyName System.Windows.Forms
    try {
        $ps = Join-Path $PSHOME 'powershell.exe'
        Parar-Otros
        # WhatsApp se cierra una vez para que lo tenga en cuenta: el ayudante lo abre otra vez al arrancar
        if (Poner-Lectura) { Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1 }
        $base = "HKCU:\Software\Classes\$PROTO"
        New-Item -Path "$base\shell\open\command" -Force | Out-Null
        Set-ItemProperty -Path $base -Name '(default)' -Value 'URL:Ayudante WhatsApp del comunicador'
        Set-ItemProperty -Path $base -Name 'URL Protocol' -Value ''
        Set-ItemProperty -Path "$base\shell\open\command" -Name '(default)' -Value ('"' + $ps + '" ' + (Orden-Ps '-Modo Enlace -Url "%1"'))
        $l = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Ayudante WhatsApp comunicador.lnk'))
        $l.TargetPath = $ps; $l.Arguments = (Orden-Ps '-Modo Guardian'); $l.WindowStyle = 7; $l.Save()
        Arrancar 'Guardian'
        $reserva = Poner-Reserva
        $ok = $false
        for ($i = 0; $i -lt 40 -and -not $ok; $i++) { Start-Sleep -Milliseconds 500; $e = Pedir '/mensajes'; $ok = $e -and $e.avisos -ne 'iniciando' }
        if (-not $ok) { throw 'el ayudante no ha arrancado. Mira registro.txt en ' + $CARPETA }
        $av = 'Leer mensajes: permitido.'
        if ($e.avisos -ne 'permitido') {
            $av = "FALTA UN PERMISO para leer los mensajes. Se abre ahora Windows: activa «Acceso a las notificaciones» (tambien para aplicaciones de escritorio)."
            Start-Process 'ms-settings:privacy-notifications'
        }
        if (-not $reserva) { $av += "`n`nWindows no ha dejado poner la vigilancia de reserva. El ayudante funciona, pero si se cierra del todo habrá que reiniciar la tablet." }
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
elseif ($Modo -eq 'Reserva') {
    $unico = $false
    $mutex = New-Object System.Threading.Mutex $true, $MX_RESERVA, ([ref]$unico)
    if (-not $unico) { exit }
    while ($true) {
        if (-not (Esta-Vivo $MX_GUARDIAN)) { Registrar 'Reserva: el guardian estaba cerrado, se arranca'; Arrancar 'Guardian'; Start-Sleep -Seconds 15 }
        Start-Sleep -Seconds 3
    }
}
else {
    $unico = $false
    $mutex = New-Object System.Threading.Mutex $true, $MX_SERVIDOR, ([ref]$unico)
    if (-not $unico) { exit }
    try {
        Registrar "Arranca v$VERSION_AY"
        [void](Poner-Lectura)
        Cargar-Windows
        try { $v = [IO.File]::ReadAllText((Join-Path $CARPETA 'volver.txt')).Trim(); if ($v -match '^[ab][di]$') { $S.volver = $v } } catch { }
        try { $v = [IO.File]::ReadAllText((Join-Path $CARPETA 'camara.txt')).Trim(); if ($v -match '^(no|ojos|up)$') { $S.camara = $v } } catch { }
        Leer-Conocido
        Iniciar-Servidor
        Iniciar-Vigia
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
