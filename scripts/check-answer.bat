@echo off
rem Check your answer to an exercise, and say in plain words what is right and
rem what is not. It does not show the answer.
rem   scripts\check-answer.bat <dataset> <exercise>              checks my_query.sql
rem   scripts\check-answer.bat <dataset> <exercise> <query.sql>  checks another file
rem <exercise> is the number of the exercise (01) or the name of its folder.
rem Exits 0 only when everything is right.
rem Needs: duckdb.exe on PATH; datasets\<dataset>\setup.bat run once.
setlocal
cd /d "%~dp0.."
if "%~2"=="" (echo usage: scripts\check-answer.bat dataset exercise [query.sql] 1>&2 & exit /b 2)
set db=datasets\%~1\warehouse.duckdb
set name=
if exist "exercises\%~1\%~2\" set name=%~2
if not defined name for /d %%d in ("exercises\%~1\%~2-*") do set name=%%~nxd
if not defined name (echo no exercise %~2 in exercises\%~1 1>&2 & exit /b 2)
set check=exercises\%~1\checks\%name%.sql
set query=%~3
if not defined query set query=exercises\%~1\%name%\my_query.sql
where duckdb >nul 2>nul
if errorlevel 1 (echo duckdb is not installed, or not on your PATH: see exercises\%~1\README.md 1>&2 & exit /b 2)
if not exist "%db%" (echo no %db% - run datasets\%~1\setup.bat first 1>&2 & exit /b 2)
if not exist "%check%" (echo no %check% 1>&2 & exit /b 2)
if not exist "%query%" (echo no such file: %query% 1>&2 & exit /b 2)

set "answer=%TEMP%\fcq-answer-%RANDOM%.json"
set "said=%TEMP%\fcq-said-%RANDOM%.txt"
rem A single quote in the path is written twice inside SQL.
set "answer_sql=%answer:'=''%"
echo Checking %query%
echo.
duckdb -readonly -jsonlines "%db%" < "%query%" > "%answer%"
if errorlevel 1 goto :query_failed
(
  echo set variable answer_file = '%answer_sql%';
  type "%check%"
) | duckdb -readonly "%db%" > "%said%" 2>&1
if errorlevel 1 goto :unreadable
type "%said%"
findstr /b /c:"All right." "%said%" >nul
set rc=%errorlevel%
del "%answer%" "%said%" 2>nul
exit /b %rc%

:query_failed
del "%answer%" 2>nul
echo.
echo DuckDB could not run your query. Its message is above. The ^^ points at the place where it stopped.
exit /b 1

:unreadable
echo Your query runs, but I cannot read its result. Keep only the query in the file: no second query, and no lines that begin with a dot.
echo If that is so already, the fault is in the check and not in your query. DuckDB said:
findstr /i "error" "%said%"
del "%answer%" "%said%" 2>nul
exit /b 1
