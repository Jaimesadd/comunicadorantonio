// Imita la ventana de WhatsApp para las pruebas: una web dentro de WebView2, como la app de verdad.
using System; using System.IO; using System.Threading; using System.Windows.Forms; using Microsoft.Web.WebView2.WinForms; using Microsoft.Web.WebView2.Core;
static class P {
 static string D = AppDomain.CurrentDomain.BaseDirectory;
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
   w.CoreWebView2.WebMessageReceived += (s, e) => File.AppendAllText(D + "enviados.txt", e.TryGetWebMessageAsString().Replace("\n", "\\n") + "\n");
   w.CoreWebView2.NavigationCompleted += delegate { ir(url); };
   w.CoreWebView2.Navigate(new Uri(D + "falso.html").AbsoluteUri);
   var t = new System.Windows.Forms.Timer { Interval = 150 }; t.Tick += delegate { try { if (File.Exists(D + "enlace.txt")) { string u = File.ReadAllText(D + "enlace.txt"); File.Delete(D + "enlace.txt"); ir(u); } } catch (IOException) { } }; t.Start(); };
  Application.Run(f); GC.KeepAlive(m);
 }
}
