$ErrorActionPreference = 'Stop'
$d = 'C:\falso'; New-Item -ItemType Directory -Force $d | Out-Null
$v = '1.0.2903.40'
Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$v/microsoft.web.webview2.$v.nupkg" -OutFile "$env:TEMP\wv.zip" -UseBasicParsing
Expand-Archive "$env:TEMP\wv.zip" "$env:TEMP\wv" -Force
Copy-Item (Get-ChildItem "$env:TEMP\wv\lib\net4*\*.dll" | Where-Object Name -match 'Core.dll|WinForms.dll') $d
Copy-Item "$env:TEMP\wv\runtimes\win-x64\native\WebView2Loader.dll" $d
Copy-Item "$PSScriptRoot\falso.html" $d
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /out:$d\WhatsApp.exe /r:$d\Microsoft.Web.WebView2.Core.dll /r:$d\Microsoft.Web.WebView2.WinForms.dll /r:System.Windows.Forms.dll /lib:"$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\WPF" /r:PresentationFramework.dll /r:PresentationCore.dll /r:WindowsBase.dll /r:System.Xaml.dll "$PSScriptRoot\WhatsAppFalso.cs"
if ($LASTEXITCODE) { throw 'no compila' }
$b = 'HKCU:\Software\Classes\whatsapp'
New-Item "$b\shell\open\command" -Force | Out-Null
Set-ItemProperty $b -Name 'URL Protocol' -Value ''
Set-ItemProperty "$b\shell\open\command" -Name '(default)' -Value "`"$d\WhatsApp.exe`" `"%1`""
$n = 'HKCU:\Software\Classes\AppUserModelId\WhatsAppFalso'
New-Item $n -Force | Out-Null; Set-ItemProperty $n -Name DisplayName -Value 'WhatsApp'
New-Item 'HKLM:\Software\Policies\Microsoft\Edge' -Force | Out-Null; Set-ItemProperty 'HKLM:\Software\Policies\Microsoft\Edge' HideFirstRunExperience 1 -Type DWord; Set-ItemProperty 'HKLM:\Software\Policies\Microsoft\Edge' TranslateEnabled 0 -Type DWord
# en Server 2022 el sonido viene apagado, y sin el Windows no sabe que hay un video sonando
Start-Service Audiosrv; "Sonido: $((Get-Service Audiosrv).Status)"
"Windows: $((Get-CimInstance Win32_OperatingSystem).Caption)  PowerShell $($PSVersionTable.PSVersion)"
