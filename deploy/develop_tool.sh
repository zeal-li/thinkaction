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

操作名称（实际库名: <数据库类型>_<项目名称>_<服ID>，数据库类型: dbserver / logserver）:
    db_create <数据库类型> <服ID>
        使用 /data/game/<项目名称>/common/sql/<数据库类型>_table.sql 创建数据库并导入表结构
    db_delete <数据库类型> <服ID>
        删除数据库
    db_clear <数据库类型> <服ID>
        清档：保留库和表结构，清空数据库里所有表的数据（TRUNCATE TABLE，不需要 SQL 文件）

示例:
    $0 ikun_01_cn db_create dbserver 1
    $0 ikun_01_cn db_delete dbserver 1
    $0 ikun_01_cn db_clear dbserver 1
EOF
}

#校验数据库类型
function check_db_type
{
    local db_type="$1"
    case "${db_type}" in
        dbserver|logserver) ;;
        *) echo "[错误] 数据库类型不合法，只能是 dbserver 或 logserver: ${db_type}"; exit 1 ;;
    esac
}

#校验服ID
function check_server_id
{
    local server_id="$1"
    if [[ ! "${server_id}" =~ ^[0-9]+$ ]] || (( 10#${server_id} <= 0 )); then
        echo "[错误] 服ID必须是大于 0 的数字: ${server_id}"
        exit 1
    fi
}

#拼接实际库名: <数据库类型>_<项目名称>_<服ID>
function compose_db_name
{
    local db_type="$1"
    local server_id="$2"
    db_name="${db_type}_${project_name}_${server_id}"
    echo "[库名] ${db_name}"
}

#检查数据库是否存在，存在返回 0，不存在返回 1
function check_db_exists
{
    mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -e "USE \`${db_name}\`;" >/dev/null 2>&1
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

    check_db_type "${db_type}"

    check_server_id "${server_id}"

    compose_db_name "${db_type}" "${server_id}"

    local sql_file="${project_dir}/common/sql/${db_type}_table.sql"
    if [[ ! -f "${sql_file}" ]]; then
        echo "[错误] 未找到 SQL 文件: ${sql_file}"
        exit 1
    fi

    if check_db_exists; then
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

#删除数据库
function db_delete
{
    local db_type="${1:-}"
    local server_id="${2:-}"

    check_db_type "${db_type}"

    check_server_id "${server_id}"

    compose_db_name "${db_type}" "${server_id}"

    if ! check_db_exists; then
        echo "[错误] 数据库不存在: ${db_name}"
        exit 1
    fi

    mysql_execute "DROP DATABASE IF EXISTS \`${db_name}\`;"
    echo "[删库] 完成: ${db_name}"
}

#清档：保留数据库和表结构，只清空库里所有表的数据（TRUNCATE TABLE，不需要 SQL 文件）
function db_clear
{
    local db_type="${1:-}"
    local server_id="${2:-}"

    check_db_type "${db_type}"

    check_server_id "${server_id}"

    compose_db_name "${db_type}" "${server_id}"

    if ! check_db_exists; then
        echo "[错误] 数据库不存在: ${db_name}"
        exit 1
    fi

    local tables
    if ! tables=$(mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -N -B -e "SELECT table_name FROM information_schema.tables WHERE table_schema = '${db_name}' AND table_type = 'BASE TABLE';"); then
        echo "[错误] 查询表名失败: ${db_name}"
        exit 1
    fi

    local truncate_sql="SET FOREIGN_KEY_CHECKS = 0;"$'\n'
    local table_count=0
    local table
    for table in ${tables}; do
        truncate_sql+="TRUNCATE TABLE \`${table}\`;"$'\n'
        table_count=$((table_count + 1))
    done
    truncate_sql+="SET FOREIGN_KEY_CHECKS = 1;"

    echo "[清档] 清空数据库 ${db_name} 里所有表的数据"
    echo "[清档] 表数量 ${table_count}"
    if ! mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -D "${db_name}" -e "${truncate_sql}"; then
        echo "[错误] 清档失败: ${db_name}"
        exit 1
    fi
    echo "[清档] 完成: ${db_name}"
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
    db_delete) db_delete "$@" ;;
    db_clear)  db_clear "$@" ;;
    *)         print_help; exit 2 ;;
esac
