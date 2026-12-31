// Imita la ventana de WhatsApp para las pruebas: una web dentro de WebView2, como la app de verdad.
using System; using System.IO; using System.Threading; using System.Windows.Forms; using Microsoft.Web.WebView2.WinForms; using Microsoft.Web.WebView2.Core; using W = System.Windows; using C = System.Windows.Controls;
static class P {
 static string D = AppDomain.CurrentDomain.BaseDirectory;
 // ventana de llamada aparte y siempre encima, como la de verdad
 static W.Window ll; static void Apunta(string t) { File.AppendAllText(D + "llamadas.txt", t + "\n"); }
 static string Modo() { return File.Exists(D + "modo.txt") ? File.ReadAllText(D + "modo.txt").Trim() : "normal"; }
 static void Cada(int ms, Func<bool> h) { var t = new System.Windows.Forms.Timer { Interval = ms }; t.Tick += delegate { if (!h()) t.Dispose(); }; t.Start(); }
 static void Llamada(string quien, bool video, bool entra) {
  if (ll != null) return; string modo = Modo();
  var f = ll = new W.Window { Title = modo == "titulo" ? "\u200eWhatsApp" : video ? "Videollamada" : "Llamada de voz", Width = 700, Height = 520, WindowStartupLocation = W.WindowStartupLocation.CenterScreen, Topmost = true, Background = W.Media.Brushes.Black };
  var p = new C.StackPanel(); f.Content = p; var n = new C.TextBlock { Text = quien, Foreground = W.Media.Brushes.White }; var e = new C.TextBlock { Text = entra ? (video ? "Videollamada entrante" : "Llamada entrante") : "Sonando…", Foreground = W.Media.Brushes.White }; p.Children.Add(n); p.Children.Add(e);
  Func<string, Action, C.Button> boton = (t, h) => { var b = new C.Button { Content = t, Width = 200, Height = 50 }; b.Click += delegate { h(); }; p.Children.Add(b); return b; };
  if (modo == "cabmuda") { f.Title = "Aida"; n.Text = "Aida"; e.Text = "..."; f.Closed += delegate { ll = null; Apunta("fin"); }; Apunta("llama|" + quien + "|" + (video ? "video" : "voz")); f.Show(); f.Activate(); return; }
  bool cierra = false; Action fin = () => { cierra = true; f.Close(); }; int s = 0; C.Button cuelga = null, si = null, no = null;
  Action cogida = () => Cada(1000, () => { s++; e.Text = "0:" + s.ToString("00"); return ll == f; });
  Action poner = () => { cuelga = boton("Finalizar\u00a0llamada", () => { Apunta("pulsa colgar"); if (modo != "nocuelga") fin(); }); };
  if (entra) { si = boton("Aceptar", () => { Apunta("contestada"); p.Children.Remove(si); p.Children.Remove(no); poner(); cogida(); }); no = boton("Rechazar", () => { Apunta("rechazada"); fin(); }); }
  else { poner();
   if (modo == "nocontesta") Cada(6000, () => { p.Children.Remove(cuelga); e.Text = "No contesta"; boton("Volver a llamar", () => Apunta("OTRA VEZ")); return false; });
   else Cada(4000, () => { if (ll == f) cogida(); return false; }); }
  if (modo == "encogida") { f.Deactivated += delegate { if (cuelga != null) cuelga.Visibility = W.Visibility.Collapsed; f.Width = 300; f.Height = 200; }; f.Activated += delegate { if (cuelga != null) cuelga.Visibility = W.Visibility.Visible; f.Width = 700; f.Height = 520; }; }
  f.Closing += (o, a) => { if (!cierra && modo == "nocuelga") a.Cancel = true; };
  f.Closed += delegate { ll = null; Apunta("fin"); }; Apunta((entra ? "entra|" : "llama|") + quien + "|" + (video ? "video" : "voz")); f.Show(); f.Activate(); }
 [System.Runtime.InteropServices.DllImport("shcore.dll")] static extern int SetProcessDpiAwareness(int v);
 [STAThread] static void Main(string[] a) {
  SetProcessDpiAwareness(2); // como el de verdad: nitido con la pantalla ampliada
  string url = a.Length > 0 ? a[0] : "whatsapp:"; bool uno; var m = new Mutex(true, "WhatsAppFalso", out uno);
  if (!uno) { File.WriteAllText(D + "enlace.tmp", url); if (File.Exists(D + "enlace.txt")) File.Delete(D + "enlace.txt"); File.Move(D + "enlace.tmp", D + "enlace.txt"); return; }
  Application.EnableVisualStyles();
  var f = new Form { Text = "\u200eWhatsApp", Width = 1000, Height = 700 }; using (var g = f.CreateGraphics()) if (g.DpiX > 96) f.WindowState = FormWindowState.Maximized; var w = new WebView2 { Dock = DockStyle.Fill }; f.Controls.Add(w);
  Action<string> ir = u => { if (f.WindowState == FormWindowState.Minimized) f.WindowState = FormWindowState.Normal; f.Activate(); w.Focus();
   string modo = File.Exists(D + "modo.txt") ? File.ReadAllText(D + "modo.txt").Trim() : "normal";
   w.CoreWebView2.ExecuteScriptAsync("abrir(" + "decodeURIComponent('" + Uri.EscapeDataString(u).Replace("'", "%27") + "'),'" + modo + "')"); };
  f.Load += async delegate {
   var env = await CoreWebView2Environment.CreateAsync(null, D + "datos"); await w.EnsureCoreWebView2Async(env);
   w.CoreWebView2.WebMessageReceived += (s, e) => { string x = e.TryGetWebMessageAsString(); if (x.StartsWith("toca|")) File.AppendAllText(D + "tocado.txt", x + "\n"); else if (x.StartsWith("llama|")) { var q = x.Split('|'); Llamada(q[1], q[2] == "video", false); } else File.AppendAllText(D + "enviados.txt", x.Replace("\n", "\\n") + "\n"); };
   w.CoreWebView2.NavigationCompleted += delegate { ir(url); };
   w.CoreWebView2.Navigate(new Uri(D + "falso.html").AbsoluteUri);
   var t = new System.Windows.Forms.Timer { Interval = 150 }; t.Tick += delegate { try { if (File.Exists(D + "entra.txt")) { string u = File.ReadAllText(D + "entra.txt"); File.Delete(D + "entra.txt"); if (u.Trim() == "fin") { if (ll != null) ll.Close(); } else Llamada(u.Trim(), true, true); } if (File.Exists(D + "enlace.txt")) { string u = File.ReadAllText(D + "enlace.txt"); File.Delete(D + "enlace.txt"); ir(u); } } catch (IOException) { } }; t.Start(); };
  Application.Run(f); GC.KeepAlive(m);
 }
}
