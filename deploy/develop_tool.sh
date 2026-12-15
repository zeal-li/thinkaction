#!/bin/bash - 
#===============================================================================
#
#          FILE: develop_tool.sh
# 
#         USAGE: develop_tool.sh <项目名称> <操作名称> [操作参数...]
# 
#   DESCRIPTION: CentOS 开发服操作工具
#        AUTHOR: xxx 
#       CREATED: 01/31/2024 12:13
#===============================================================================

set -o nounset                              # Treat unset variables as an error

# MySQL 连接配置
mysql_host="127.0.0.1"
mysql_port="3306"
mysql_user="block"
mysql_pwd="block"
export PATH="${PATH}:/data/opt/mysql/bin"

#查看帮助
function print_help
{
    cat <<EOF
CentOS 开发服操作工具

用法: $0 <项目名称> <操作名称> [操作参数...]

操作名称:
    db_create <数据库类型> <服ID>
        使用 /data/game/<项目名称>/common/sql/<数据库类型>_table.sql 创建数据库并导入表结构
        实际库名: <数据库类型>_<项目名称>_<服ID>
        数据库类型: dbserver / logserver

示例:
    $0 ikun_01_cn db_create dbserver 1
EOF
}

#执行一条 SQL
function mysql_execute
{
    local sql="$1"
    echo "[执行] ${sql}"
    if ! mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -e "${sql}"; then
        echo "[错误] SQL 执行失败: ${sql}"
        exit 1
    fi
}

#创建数据库并导入 <数据库类型>_table.sql
function db_create
{
    local db_type="${1:-}"
    local server_id="${2:-}"

    case "${db_type}" in
        dbserver|logserver) ;;
        *) echo "[错误] 数据库类型不合法，只能是 dbserver 或 logserver: ${db_type}"; exit 1 ;;
    esac

    if [[ ! "${server_id}" =~ ^[0-9]+$ ]] || (( 10#${server_id} <= 0 )); then
        echo "[错误] 服ID必须是大于 0 的数字: ${server_id}"
        exit 1
    fi

    db_name="${db_type}_${project_name}_${server_id}"
    echo "[库名] ${db_name}"

    local sql_file="${project_dir}/common/sql/${db_type}_table.sql"
    if [[ ! -f "${sql_file}" ]]; then
        echo "[错误] 未找到 SQL 文件: ${sql_file}"
        exit 1
    fi

    if mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -e "USE \`${db_name}\`;" >/dev/null 2>&1; then
        echo "[错误] 数据库已存在: ${db_name}"
        exit 1
    fi

    mysql_execute "CREATE DATABASE IF NOT EXISTS \`${db_name}\`;"
    echo "[导入] ${sql_file}"
    if ! mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -D "${db_name}" < "${sql_file}"; then
        echo "[错误] 导入 SQL 失败: ${sql_file}"
        exit 1
    fi
    echo "[建库] 完成: ${db_name}"
}

if [[ $# -lt 2 ]]; then
    print_help
    exit 1
fi

project_name="$1"
server_operate="$2"
shift 2

if [[ -z "${project_name}" ]]; then
    echo "[错误] 未指定项目名称"
    print_help
    exit 1
fi

if [[ -z "${server_operate}" ]]; then
    echo "[错误] 未指定操作名称"
    print_help
    exit 1
fi

project_dir="/data/game/${project_name}"
if [[ ! -d "${project_dir}" ]]; then
    echo "[错误] 项目目录不存在: ${project_dir}"
    exit 1
fi

case "${server_operate}" in
    db_create) db_create "$@" ;;
    *)         print_help; exit 2 ;;
esac
