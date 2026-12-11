@echo off
setlocal
title CraqueFC - Preview ao Vivo
color 0A

echo ==================================================
echo    INICIANDO CRAQUEFC - PREVIEW AO VIVO (FLUTTER)
echo ==================================================
echo.

cd /d "%~dp0frontend"
if errorlevel 1 (
    echo [ERRO] Pasta frontend nao encontrada.
    pause
    exit /b 1
)

set "FLUTTER=%USERPROFILE%\development\flutter\bin\flutter.bat"
if not exist "%FLUTTER%" (
    echo [ERRO] Flutter nao encontrado no caminho configurado:
    echo %FLUTTER%
    pause
    exit /b 1
)

echo [1/3] Baixando dependencias do projeto...
call "%FLUTTER%" pub get
if errorlevel 1 (
    echo [ERRO] Nao foi possivel baixar as dependencias.
    pause
    exit /b 1
)

echo.
echo [2/3] Abrindo o Visual Studio Code na pasta do projeto...
where code >nul 2>nul
if errorlevel 1 (
    echo [AVISO] Comando "code" nao encontrado; abrindo o app sem iniciar o VS Code.
) else (
    start "" code .
)

echo.
echo [3/3] Abrindo o App no Microsoft Edge com Hot Reload...
echo DICA: No Edge, pressione F12 e Ctrl+Shift+M para emular um celular.
echo No terminal, aperte 'r' para atualizar ou 'R' para reiniciar.
echo.

call "%FLUTTER%" run -d edge --web-port 8080
set "EXIT_CODE=%ERRORLEVEL%"
if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERRO] Flutter terminou com codigo %EXIT_CODE%.
)

pause
exit /b %EXIT_CODE%
