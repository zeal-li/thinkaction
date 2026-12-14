#!/bin/bash - 
#===============================================================================
#
#          FILE: server_tool.sh
# 
#         USAGE: server_tool.sh
# 
#   DESCRIPTION: 服务器工具
#        AUTHOR: xxx 
#       CREATED: 01/31/2024 12:13
#===============================================================================

set -o nounset                              # Treat unset variables as an error

#查看帮助
function print_help
{
    cat <<EOF
服务器工具: 编译 / 发版 / 管理 skynet 服务器

用法: $0 -o <操作> [-m <服务器类型>] [-n <服务器名>] [-s <服务器ID>]

参数说明:
    -o <操作>  操作类型(必填), 可选值见下方
    -m <类型>  服务器类型: logserver dbserver loginserver gateway gameserver
    -n <名称>  服务器名
    -s <ID>    服务器ID(正整数)

操作类型(-o):
    build    skynet 编译
    rebuild  skynet 清理并重新编译
    clean    skynet 清理
    release  发版服务器(编译项目、编译Lua、拷贝到发版目录、提交SVN)
    start    启动服务器
    stop     关闭服务器
    status   查看服务器状态
    tail     追踪服务器日志

参数依赖:
    build / rebuild / clean / release  无需 -m -n -s
    start / tail                       需要 -m -n -s
    stop                               需要 -m 或 -n (可选 -s)
    status                             需要 -m 或 -n

示例:
    $0 -o build
    $0 -o start  -m gameserver -n game -s 1
    $0 -o stop   -m gameserver
    $0 -o status -m gameserver
    $0 -o tail   -m gameserver -n game -s 1
EOF
}

#获取当前系统平台
function check_system
{
    if [[ -f /etc/os-release ]]; then
        . /etc/os-release
        if [[ "${ID}" == "centos" || "${ID_LIKE:-}" == *rhel* || "${ID_LIKE:-}" == *centos* ]]; then
            platform="centos"
        elif [[ "${ID}" == "ubuntu" || "${ID_LIKE:-}" == *debian* ]]; then
            platform="ubuntu"
        fi
    fi

    if [[ -z "${platform:-}" ]]; then
        echo "未知系统"
        exit 1
    else
        echo "当前系统为${platform}"
    fi
}

#清空发版目录（保留.svn）
function release_clean_path
{
    svn update "${release_path}"
    find "${release_path}" -maxdepth 1 -mindepth 1 -print0 | while IFS= read -r -d '' remove_path; do
        if [[ "$(basename "${remove_path}")" != ".svn" ]]; then
            rm -vrf "${remove_path}"
        fi
    done
}

#拷贝文件
function release_copy_file
{
    local copy_dir_array=(${RELEASE_SERVER_PATH_COPY//;/ })
    for copy_path in "${copy_dir_array[@]}"; do
        local copy_target="${release_path}${copy_path}"
        local copy_target_path="${release_path}$(dirname "${copy_path}")"
        mkdir -p "${copy_target_path}"
        cp -vrf "${copy_path}" "${copy_target}"
    done
}

#编译Lua
function release_compile_lua
{
    #获取lua编译器执行权限
    chmod +x "${LUA_COMPILER}"

    local compile_dir_array=(${RELEASE_SERVER_PATH_COMPILE//;/ })
    for compile_path in "${compile_dir_array[@]}"; do
        release_compile_lua_path "${compile_path}"
    done
}

#递归编译路径下的Lua文件
function release_compile_lua_path
{
    local compile_path="$1"

    #创建编译输出目录
    mkdir -p "${release_path}${compile_path}"

    find "${compile_path}" -maxdepth 1 -mindepth 1 -print0 | while IFS= read -r -d '' sub_path; do
        if [ -d "${sub_path}" ]; then
            #目录，递归编译
            release_compile_lua_path "${sub_path}"
        elif [[ "${sub_path}" == *.lua ]]; then
            #Lua文件才需要编译
            local create_file="${release_path}${sub_path}"
            echo "Compiling ${sub_path} to ${create_file}"
            "${LUA_COMPILER}" -o "${create_file}" "${sub_path}"
        fi
    done
}

#提交发版文件到SVN
function release_commit_svn
{
    if [[ "${platform}" == "centos" ]]; then
        svn add "${release_path}"* --force

        # 执行svn status命令，并通过grep查找以'!'开头的行
        svn status "${release_path}" | grep '^!' | while read -r line; do
            # 截取文件路径，'!' 后面的部分
            file=$(echo "$line" | awk '{print $2}')
            # 执行svn delete命令
            svn delete "$file" --force
        done
        svn commit "${release_path}" -m "centos server release"
    fi
}

#skynet编译
function operate_skynet_build
{
    svn update

    if [[ "${platform}" == "centos" ]]; then
        source /opt/rh/devtoolset-11/enable
    fi

    make linux
}

#skynet清理重编
function operate_skynet_rebuild
{
    operate_skynet_clean
    operate_skynet_build
}

#skynet清理
function operate_skynet_clean
{
    make clean
}

#发版服务器
function operate_server_release
{
    #加载发版配置
    source ikun/launchconfig/release_config_vars.sh

    if [[ "${platform}" == "centos" ]]; then
        release_path=${RELEASE_SERVER_PATH_CENTOS}
    elif [[ "${platform}" == "ubuntu" ]]; then
        release_path=${RELEASE_SERVER_PATH_UBUNTU}
    else
        exit 0
    fi

    #编译项目
    operate_skynet_build

    #清空发版目录（保留.svn）
    release_clean_path

    #拷贝库文件和配置文件
    release_copy_file

    #编译lua文件
    release_compile_lua

    #提交发版文件到SVN
    release_commit_svn
}

#启动服务器
function operate_server_start
{
    if [[ -z "${server_model}" || -z "${server_name}" || -z "${server_id}" || ${server_id} -le 0  ]]; then
        print_help; exit 1
    fi

    #按服务器类型加载启服配置
    source ikun/launchconfig/${server_model}_config_vars_tmp.sh

    #拷贝启动配置模板文件
    game_config_file=$(printf "${LAUNCH_CONFIG}" ${server_name} ${server_id})
    cp -rf ${LAUNCH_TEMPLATE_CONFIG} ${game_config_file}

    #修改 SERVICE 路径
    sed -i "s#LUA_SERVICE_PATH#${LUA_SERVICE_PATH}#g" ${game_config_file}

    #修改 Script 路径
    sed -i "s#LUA_SCRIPT_PATH#${LUA_SCRIPT_PATH}#g" ${game_config_file}

    #修改启动配置 PID记录文件名
    game_server_pid_file=$(printf "${SERVER_PID_FILE}" ${server_name} ${server_id})
    sed -i "s#SERVER_PID_FILE#${game_server_pid_file}#g" ${game_config_file}
    #创建PID记录文件目录
    game_server_pid_file_dir=${game_server_pid_file%/*}
    if [ ! -d "${game_server_pid_file_dir}" ]; then
        mkdir -p "${game_server_pid_file_dir}"
    fi

    #修改启动配置 LOG记录文件
    game_server_log_file=$(printf "${SERVER_LOG_FILE}" ${server_name} ${server_id})
    sed -i "s#SERVER_LOG_FILE#${game_server_log_file}#g" ${game_config_file}
    #创建LOG记录文件目录
    game_server_log_file_dir=${game_server_log_file%/*}
    if [ ! -d "${game_server_log_file_dir}" ]; then
        mkdir -p "${game_server_log_file_dir}"
    fi

    #修改启动配置 SERVICE LOG记录目录
    game_service_log_dir=$(printf "${SERVICE_LOG_DIR}" ${server_name} ${server_id})
    sed -i "s#SERVICE_LOG_DIR#${game_service_log_dir}#g" ${game_config_file}
    #创建SERVICE LOG记录目录
    if [ ! -d "${game_service_log_dir}" ]; then
        mkdir -p "${game_service_log_dir}"
    fi

    #修改启动配置 TLS
    sed -i "s#TLS_CERT_FILE#${TLS_CERT_FILE}#g" ${game_config_file}
    sed -i "s#TLS_KEY_FILE#${TLS_KEY_FILE}#g" ${game_config_file}

    #修改启动配置 START SCRIPT
    sed -i "s#SERVER_MAIN_SCRIPT#${SERVER_MAIN_SCRIPT}#g" ${game_config_file}
    #游戏配置根目录
    sed -i "s#LOGIC_CONFIG_ROOT_PATH#${LOGIC_CONFIG_ROOT_PATH}#g" ${game_config_file}
    #游戏协议文件
    sed -i "s#SERVER_SPROTO_FILE#${SERVER_SPROTO_FILE}#g" ${game_config_file}

    #日志等级
    sed -i "s#LOGGER_LEVEL#${LOGGER_LEVEL}#g" ${game_config_file}

    #修改启动配置 DEBUG CONSOLE
    sed -i "s#DEBUG_CONSOLE_OPEN#${DEBUG_CONSOLE_OPEN}#g" ${game_config_file}
    sed -i "s#DEBUG_CONSOLE_LISTEN_IP#${DEBUG_CONSOLE_LISTEN_IP}#g" ${game_config_file}
    sed -i "s#DEBUG_CONSOLE_LISTEN_PORT#${DEBUG_CONSOLE_LISTEN_PORT}#g" ${game_config_file}

    #渠道名
    sed -i "s#SERVER_PLAT#${SERVER_PLAT}#g" ${game_config_file}
    #物理服ID
    sed -i "s#PHYSICS_SERVER_ID#${server_id}#g" ${game_config_file}

    #修改数据服配置
    if [[ "${server_model}" == "dbserver" ]]; then
        #修改gameserver watchdog配置
        sed -i "s#GAMESERVER_WATCHDOG_ADDR#${GAMESERVER_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#GAMESERVER_WATCHDOG_MAXCLIENT#${GAMESERVER_WATCHDOG_MAXCLIENT}#g" ${game_config_file}
        sed -i "s#GAMESERVER_WATCHDOG_PORT#${GAMESERVER_WATCHDOG_PORT}#g" ${game_config_file}

        #修改 loginserver connect 配置
        sed -i "s#CONNECT_LOGINSERVER_IP#${CONNECT_LOGINSERVER_IP}#g" ${game_config_file}
        sed -i "s#CONNECT_LOGINSERVER_PORT#${CONNECT_LOGINSERVER_PORT}#g" ${game_config_file}

        #修改Mysql配置
        sed -i "s#MYSQL_HOST#${MYSQL_HOST}#g" ${game_config_file}
        sed -i "s#MYSQL_PORT#${MYSQL_PORT}#g" ${game_config_file}
        sed -i "s#MYSQL_USER#${MYSQL_USER}#g" ${game_config_file}
        sed -i "s#MYSQL_PASSWORD#${MYSQL_PASSWORD}#g" ${game_config_file}
        
        #修改数据库名
        sed -i "s#MYSQL_DBNAME#${MYSQL_DBNAME}#g" ${game_config_file}
    fi

    #修改游戏服配置
    if [[ "${server_model}" == "gameserver" ]]; then
        #修改gateway watchdog配置
        sed -i "s#GATEWAY_WATCHDOG_ADDR#${GATEWAY_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#GATEWAY_WATCHDOG_MAXCLIENT#${GATEWAY_WATCHDOG_MAXCLIENT}#g" ${game_config_file}
        sed -i "s#GATEWAY_WATCHDOG_PORT#${GATEWAY_WATCHDOG_PORT}#g" ${game_config_file}

        #修改 loginserver connect 配置
        sed -i "s#CONNECT_LOGINSERVER_IP#${CONNECT_LOGINSERVER_IP}#g" ${game_config_file}
        sed -i "s#CONNECT_LOGSERVER_PORT#${CONNECT_LOGSERVER_PORT}#g" ${game_config_file}

        #修改 dbserver connect 配置
        sed -i "s#CONNECT_DBSERVER_IP#${CONNECT_DBSERVER_IP}#g" ${game_config_file}
        sed -i "s#CONNECT_DBSERVER_PORT#${CONNECT_DBSERVER_PORT}#g" ${game_config_file}

        #修改 logserver connect 配置
        sed -i "s#CONNECT_LOGSERVER_IP#${CONNECT_LOGSERVER_IP}#g" ${game_config_file}
        sed -i "s#CONNECT_LOGINSERVER_PORT#${CONNECT_LOGINSERVER_PORT}#g" ${game_config_file}
    fi

    #修改登录服配置
    if [[ "${server_model}" == "loginserver" ]]; then
        #修改user watchdog配置
        sed -i "s#USER_WATCHDOG_ADDR#${USER_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#USER_WATCHDOG_PORT#${USER_WATCHDOG_PORT}#g" ${game_config_file}
        sed -i "s#USER_WATCHDOG_MAXCLIENT#${USER_WATCHDOG_MAXCLIENT}#g" ${game_config_file}

        #修改gameserver watchdog配置
        sed -i "s#GAMESERVER_WATCHDOG_ADDR#${GAMESERVER_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#GAMESERVER_WATCHDOG_PORT#${GAMESERVER_WATCHDOG_PORT}#g" ${game_config_file}
        sed -i "s#GAMESERVER_WATCHDOG_MAXCLIENT#${GAMESERVER_WATCHDOG_MAXCLIENT}#g" ${game_config_file}

        #修改dbserver watchdog配置
        sed -i "s#DBSERVER_WATCHDOG_ADDR#${DBSERVER_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#DBSERVER_WATCHDOG_PORT#${DBSERVER_WATCHDOG_PORT}#g" ${game_config_file}
        sed -i "s#DBSERVER_WATCHDOG_MAXCLIENT#${DBSERVER_WATCHDOG_MAXCLIENT}#g" ${game_config_file}
    fi

    #修改网关服配置
    if [[ "${server_model}" == "gateway" ]]; then
        #修改user watchdog配置
        sed -i "s#USER_WATCHDOG_ADDR#${USER_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#USER_WATCHDOG_MAXCLIENT#${USER_WATCHDOG_MAXCLIENT}#g" ${game_config_file}
        sed -i "s#USER_WATCHDOG_PORT#${USER_WATCHDOG_PORT}#g" ${game_config_file}

        #修改 gameserver connect 配置
        sed -i "s#CONNECT_GAMESERVER_IP#${CONNECT_GAMESERVER_IP}#g" ${game_config_file}
        sed -i "s#CONNECT_GAMESERVER_PORT#${CONNECT_GAMESERVER_PORT}#g" ${game_config_file}
    fi

    #修改日志服配置
    if [[ "${server_model}" == "logserver" ]]; then
        #修改gameserver watchdog配置
        sed -i "s#GAMESERVER_WATCHDOG_ADDR#${GAMESERVER_WATCHDOG_ADDR}#g" ${game_config_file}
        sed -i "s#GAMESERVER_WATCHDOG_MAXCLIENT#${GAMESERVER_WATCHDOG_MAXCLIENT}#g" ${game_config_file}
        sed -i "s#GAMESERVER_WATCHDOG_PORT#${GAMESERVER_WATCHDOG_PORT}#g" ${game_config_file}

        #修改Mysql配置
        sed -i "s#MYSQL_HOST#${MYSQL_HOST}#g" ${game_config_file}
        sed -i "s#MYSQL_PORT#${MYSQL_PORT}#g" ${game_config_file}
        sed -i "s#MYSQL_USER#${MYSQL_USER}#g" ${game_config_file}
        sed -i "s#MYSQL_PASSWORD#${MYSQL_PASSWORD}#g" ${game_config_file}

        #修改数据库名
        sed -i "s#MYSQL_DBNAME#${MYSQL_DBNAME}#g" ${game_config_file}
    fi

    #启动服务器
    workdir=`pwd`
    echo "start ${server_model}_${server_name}_s${server_id}"
    echo "launch config ${workdir}/${game_config_file}"
    rm -rf ${game_server_log_file}
    $workdir/skynet ${game_config_file}
}

#关闭服务器
function operate_server_stop
{
    if [[ -z "${server_model}" && -z "${server_name}" ]]; then
        print_help; exit 1
    fi

    workdir=`pwd`
    server_command="ps aux | grep -F ${workdir} | grep -v grep | grep -v '\.sh' |"
    if [[ -n "${server_model}" && -n "${server_name}" && -n "${server_id}" && ${server_id} -gt 0 ]]; then
        server_command+="grep -F ${server_model}_${server_name}_s${server_id} |"
    elif [[ -n "${server_name}" && -n "${server_id}" && ${server_id} -gt 0 ]]; then
        server_command+="grep -F ${server_name}_s${server_id} |"
    elif [[ -n "${server_model}" && -n "${server_name}" ]]; then
        server_command+="grep -F ${server_model}_${server_name} |"
    elif [[ -n "${server_model}" ]]; then
        server_command+="grep -F ${server_model} |"
    elif [[ -n "${server_name}" ]]; then
        server_command+="grep -F ${server_name} |"
    fi

    server_command+="awk '{"
    server_command+='print $2'
    server_command+="}'"

    pids=`eval ${server_command}`
    for pid in ${pids}
    do
        echo "stop ${server_model} pid=${pid}"
        kill -2 ${pid}
    done
}

#查看服务器状态
function operate_server_status
{
    if [[ -z "${server_model}" && -z "${server_name}" ]]; then
        print_help; exit 1
    fi

    workdir=`pwd`
    server_command="ps aux | grep -F ${workdir} | grep skynet | grep -v grep | grep -v '\.sh' |"
    if [[ -n "${server_model}" && -n "${server_name}" && -n "${server_id}" && ${server_id} -gt 0 ]]; then
        server_command+="grep -F ${server_model}_${server_name}_s${server_id} |"
    elif [[ -n "${server_name}" && -n "${server_id}" && ${server_id} -gt 0 ]]; then
        server_command+="grep -F ${server_name}_s${server_id} |"
    elif [[ -n "${server_model}" && -n "${server_name}" ]]; then
        server_command+="grep -F ${server_model}_${server_name} |"
    elif [[ -n "${server_model}" ]]; then
        server_command+="grep -F ${server_model} |"
    elif [[ -n "${server_name}" ]]; then
        server_command+="grep -F ${server_name} |"
    fi

    server_command+="awk '{"
    server_command+='$5=sprintf("%.1fMB", $5/1024);'
    server_command+='$6=sprintf("%.1fMB", $6/1024);'
    server_command+='print $1"\t"$2"\t"$3"\t"$4"\t"$5"\t"$6"\t"$7"\t"$8"\t"$9"\t"$10"\t"$11" "$12;'
    server_command+="}'"

    echo "Check Status Server Status:${workdir}"
    echo "Server Model:${server_model}"
    echo "Server Name:${server_name}"
    echo "Server Id:${server_id}"
    echo -e "USER\tPID\tCPU%\tMEM%\tVSZ\tRSS\tTTY\tSTAT\tSTART\tTIME\tCOMMAND"
    eval ${server_command}
    echo
}

#追踪服务器日志
function operate_server_tail
{
    if [[ -z "${server_model}" || -z "${server_name}" || -z "${server_id}" || ${server_id} -le 0 ]]; then
        print_help; exit 1
    fi

    workdir=`pwd`
    server_command="ps aux | grep -F ${workdir} | grep -v grep | grep -v '\.sh' | grep -F ${server_model}_${server_name}_s${server_id} | "
    server_command+="awk '{"
    server_command+='print $2'
    server_command+="}'"

    pids=`eval ${server_command}`
    for pid in ${pids}
    do
        upper_server_model=$(echo ${server_model} | tr '[:lower:]' '[:upper:]')
        #获取 LOG记录文件
        gen_log_file_name=${upper_server_model}_SERVER_LOG_FILE
        tail_server_log_file=$(printf "${!gen_log_file_name}" ${server_name} ${server_id})
        tail -n 100 -f --pid=${pid} ${tail_server_log_file}
    done
}

check_system

#参数
server_operate=''
server_model=''
server_name=''
server_id=''
 
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

while getopts ":o:m:n:s:" opt; do
     case "$opt" in
         o) server_operate=$OPTARG ;;
         m) server_model=$OPTARG ;;
         n) server_name=$OPTARG ;;
         s) server_id=$OPTARG ;;
         \?) print_help; exit 1 ;;
         :) print_help; exit 1 ;;
     esac
done

if [[ -z "${server_operate}" ]]; then
    print_help; exit 1
fi

if [[ -n "${server_id}" && ! "${server_id}" =~ ^[0-9]+$ ]]; then
    print_help; exit 1
fi

case "${server_operate}" in
    build)   operate_skynet_build ;;
    rebuild) operate_skynet_rebuild ;;
    clean)   operate_skynet_clean ;;
    release) operate_server_release ;;
    start)   operate_server_start ;;
    stop)    operate_server_stop ;;
    status)  operate_server_status ;;
    tail)    operate_server_tail ;;
    *)       print_help; exit 2 ;;
esac
