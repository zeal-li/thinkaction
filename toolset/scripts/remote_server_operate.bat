@echo off
setlocal enabledelayedexpansion

:::统一切到 936 代码页，保证本脚本（GBK）里的中文能正确传给 PowerShell 解析 JSON
chcp 936 >nul

:::用法: remote_server_operate.bat <功能名> [功能参数...]
:::功能名: db_test（测试远程 MySQL 连接）
:::        db_query <项目名称>（查询）
:::        db_create / db_delete / db_clear / db_update / db_export_structure / db_export_diff / db_export_def / db_export / db_import <项目名称>
:::        数据库操作通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh，数据库类型和服ID执行时输入
:::        build / rebuild / clean / release <项目名称>
:::        服务器操作通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh，执行 server_tool.sh
:::        start / stop / status <项目名称>
:::        开服 / 关服 / 查看：通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh，服务器类型和服ID执行时输入
:::连接信息取 exe 同级 config\config.json 的「环境部署/Remote_MySql_配置」（hostname / port / username / password）
:::mysql.exe 取「环境部署/Local_MySql_配置」的 dirpath（本机客户端安装目录）
:::例: remote_server_operate.bat db_test
:::    remote_server_operate.bat db_query ikun_01_cn
:::    remote_server_operate.bat db_create ikun_01_cn
set "action=%~1"
set "project_name=%~2"

if "!action!"=="" (
    call :print_usage
    exit /b 1
)

if /i "!action!"=="db_test" (
    call :db_test
    goto :finish
)

if /i "!action!"=="db_query" (
    call :db_query
    goto :finish
)

if /i "!action!"=="db_import" (
    call :db_import
    goto :finish
)

for %%a in (db_create db_delete db_clear db_update db_export_structure db_export_diff db_export_def db_export start stop status) do (
    if /i "!action!"=="%%a" (
        call :develop_operate
        goto :finish
    )
)

for %%a in (build rebuild clean release) do (
    if /i "!action!"=="%%a" (
        call :server_operate
        goto :finish
    )
)

echo [错误] 未定义的功能: !action!
call :print_usage
exit /b 1

:finish
exit /b !errorlevel!

::::------------------------------------------------------------
::::用法
::::------------------------------------------------------------
:print_usage
echo 用法: %~nx0 ^<功能名^> [功能参数...]
echo   db_test - 测试远程 MySQL 连接，用 Remote_MySql_配置 执行 SELECT VERSION^()
echo   db_query ^<项目名称^> - 查询数据库
echo   db_create / db_delete / db_clear / db_update / db_export_structure / db_export_diff / db_export_def / db_export ^<项目名称^>
echo              通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh，数据库类型和服ID执行时输入
echo   db_import ^<项目名称^> - 导入数据：输入数据库类型、服ID和 /home/block/backup 下的备份文件名
echo   build / rebuild / clean / release ^<项目名称^> - 服务器操作：编译 / 重编 / 清理 / 发布
echo   start / stop / status ^<项目名称^> - 开服 / 关服 / 查看：服务器类型和服ID执行时输入
exit /b 0

::::------------------------------------------------------------
::::db_test：测试远程 MySQL 连接
::::------------------------------------------------------------
:db_test
call :load_mysql_config
if errorlevel 1 exit /b 1

echo [连接] !mysql_hostname!:!mysql_port! 用户 !mysql_username!
"!mysql_exe!" -h!mysql_hostname! -P!mysql_port! -u!mysql_username! -p!mysql_password! --connect-timeout=5 -e "SELECT VERSION();"
if errorlevel 1 (
    echo [错误] 连接远程 MySQL 失败，检查地址端口、账号密码和防火墙
    exit /b 1
)
echo [连接] 成功
exit /b 0

::::------------------------------------------------------------
::::db_query：查询，通过 sshcall_centos.bat 调用 CentOS 上的 sudo /root/bin/develop_tool.sh <项目名称> db_query
::::  参数: 第2个参数 项目名称
::::------------------------------------------------------------
:db_query
if "!project_name!"=="" (
    echo [错误] 未指定项目名称
    exit /b 1
)

echo "[远程] sudo /root/bin/develop_tool.sh !project_name! db_query"
call "%~dp0sshcall_centos.bat" "sudo /root/bin/develop_tool.sh !project_name! db_query"
exit /b !errorlevel!

::::------------------------------------------------------------
::::服务器操作：编译 / 重编 / 清理 / 发布，
::::通过 sshcall_centos.bat 调用 CentOS 上的 sudo /root/bin/develop_tool.sh
::::  入参: 第2个参数 项目名称；全局变量 action
::::------------------------------------------------------------
:server_operate
if "!project_name!"=="" (
    echo [错误] 未指定项目名称
    exit /b 1
)

set "remote_command=sudo /root/bin/develop_tool.sh !project_name! !action!"
echo "[远程] !remote_command!"
call "%~dp0sshcall_centos.bat" "!remote_command!"
exit /b !errorlevel!

::::------------------------------------------------------------
::::公共流程：数据库操作 / 开服 / 关服 / 查看（start / stop / status），
::::输入服务器类型和服ID，通过 sshcall_centos.bat 调用 CentOS 上的 sudo /root/bin/develop_tool.sh
::::  入参: 第2个参数 项目名称；全局变量 action
::::------------------------------------------------------------
:develop_operate
if "!project_name!"=="" (
    echo [错误] 未指定项目名称
    exit /b 1
)

call :select_db_type
if errorlevel 1 exit /b 1

call :select_server_id
if errorlevel 1 exit /b 1

set "remote_command=sudo /root/bin/develop_tool.sh !project_name! !action! !db_type! !server_id!"
echo "[远程] !remote_command!"
call "%~dp0sshcall_centos.bat" "!remote_command!"
exit /b !errorlevel!

::::------------------------------------------------------------
::::db_import：导入数据，输入数据库类型、服ID和备份文件名，
::::通过 sshcall_centos.bat 调用 CentOS 上的 sudo /root/bin/develop_tool.sh
::::  入参: 第2个参数 项目名称
::::------------------------------------------------------------
:db_import
if "!project_name!"=="" (
    echo [错误] 未指定项目名称
    exit /b 1
)

call :select_db_type
if errorlevel 1 exit /b 1

call :select_server_id
if errorlevel 1 exit /b 1

set "backup_file_name="
set /p "backup_file_name=请输入备份文件名（/home/block/backup 下，如 dbserver_ikun_01_cn_1_202611231155.sql）: "
if "!backup_file_name!"=="" (
    echo [错误] 未指定备份文件名
    exit /b 1
)

set "remote_command=sudo /root/bin/develop_tool.sh !project_name! db_import !db_type! !server_id! !backup_file_name!"
echo "[远程] !remote_command!"
call "%~dp0sshcall_centos.bat" "!remote_command!"
exit /b !errorlevel!

::::------------------------------------------------------------
::::公共接口：输入数据库类型（1=dbserver，2=logserver）
::::  出参: 变量 db_type
::::------------------------------------------------------------
:select_db_type
echo 请选择数据库类型:
echo   【1】dbserver
echo   【2】logserver
choice /c 12 /n /m "输入序号选择数据库类型: "
if errorlevel 2 (
    set "db_type=logserver"
) else (
    set "db_type=dbserver"
)
echo "[选择] 数据库类型: !db_type!"
exit /b 0

::::------------------------------------------------------------
::::公共接口：输入服ID（数字且大于 0）
::::  出参: 变量 server_id
::::------------------------------------------------------------
:select_server_id
set "server_id="
set /p "server_id=请输入服ID（大于 0 的数字，如 1）: "
echo !server_id!|findstr /r /c:"^[0-9][0-9]*$" >nul
if errorlevel 1 (
    echo [错误] 服ID必须是数字: !server_id!
    exit /b 1
)
if !server_id! leq 0 (
    echo [错误] 服ID必须大于0: !server_id!
    exit /b 1
)
echo "[选择] 服ID: !server_id!"
exit /b 0

::::------------------------------------------------------------
::::公共接口：从 config.json 读取 Remote_MySql_配置 的连接信息和 Local_MySql_配置 的 dirpath，定位 mysql.exe
::::结果写入 global 变量：mysql_hostname / mysql_port / mysql_username / mysql_password / mysql_exe
::::------------------------------------------------------------
:load_mysql_config
set "config_path=%~dp0..\config\config.json"
set "remote_mysql_tmp=%~dp0tmp\remote_server_remote_mysql_config_tmp.txt"
set "local_mysql_tmp=%~dp0tmp\remote_server_local_mysql_config_tmp.txt"
if not exist "%~dp0tmp" mkdir "%~dp0tmp"
if exist "%remote_mysql_tmp%" del /q "%remote_mysql_tmp%" >nul 2>nul
if exist "%local_mysql_tmp%" del /q "%local_mysql_tmp%" >nul 2>nul

::::读取 Remote_MySql_配置
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; $j = ConvertFrom-Json (Get-Content -Raw -LiteralPath '%config_path%' -Encoding UTF8); $r = $j.'环境部署'.'Remote_MySql_配置'; 'hostname=' + $r.hostname; 'port=' + $r.port; 'username=' + $r.username; 'password=' + $r.password" > "%remote_mysql_tmp%"
if errorlevel 1 (
    for %%i in ("%config_path%") do echo [错误] 读取 Remote_MySql_配置失败，请检查 %%~fi 是否为合法 JSON
    del /q "%remote_mysql_tmp%" >nul 2>nul
    exit /b 1
)

for /f "usebackq tokens=1,* delims==" %%a in ("%remote_mysql_tmp%") do (
    if /i "%%a"=="hostname" set "mysql_hostname=%%b"
    if /i "%%a"=="port" set "mysql_port=%%b"
    if /i "%%a"=="username" set "mysql_username=%%b"
    if /i "%%a"=="password" set "mysql_password=%%b"
)
del /q "%remote_mysql_tmp%" >nul 2>nul

::::读取 Local_MySql_配置
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; $j = ConvertFrom-Json (Get-Content -Raw -LiteralPath '%config_path%' -Encoding UTF8); $l = $j.'环境部署'.'Local_MySql_配置'; 'dirpath=' + $l.dirpath" > "%local_mysql_tmp%"
if errorlevel 1 (
    for %%i in ("%config_path%") do echo [错误] 读取 Local_MySql_配置失败，请检查 %%~fi 是否为合法 JSON
    del /q "%local_mysql_tmp%" >nul 2>nul
    exit /b 1
)

for /f "usebackq tokens=1,* delims==" %%a in ("%local_mysql_tmp%") do (
    if /i "%%a"=="dirpath" set "mysql_dirpath=%%b"
)
del /q "%local_mysql_tmp%" >nul 2>nul

set "mysql_exe=!mysql_dirpath!\bin\mysql.exe"
if not exist "!mysql_exe!" (
    echo [错误] 未找到 mysql.exe: !mysql_exe!
    exit /b 1
)
exit /b 0
