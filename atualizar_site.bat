@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

echo ==================================================
echo   CraqueFC - Atualizacao Automatica GitHub Pages
echo ==================================================
echo.

where git >nul 2>&1
if errorlevel 1 (
    echo [ERRO] Git nao encontrado no PATH do Windows.
    echo Instale o Git em https://git-scm.com/downloads e tente novamente.
    pause
    exit /b 1
)

if not exist ".git" (
    echo [ERRO] Esta pasta ainda nao esta conectada a um repositorio Git.
    echo Rode:
    echo   git init
    echo   git branch -M main
    echo   git remote add origin https://github.com/SEU-USUARIO/craquefc.git
    pause
    exit /b 1
)

echo [1/3] Adicionando alteracoes...
git add .

echo [2/3] Criando commit ("Atualizacao CraqueFC")...
git diff --cached --quiet
if errorlevel 1 (
    git commit -m "Atualizacao CraqueFC"
    if errorlevel 1 (
        echo [ERRO] Falha ao criar o commit.
        pause
        exit /b 1
    )
) else (
    echo Nenhuma alteracao pendente para novo commit. Prosseguindo para o push...
)

echo [3/3] Enviando para branch main...
git push origin main
if errorlevel 1 (
    echo [ERRO] Falha ao enviar para o GitHub. Verifique suas credenciais ou remote origin.
    pause
    exit /b 1
)

set "REMOTE_URL="
for /f "delims=" %%i in ('git config --get remote.origin.url 2^>nul') do set "REMOTE_URL=%%i"

set "ACTIONS_URL=https://github.com"
set "PAGES_URL="

if not "!REMOTE_URL!"=="" (
    set "CLEAN_URL=!REMOTE_URL:git@github.com:=https://github.com/!"
    if "!CLEAN_URL:~-4!"==".git" set "CLEAN_URL=!CLEAN_URL:~0,-4!"
    set "ACTIONS_URL=!CLEAN_URL!/actions"

    set "NO_HTTPS=!CLEAN_URL:https://github.com/=!"
    for /f "tokens=1,2 delims=/" %%a in ("!NO_HTTPS!") do (
        set "GH_USER=%%a"
        set "GH_REPO=%%b"
    )
    if not "!GH_USER!"=="" (
        if /i "!GH_REPO!"=="!GH_USER!.github.io" (
            set "PAGES_URL=https://!GH_USER!.github.io/"
        ) else if not "!GH_REPO!"=="" (
            set "PAGES_URL=https://!GH_USER!.github.io/!GH_REPO!/"
        )
    )
)

echo.
echo ==================================================
echo   Push concluido! Deploy iniciado no GitHub Actions.
echo   Actions: !ACTIONS_URL!
if not "!PAGES_URL!"=="" echo   Site:    !PAGES_URL!
echo ==================================================
echo.

start "" "!ACTIONS_URL!"
if not "!PAGES_URL!"=="" (
    timeout /t 2 /nobreak >nul
    start "" "!PAGES_URL!"
)

echo Aguarde ~2-3 minutos para o GitHub Actions finalizar o build Flutter Web.
pause
