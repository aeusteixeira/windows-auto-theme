@echo off
REM Instalador do windows-auto-theme. Duplo clique para rodar.
REM Sem acentos: o console usa code page 850 e embaralharia os caracteres.
setlocal
cd /d "%~dp0"

echo.
echo   ============================================
echo    windows-auto-theme
echo    tema claro/escuro conforme o sol
echo   ============================================
echo.

if not exist "%~dp0config.json" (
    echo   ERRO: config.json nao encontrado nesta pasta.
    echo.
    pause
    exit /b 1
)

echo   Local configurado:
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "$c = Get-Content '%~dp0config.json' -Raw | ConvertFrom-Json; Write-Host ([string]::Format([cultureinfo]::InvariantCulture, '     {0}  ({1}, {2})', $c.city, $c.lat, $c.lon))"
echo.
echo   Se nao for a sua cidade, cancele com Ctrl+C, edite o
echo   config.json e rode este instalador de novo.
echo.
pause

echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0auto-theme.ps1" -Install
if errorlevel 1 (
    echo.
    echo   A instalacao falhou. Veja a mensagem acima.
    echo.
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0auto-theme.ps1" -Status

echo   Pronto. Nao precisa deixar nada aberto: quem cuida da troca
echo   e o Agendador de Tarefas do Windows.
echo.
echo   Para remover depois, rode desinstalar.bat
echo.
pause
