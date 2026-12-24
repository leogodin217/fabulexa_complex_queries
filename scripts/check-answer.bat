@echo off
rem Check your answer to an exercise, and say in plain words what is right and
rem what is not. It does not show the answer.
rem   scripts\check-answer.bat <dataset> <exercise>              checks my_query.sql
rem   scripts\check-answer.bat <dataset> <exercise> <query.sql>  checks another file
rem <exercise> is the number of the exercise (01) or the name of its folder.
rem An exercise with a query for each step has numbered files (1-name.sql, 2a-name.sql)
rem in place of my_query.sql. All of them are checked, or the one file you name, or the
rem files with the same names in another folder you name.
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
set folder=exercises\%~1\%name%
set check=exercises\%~1\checks\%name%.sql
set query=%~3
where duckdb >nul 2>nul
if errorlevel 1 (echo duckdb is not installed, or not on your PATH: see exercises\%~1\README.md 1>&2 & exit /b 2)
if not exist "%db%" (echo no %db% - run datasets\%~1\setup.bat first 1>&2 & exit /b 2)
if not exist "%check%" (echo no %check% 1>&2 & exit /b 2)

set "answer=%TEMP%\fcq-answer-%RANDOM%.json"
set "said=%TEMP%\fcq-said-%RANDOM%.txt"
rem A single quote in the path is written twice inside SQL.
set "answer_sql=%answer:'=''%"

if not exist "%folder%\my_query.sql" goto :steps
if not defined query set query=%folder%\my_query.sql
if not exist "%query%" (echo no such file: %query% 1>&2 & exit /b 2)
echo Checking %query%
echo.
call :check_one "%query%" ""
exit /b %errorlevel%

rem A query for each step.
:steps
set place=%query%
if not defined place set place=%folder%
if "%place:~-1%"=="\" set place=%place:~0,-1%
if not exist "%place%" (echo no such file: %place% 1>&2 & exit /b 2)
if exist "%place%\" goto :all_steps
for %%f in ("%place%") do set file=%%~nxf
if not exist "%folder%\%file%" (echo I cannot tell which step %place% is for. Give it the same name as the file in %folder%. 1>&2 & exit /b 2)
echo Checking %place%
echo.
findstr /v /r /c:"^[ 	]*--" /c:"^[ 	]*$" "%place%" >nul 2>nul
if errorlevel 1 (echo This file is still empty. Write your query in it, save it and check again.& exit /b 1)
for /f "delims=-" %%s in ("%file%") do set step=%%s
call :check_one "%place%" "%step%"
exit /b %errorlevel%

:all_steps
echo Checking the queries in %place%
set open=
for /f "delims=" %%f in ('dir /b /on "%folder%\*.sql"') do call :one_of_all "%%f"
echo.
if defined open (echo Not finished yet: %open:~2%.& exit /b 1)
echo All right. Every query is right.
exit /b 0

rem one_of_all name: a file without a line of SQL is still empty
:one_of_all
echo.
findstr /v /r /c:"^[ 	]*--" /c:"^[ 	]*$" "%place%\%~1" >nul 2>nul
if errorlevel 1 (echo %~1: still empty.& set "open=%open%, %~1"& exit /b 0)
echo %~1
for /f "delims=-" %%s in ("%~1") do set step=%%s
call :check_one "%place%\%~1" "%step%"
if errorlevel 1 set "open=%open%, %~1"
exit /b 0

rem check_one query step: the step is empty when the exercise has one query
:check_one
duckdb -readonly -jsonlines "%db%" < "%~1" > "%answer%"
if errorlevel 1 goto :query_failed
(
  echo set variable answer_file = '%answer_sql%'; set variable step = '%~2';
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
