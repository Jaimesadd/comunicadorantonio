// Imita la ventana de WhatsApp para las pruebas: una web dentro de WebView2, como la app de verdad.
using System; using System.IO; using System.Threading; using System.Windows.Forms; using Microsoft.Web.WebView2.WinForms; using Microsoft.Web.WebView2.Core;
static class P {
 static string D = AppDomain.CurrentDomain.BaseDirectory;
 // ventana de llamada aparte y siempre encima, como la de verdad
 static Form ll; static void Apunta(string t) { File.AppendAllText(D + "llamadas.txt", t + "\n"); }
 static string Modo() { return File.Exists(D + "modo.txt") ? File.ReadAllText(D + "modo.txt").Trim() : "normal"; }
 static void Llamada(string quien, bool video, bool entra) {
  if (ll != null) return; string modo = Modo();
  var f = ll = new Form { Text = modo == "titulo" ? "\u200eWhatsApp" : video ? "Videollamada" : "Llamada de voz", Width = 700, Height = 520, StartPosition = FormStartPosition.CenterScreen, TopMost = true, BackColor = System.Drawing.Color.Black, ForeColor = System.Drawing.Color.White };
  var p = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown }; f.Controls.Add(p);
  var n = new Label { Text = quien, AutoSize = true }; var e = new Label { Text = entra ? (video ? "Videollamada entrante" : "Llamada entrante") : "Sonando…", AutoSize = true }; p.Controls.Add(n); p.Controls.Add(e);
  Func<string, Action, Button> boton = (t, h) => { var b = new Button { Text = t, Width = 200, Height = 50 }; b.Click += delegate { h(); }; p.Controls.Add(b); return b; };
  bool cierra = false; Action fin = () => { cierra = true; f.Close(); }; int s = 0; Button cuelga = null, si = null, no = null;
  Action cogida = () => { var t = new System.Windows.Forms.Timer { Interval = 1000 }; t.Tick += delegate { s++; e.Text = "0:" + s.ToString("00"); }; t.Start(); f.FormClosed += delegate { t.Dispose(); }; };
  Action poner = () => { cuelga = boton("Finalizar\u00a0llamada", () => { Apunta("pulsa colgar"); if (modo != "nocuelga") fin(); }); };
  if (entra) { si = boton("Aceptar", () => { Apunta("contestada"); p.Controls.Remove(si); p.Controls.Remove(no); poner(); cogida(); }); no = boton("Rechazar", () => { Apunta("rechazada"); fin(); }); }
  else { poner(); if (modo == "nocontesta") { var t = new System.Windows.Forms.Timer { Interval = 6000 }; t.Tick += delegate { t.Stop(); p.Controls.Remove(cuelga); e.Text = "No contesta"; boton("Volver a llamar", () => Apunta("OTRA VEZ")); }; t.Start(); }
   else { var t = new System.Windows.Forms.Timer { Interval = 4000 }; t.Tick += delegate { t.Stop(); cogida(); }; t.Start(); } }
  if (modo == "encogida") { f.Deactivate += delegate { if (cuelga != null) cuelga.Visible = false; f.Size = new System.Drawing.Size(300, 200); }; f.Activated += delegate { if (cuelga != null) cuelga.Visible = true; f.Size = new System.Drawing.Size(700, 520); }; }
  f.FormClosing += (o, a) => { if (!cierra && modo == "nocuelga") a.Cancel = true; };
  f.FormClosed += delegate { ll = null; Apunta("fin"); }; Apunta((entra ? "entra|" : "llama|") + quien + "|" + (video ? "video" : "voz")); f.Show(); f.Activate(); }
 [STAThread] static void Main(string[] a) {
  string url = a.Length > 0 ? a[0] : "whatsapp:"; bool uno; var m = new Mutex(true, "WhatsAppFalso", out uno);
  if (!uno) { File.WriteAllText(D + "enlace.tmp", url); if (File.Exists(D + "enlace.txt")) File.Delete(D + "enlace.txt"); File.Move(D + "enlace.tmp", D + "enlace.txt"); return; }
  Application.EnableVisualStyles();
  var f = new Form { Text = "\u200eWhatsApp", Width = 1000, Height = 700 }; var w = new WebView2 { Dock = DockStyle.Fill }; f.Controls.Add(w);
  Action<string> ir = u => { if (f.WindowState == FormWindowState.Minimized) f.WindowState = FormWindowState.Normal; f.Activate();
   string modo = File.Exists(D + "modo.txt") ? File.ReadAllText(D + "modo.txt").Trim() : "normal";
   w.CoreWebView2.ExecuteScriptAsync("abrir(" + "decodeURIComponent('" + Uri.EscapeDataString(u).Replace("'", "%27") + "'),'" + modo + "')"); };
  f.Load += async delegate {
   var env = await CoreWebView2Environment.CreateAsync(null, D + "datos"); await w.EnsureCoreWebView2Async(env);
   w.CoreWebView2.WebMessageReceived += (s, e) => { string x = e.TryGetWebMessageAsString(); if (x.StartsWith("llama|")) { var q = x.Split('|'); Llamada(q[1], q[2] == "video", false); } else File.AppendAllText(D + "enviados.txt", x.Replace("\n", "\\n") + "\n"); };
   w.CoreWebView2.NavigationCompleted += delegate { ir(url); };
   w.CoreWebView2.Navigate(new Uri(D + "falso.html").AbsoluteUri);
   var t = new System.Windows.Forms.Timer { Interval = 150 }; t.Tick += delegate { try { if (File.Exists(D + "entra.txt")) { string u = File.ReadAllText(D + "entra.txt"); File.Delete(D + "entra.txt"); if (u.Trim() == "fin") { if (ll != null) ll.Close(); } else Llamada(u.Trim(), true, true); } if (File.Exists(D + "enlace.txt")) { string u = File.ReadAllText(D + "enlace.txt"); File.Delete(D + "enlace.txt"); ir(u); } } catch (IOException) { } }; t.Start(); };
  Application.Run(f); GC.KeepAlive(m);
 }
}
