; =====================================================================
;  Ayudante de WhatsApp para el Comunicador de Antonio  (AutoHotkey v2)
;
;  Qué hace:
;   - El comunicador abre enlaces "antonio-wa://..." y Windows se los
;     pasa a este ayudante.
;   - antonio-wa://send/?phone=34...&text=...  -> abre el chat en WhatsApp
;     con el texto, pulsa Enviar y vuelve al comunicador.
;   - antonio-wa://chat/?phone=34...           -> abre el chat y pone un
;     botón grande "Volver al comunicador". Si pasan 2 minutos sin
;     actividad, vuelve solo.
;
;  Instalación: doble clic en este archivo UNA vez (con AutoHotkey v2
;  instalado). Sale un aviso "Ayudante instalado". Nada más.
;  No guarda ni envía nada a ningún otro sitio.
; =====================================================================
#Requires AutoHotkey v2.0
#SingleInstance Off
SetTitleMatchMode "RegEx"
WA := "^WhatsApp$"                       ; ventana de la app de WhatsApp (título exacto)

PROTO      := "antonio-wa"
TITULO_COM := "Comunicador de Antonio"   ; título de la ventana del comunicador
ESPERA_CHAT := 2500                      ; ms que espera a que cargue el chat
INACTIVO   := 120000                     ; 2 minutos sin actividad -> volver

if (A_Args.Length = 0) {
    Instalar()
    ExitApp
}

url := A_Args[1]
if !RegExMatch(url, "i)^" PROTO "://(send|chat)/?\?(.*)$", &m)
    ExitApp
accion := m[1], query := m[2]
phone := RegExMatch(query, "(?:^|&)phone=(\d+)", &p) ? p[1] : ""
text  := RegExMatch(query, "(?:^|&)text=([^&]*)", &t) ? t[1] : ""   ; ya viene codificado
if (phone = "")
    ExitApp

; Abre el chat en la app de WhatsApp de Windows
Run "whatsapp://send?phone=" phone (text != "" ? "&text=" text : "")
if !WinWait(WA, , 15) {
    Volver()
    ExitApp
}
WinActivate WA
WinWaitActive WA, , 5
Sleep ESPERA_CHAT

if (accion = "send") {
    if (text != "")
        Send "{Enter}"            ; pulsa Enviar
    Sleep 1500
    Volver()
    ExitApp
}

; --- Ver chat: botón grande para volver ---
g := Gui("+AlwaysOnTop -Caption +ToolWindow +Border")
g.BackColor := "111111"
g.SetFont("s26 bold cWhite", "Segoe UI")
b := g.AddButton("w420 h150", "⬅  Volver al comunicador")
b.OnEvent("Click", (*) => (Volver(), ExitApp()))
g.Show("x" (A_ScreenWidth - 450) " y" (A_ScreenHeight - 230) " NoActivate")
SetTimer Vigilar, 1000
return

Vigilar() {
    global INACTIVO, WA
    if (A_TimeIdlePhysical > INACTIVO) || !WinExist(WA) {
        Volver()
        ExitApp
    }
}

Volver() {
    global TITULO_COM, WA
    try WinMinimize WA
    if WinExist(TITULO_COM)
        WinActivate TITULO_COM
}

Instalar() {
    global PROTO
    exe := A_IsCompiled ? '"' A_ScriptFullPath '"' : '"' A_AhkPath '" "' A_ScriptFullPath '"'
    base := "HKCU\Software\Classes\" PROTO
    RegWrite "URL:Ayudante WhatsApp del comunicador", "REG_SZ", base
    RegWrite "", "REG_SZ", base, "URL Protocol"
    RegWrite exe ' "%1"', "REG_SZ", base "\shell\open\command"
    MsgBox "Ayudante instalado.`n`nAhora, en el comunicador: Más opciones › Ajustes › Más ajustes › «Ayudante de WhatsApp» = Sí.", "Comunicador de Antonio"
}
