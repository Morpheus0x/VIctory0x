@echo off
rem Builds the shipping victory.exe: release profile, no diagnostics feature,
rem symbols stripped, staged with the D3D12 runtime in target\release-ship.
rem Copy the CONTENTS of that folder (victory.exe and D3D12\) to the game
rem directory, then run:
rem   victory.exe --cache-dir <dir> --data-dir <dir>
rem (the title beside victory.exe is run; cache and data are the only paths
rem a shipping build needs).
setlocal EnableExtensions
set "REPO=%~1"
if not defined REPO set "REPO=%CD%"
if not exist "%REPO%\Cargo.toml" (
  echo [!] no Cargo.toml in %REPO% - run this from the repository, or pass it as the first argument
  goto fail
)
where cargo >nul 2>nul
if errorlevel 1 (
  echo [!] cargo is not on PATH - install Rust from https://rustup.rs
  goto fail
)

echo [1/3] pulling the current branch from its remote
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
git -C "%REPO%" rev-parse --abbrev-ref "@{u}" >nul 2>nul
if errorlevel 1 (
  git -C "%REPO%" fetch --quiet origin
  if errorlevel 1 goto update-failed
  git -C "%REPO%" rebase --autostash "origin/%BRANCH%"
) else (
  git -C "%REPO%" pull --rebase --autostash --quiet
)
if errorlevel 1 goto update-failed
echo      %BRANCH% is up to date with its remote
goto update-done
:update-failed
echo [!] could not update %BRANCH% from its remote - solve it (git status), then build again
goto fail
:update-done

echo [2/3] building victory.exe (release, no diagnostics, symbols stripped)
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

echo [3/3] staging the shipping folder
set "EXE=%REPO%\target\release\victory.exe"
if not exist "%EXE%" (
  echo [!] cargo reported success but %EXE% is missing
  goto fail
)
set "SHIP=%REPO%\target\release-ship"
if exist "%SHIP%" rmdir /s /q "%SHIP%"
mkdir "%SHIP%"
copy /y "%EXE%" "%SHIP%\victory.exe" >nul
if errorlevel 1 (
  echo [!] could not copy victory.exe to %SHIP%
  goto fail
)
if exist "%REPO%\target\release\D3D12" (
  xcopy /e /i /y /q "%REPO%\target\release\D3D12" "%SHIP%\D3D12" >nul
  if errorlevel 1 (
    echo [!] could not copy the D3D12 runtime to %SHIP%
    goto fail
  )
) else (
  echo [!] no target\release\D3D12 - Windows 10 will refuse the D3D12 runtime
)
echo.
echo [OK] RELEASE BUILD SUCCEEDED
echo      %SHIP%\victory.exe  (copy it and the D3D12 folder to the game directory)
echo.
pause
endlocal & exit /b 0

:fail
echo.
echo [X] RELEASE BUILD FAILED
echo.
pause
endlocal & exit /b 2
