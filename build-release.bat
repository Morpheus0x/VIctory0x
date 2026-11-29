@echo off
rem Builds and deploys the shipping victory.exe to a game directory:
rem   build-release.bat <game-dir> [repo]
rem <game-dir> holds game_scarlett_master.exe. The build is the release
rem profile, no diagnostics feature, symbols stripped; victory.exe and the
rem D3D12 runtime folder are written into <game-dir>, replacing the previous
rem ones. Run it there with cache and data dirs:
rem   victory.exe --cache-dir <dir> --data-dir <dir>
rem (the title beside victory.exe is run; cache and data are the only paths
rem a shipping build needs). The repository defaults to the current directory.
setlocal EnableExtensions
set "GAMEDIR=%~1"
if not defined GAMEDIR goto usage
for %%I in ("%GAMEDIR%\.") do set "GAMEDIR=%%~fI"
if not exist "%GAMEDIR%\game_scarlett_master.exe" (
  echo [!] game_scarlett_master.exe not found in %GAMEDIR%
  goto fail
)
set "REPO=%~2"
if not defined REPO set "REPO=%CD%"
if not exist "%REPO%\Cargo.toml" (
  echo [!] no Cargo.toml in %REPO% - run this from the repository, or pass it as the second argument
  goto fail
)
where cargo >nul 2>nul
if errorlevel 1 (
  echo [!] cargo is not on PATH - install Rust from https://rustup.rs
  goto fail
)
goto build

:usage
echo usage: %~nx0 ^<game-dir^> [repo]
echo.
echo   game-dir   folder holding game_scarlett_master.exe (deploy target)
echo   repo       repository root (default: the current directory)
exit /b 2

:build

echo [1/4] pulling the current branch from its remote
where git >nul 2>nul
if errorlevel 1 (
  echo [!] git is not on PATH - building the checkout as it is
  goto update-done
)
set "BRANCH="
for /f "delims=" %%b in ('git -C "%REPO%" rev-parse --abbrev-ref HEAD 2^>nul') do set "BRANCH=%%b"
if not defined BRANCH (
  echo [!] %REPO% is not a git checkout - building it as it is
  goto update-done
)
set "BEFORE="
for /f "delims=" %%h in ('git -C "%REPO%" rev-parse --short HEAD 2^>nul') do set "BEFORE=%%h"
echo      branch %BRANCH%, HEAD %BEFORE%
rem The branch's own ref on origin, not whatever upstream `git pull` was
rem pointed at (a stale or different remote made it report "up to date"
rem while origin/%BRANCH% had moved on).
echo      fetching origin/%BRANCH%
git -C "%REPO%" fetch --prune origin "%BRANCH%"
if errorlevel 1 goto update-failed
git -C "%REPO%" rev-parse --verify --quiet "origin/%BRANCH%" >nul
if errorlevel 1 (
  echo [!] origin has no branch %BRANCH%
  goto update-failed
)
git -C "%REPO%" rebase --autostash "origin/%BRANCH%"
if errorlevel 1 goto update-failed
set "AFTER="
for /f "delims=" %%h in ('git -C "%REPO%" rev-parse --short HEAD 2^>nul') do set "AFTER=%%h"
if /i "%BEFORE%"=="%AFTER%" (
  echo      %BRANCH% already at origin/%BRANCH% (%AFTER%)
) else (
  echo      %BRANCH% updated %BEFORE% -^> %AFTER%
)
goto update-done
:update-failed
echo [!] could not update %BRANCH% from its remote - solve it (git status), then build again
goto fail
:update-done

echo [2/4] building victory.exe (release, no diagnostics, symbols stripped)
rem The D3D12 Agility SDK runtime, beside the executable (Windows 10 needs it)
cargo run --quiet --manifest-path "%REPO%\Cargo.toml" -p xtask -- agility
if errorlevel 1 (
  echo [!] xtask agility failed
  goto fail
)
set "RUSTFLAGS=-C strip=symbols"
cargo build --locked --manifest-path "%REPO%\Cargo.toml" --profile release -p victory
if errorlevel 1 (
  echo [!] the release build failed
  goto fail
)

echo [3/4] checking the build
set "EXE=%REPO%\target\release\victory.exe"
if not exist "%EXE%" (
  echo [!] cargo reported success but %EXE% is missing
  goto fail
)
if not exist "%REPO%\target\release\D3D12\D3D12Core.dll" (
  echo [!] no target\release\D3D12\D3D12Core.dll - Windows 10 needs the Agility runtime
  goto fail
)

echo [4/4] deploying to %GAMEDIR%
if /i not "%EXE%"=="%GAMEDIR%\victory.exe" (
  copy /y "%EXE%" "%GAMEDIR%\victory.exe" >nul
  if errorlevel 1 (
    echo [!] could not write %GAMEDIR%\victory.exe - close the game and try again
    goto fail
  )
)
xcopy /e /i /y /q "%REPO%\target\release\D3D12" "%GAMEDIR%\D3D12" >nul
if errorlevel 1 (
  echo [!] could not write %GAMEDIR%\D3D12
  goto fail
)
echo.
echo [OK] RELEASE BUILD DEPLOYED
echo      %GAMEDIR%\victory.exe  (+ D3D12\)
echo      run: victory.exe --cache-dir ^<dir^> --data-dir ^<dir^>
echo.
pause
endlocal & exit /b 0

:fail
echo.
echo [X] RELEASE BUILD FAILED
echo.
pause
endlocal & exit /b 2
