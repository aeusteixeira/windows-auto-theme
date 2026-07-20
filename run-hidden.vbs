' Lancador silencioso do auto-theme.ps1.
'
' A tarefa agendada chama este .vbs em vez de chamar o powershell.exe direto.
' Motivo: sem direitos de administrador a tarefa precisa rodar como
' "Interactive", e nesse modo o powershell.exe pisca uma janela de console a
' cada execucao. O Run com intWindowStyle = 0 abaixo roda de fato oculto.
Option Explicit

Dim shell, fso, here, ps1
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

here = fso.GetParentFolderName(WScript.ScriptFullName)
ps1 = fso.BuildPath(here, "auto-theme.ps1")

' 0 = janela oculta, False = nao espera terminar
shell.Run "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File """ & ps1 & """", 0, False
