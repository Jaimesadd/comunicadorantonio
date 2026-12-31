# Pone la pantalla como la de la tablet: mucha resolucion y todo ampliado (Surface: 200 %). Los equipos de prueba vienen al 100 %.
param([int]$Pasos = 4)
$ErrorActionPreference = 'Stop'
foreach ($r in @(2560, 1600), @(1920, 1200), @(1920, 1080)) { try { Set-DisplayResolution -Width $r[0] -Height $r[1] -Force -ErrorAction Stop; break } catch { "sin $($r -join 'x')" } }
Start-Sleep 3
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class Esc {
 [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint f, out uint p, out uint m);
 [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint f, ref uint p, byte[] a, ref uint m, byte[] b, IntPtr z);
 [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(byte[] b);
 [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(byte[] b);
 static byte[] Pk(int tipo, int n, byte[] p) { var b = new byte[n]; BitConverter.GetBytes(tipo).CopyTo(b, 0); BitConverter.GetBytes(n).CopyTo(b, 4); Array.Copy(p, 0, b, 8, 12); return b; }
 public static string Poner(int pasos) { uint p, m; GetDisplayConfigBufferSizes(2, out p, out m); var a = new byte[72 * p]; var b = new byte[64 * m]; int r = QueryDisplayConfig(2, ref p, a, ref m, b, IntPtr.Zero); if (r != 0) return "query " + r;
  var g = Pk(-3, 32, a); r = DisplayConfigGetDeviceInfo(g); int min = BitConverter.ToInt32(g, 20), cur = BitConverter.ToInt32(g, 24), max = BitConverter.ToInt32(g, 28);
  int quiero = Math.Min(max, min + pasos); var s = Pk(-4, 24, a); BitConverter.GetBytes(quiero).CopyTo(s, 20); int q = DisplayConfigSetDeviceInfo(s);
  return "get " + r + " min " + min + " cur " + cur + " max " + max + " pongo " + quiero + " set " + q; }
 [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
 [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(long p, uint f);
 [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int t, out uint x, out uint y);
 public static uint Dpi() { SetThreadDpiAwarenessContext(new IntPtr(-3)); uint x, y; GetDpiForMonitor(MonitorFromPoint(0, 1), 0, out x, out y); return x; }
}
'@
[Esc]::Poner($Pasos); Start-Sleep 4
"Pantalla: $((Get-DisplayResolution) -join ' ') a $([Esc]::Dpi() / 96 * 100) %"
if ([Esc]::Dpi() -le 96) { throw 'no se ha podido ampliar la pantalla' }
