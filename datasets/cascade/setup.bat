@echo off
rem Download the cascade warehouse (a DuckDB file) into this directory.
rem Needs: curl, certutil (both ship with Windows 10+).
setlocal
cd /d "%~dp0"

set TAG=cascade-v1
set ASSET=cascade.duckdb
set SHA256=fb9b24ce199db1b1f0a8e52f5f81f1f68dd0e92214314ae46049d96d48af15ec
set URL=https://github.com/leogodin217/fabulexa_complex_queries/releases/download/%TAG%/%ASSET%
set OUT=warehouse.duckdb

if exist "%OUT%" (
  call :verify "%OUT%" && (echo %OUT% already present and verified & exit /b 0)
)

echo downloading %URL%
curl -L --fail --progress-bar -o "%OUT%.part" "%URL%" || exit /b 1
call :verify "%OUT%.part" || (
  del "%OUT%.part"
  echo sha256 mismatch - download discarded 1>&2
  exit /b 1
)
move /y "%OUT%.part" "%OUT%" >nul
echo ok: %OUT%
exit /b 0

:verify
for /f "skip=1 tokens=* delims=" %%h in ('certutil -hashfile "%~1" SHA256') do (
  if /i "%%h"=="%SHA256%" exit /b 0
  goto :verify_fail
)
:verify_fail
exit /b 1
