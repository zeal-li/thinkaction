#!/bin/bash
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
    db_update <数据库类型> <服ID>
        更新：调用 common/sql/mysqldiff/mysqldiff.py 对比数据库当前结构和 <数据库类型>_table.sql，生成差异 SQL 并执行
    db_export_structure <数据库类型> <服ID>
        导出结构：用 mysqldump --no-data 把数据库表结构导出到 /data/game/<项目名称>/common/sql/<数据库类型>_table.sql（覆盖）
    db_export_diff <数据库类型> <服ID>
        导出差异：调用 common/sql/mysqldiff/mysqldiff.py 对比数据库当前结构和 <数据库类型>_table.sql，把差异 SQL 覆盖写入 /data/game/<项目名称>/common/sql/<数据库类型>_change.sql（不执行）
    db_export_def <数据库类型> <服ID>
        导出def：把数据库表结构导出成 MysqlTableDefine.lua（暂未实现）
    db_query
        查询：列出所有数据库，按项目名称模糊匹配并打印匹配到的库名
    db_export <数据库类型> <服ID>
        导出：用 mysqldump 把数据库表结构和数据导出到 /home/block/backup/<实际库名>_<yyyyMMddHHmm>.sql
    db_import <数据库类型> <服ID> <备份文件名>
        导入：把 /home/block/backup 下的备份文件导入数据库
    build / rebuild / clean / release
        编译 / 重编 / 清理 / 发布：执行 /data/game/<项目名称>/server/skynet/server_tool.sh -o <操作名称>
    start <数据库类型> <服ID>
        开服：执行 /data/game/<项目名称>/server/release/server_tool.sh -o start -m <数据库类型> -n <项目名称> -s <服ID>
    stop <数据库类型> [服ID]
        关服：执行 /data/game/<项目名称>/server/release/server_tool.sh -o stop -m <数据库类型> -n <项目名称> [-s <服ID>]
    status <数据库类型> [服ID]
        查看：执行 /data/game/<项目名称>/server/release/server_tool.sh -o status -m <数据库类型> -n <项目名称> [-s <服ID>]

示例:
    $0 ikun_01_cn db_create dbserver 1
    $0 ikun_01_cn db_delete dbserver 1
    $0 ikun_01_cn db_clear dbserver 1
    $0 ikun_01_cn db_update dbserver 1
    $0 ikun_01_cn db_export_structure dbserver 1
    $0 ikun_01_cn db_export_diff dbserver 1
    $0 ikun_01_cn db_export_def dbserver 1
    $0 ikun_01_cn db_query
    $0 ikun_01_cn db_export dbserver 1
    $0 ikun_01_cn db_import dbserver 1 dbserver_ikun_01_cn_1_202611231155.sql
    $0 ikun_01_cn build
    $0 ikun_01_cn release
    $0 ikun_01_cn start dbserver 1
    $0 ikun_01_cn stop dbserver 1
    $0 ikun_01_cn status dbserver 1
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

#更新数据库：调用 common/sql/mysqldiff/mysqldiff.py 对比当前库结构和 <数据库类型>_table.sql，生成差异 SQL 并执行
function db_update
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

    local mysqldiff_py="${project_dir}/common/sql/mysqldiff/mysqldiff.py"
    if [[ ! -f "${mysqldiff_py}" ]]; then
        echo "[错误] 未找到差异工具: ${mysqldiff_py}"
        exit 1
    fi

    if ! check_db_exists; then
        echo "[错误] 数据库不存在: ${db_name}"
        exit 1
    fi

    local tmp_dir="${project_dir}/common/sql/tmp"
    mkdir -p "${tmp_dir}"
    local mysql_structure_file="${tmp_dir}/${db_name}_current"
    local mysql_diff_file="${tmp_dir}/${db_name}_diff"

    echo "[对比] 导出 ${db_name} 当前表结构"
    if ! mysqldump -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" --no-data --result-file="${mysql_structure_file}" "${db_name}"; then
        rm -f "${mysql_structure_file}" "${mysql_diff_file}"
        echo "[错误] 导出当前库结构失败"
        exit 1
    fi

    echo "[对比] ${sql_file} <--> ${db_name}"
    PYTHONIOENCODING=utf-8 python "${mysqldiff_py}" -d file -s "${sql_file}" -t "${mysql_structure_file}" -o "${mysql_diff_file}"
    local mysqldiff_result=$?
    rm -f "${mysql_structure_file}"
    if [[ "${mysqldiff_result}" -ne 0 ]]; then
        rm -f "${mysql_diff_file}"
        echo "[错误] 生成差异 SQL 失败，不执行更新"
        exit 1
    fi

    if ! grep -Eiq "ALTER TABLE|CREATE TABLE|DROP TABLE" "${mysql_diff_file}"; then
        rm -f "${mysql_diff_file}"
        echo "[更新] 结构和 ${db_type}_table.sql 一致，无需更新"
        exit 0
    fi

    echo "[更新] 执行差异 SQL: ${mysql_diff_file}"
    if ! mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -D "${db_name}" < "${mysql_diff_file}"; then
        rm -f "${mysql_diff_file}"
        echo "[错误] 执行差异 SQL 失败: ${db_name}"
        exit 1
    fi
    rm -f "${mysql_diff_file}"
    echo "[更新] 完成: ${db_name}"
}

#导出表结构到 <数据库类型>_table.sql（覆盖）
function db_export_structure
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

    local sql_file="${project_dir}/common/sql/${db_type}_table.sql"
    echo "[导出结构] ${db_name} -> ${sql_file}"
    if ! mysqldump -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" --no-data --result-file="${sql_file}" "${db_name}"; then
        echo "[错误] 导出结构失败: ${sql_file}"
        exit 1
    fi
    echo "[导出结构] 完成: ${sql_file}"
}

#导出差异：调用 common/sql/mysqldiff/mysqldiff.py 对比当前库结构和 <数据库类型>_table.sql，
#         把差异 SQL 覆盖写入 <数据库类型>_change.sql（只生成文件，不执行）
function db_export_diff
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

    local mysqldiff_py="${project_dir}/common/sql/mysqldiff/mysqldiff.py"
    if [[ ! -f "${mysqldiff_py}" ]]; then
        echo "[错误] 未找到差异工具: ${mysqldiff_py}"
        exit 1
    fi

    if ! check_db_exists; then
        echo "[错误] 数据库不存在: ${db_name}"
        exit 1
    fi

    local tmp_dir="${project_dir}/common/sql/tmp"
    mkdir -p "${tmp_dir}"
    local mysql_structure_file="${tmp_dir}/${db_name}_export_diff_current"
    local mysql_diff_file="${tmp_dir}/${db_name}_export_diff"
    local change_file="${project_dir}/common/sql/${db_type}_change.sql"

    echo "[导出差异] 导出 ${db_name} 当前表结构"
    if ! mysqldump -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" --no-data --result-file="${mysql_structure_file}" "${db_name}"; then
        rm -f "${mysql_structure_file}" "${mysql_diff_file}"
        echo "[错误] 导出当前库结构失败"
        exit 1
    fi

    echo "[导出差异] ${sql_file} <--> ${db_name} -> ${change_file}"
    PYTHONIOENCODING=utf-8 python "${mysqldiff_py}" -d file -s "${sql_file}" -t "${mysql_structure_file}" -o "${mysql_diff_file}"
    local mysqldiff_result=$?
    rm -f "${mysql_structure_file}"
    if [[ "${mysqldiff_result}" -ne 0 ]]; then
        rm -f "${mysql_diff_file}"
        echo "[错误] 生成差异 SQL 失败"
        exit 1
    fi

    if ! grep -Eiq "ALTER TABLE|CREATE TABLE|DROP TABLE" "${mysql_diff_file}"; then
        rm -f "${mysql_diff_file}"
        echo "[导出差异] 结构和 ${db_type}_table.sql 一致，无需生成差异文件"
        exit 0
    fi

    if ! cp -f "${mysql_diff_file}" "${change_file}"; then
        rm -f "${mysql_diff_file}"
        echo "[错误] 写入差异文件失败: ${change_file}"
        exit 1
    fi
    rm -f "${mysql_diff_file}"
    echo "[导出差异] 完成: ${change_file}"
}

#导出def（暂未实现）
function db_export_def
{
    echo "[提示] db_export_def 功能暂未实现"
    exit 1
}

#查询：列出所有数据库，按项目名称模糊匹配并打印匹配到的库名
function db_query
{
    echo "[查询] 模糊匹配数据库名: ${project_name}"
    if ! mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -N -B -e "SHOW DATABASES LIKE '%${project_name}%';"; then
        echo "[错误] 查询数据库失败: ${project_name}"
        exit 1
    fi
}

#导出：用 mysqldump 把数据库表结构和数据导到 /home/block/backup
function db_export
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

    local backup_dir="/home/block/backup"
    if [[ ! -d "${backup_dir}" ]]; then
        echo "[错误] 备份目录不存在: ${backup_dir}"
        exit 1
    fi
    local datetime_stamp
    datetime_stamp=$(date +%Y%m%d%H%M)
    local backup_file="${backup_dir}/${db_name}_${datetime_stamp}.sql"

    echo "[导出] 表结构和数据: ${db_name} -> ${backup_file}"
    if ! mysqldump -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" --result-file="${backup_file}" "${db_name}"; then
        echo "[错误] 导出失败: ${backup_file}"
        exit 1
    fi
    echo "[导出] 完成: ${backup_file}"
}

#导入：把 /home/block/backup 下的备份文件导进数据库
function db_import
{
    local db_type="${1:-}"
    local server_id="${2:-}"
    local backup_file_name="${3:-}"

    check_db_type "${db_type}"

    check_server_id "${server_id}"

    compose_db_name "${db_type}" "${server_id}"

    if [[ -z "${backup_file_name}" ]]; then
        echo "[错误] 未指定备份文件名"
        exit 1
    fi

    local backup_file="/home/block/backup/${backup_file_name}"
    if [[ ! -f "${backup_file}" ]]; then
        echo "[错误] 未找到备份文件: ${backup_file}"
        exit 1
    fi

    echo "[导入] ${backup_file}"
    if ! mysql -h"${mysql_host}" -P"${mysql_port}" -u"${mysql_user}" -p"${mysql_pwd}" -D "${db_name}" < "${backup_file}"; then
        echo "[错误] 导入 SQL 失败: ${backup_file}"
        exit 1
    fi
    echo "[导入] 完成: ${db_name}"
}

#编译：执行项目 server/skynet 下的 server_tool.sh
function build
{
    local server_tool="${project_dir}/server/skynet/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    echo "[操作] build: ${server_tool}"
    if ! bash "${server_tool}" -o "build"; then
        echo "[错误] build 执行失败"
        exit 1
    fi
    echo "[操作] build 完成"
}

#重编：执行项目 server/skynet 下的 server_tool.sh
function rebuild
{
    local server_tool="${project_dir}/server/skynet/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    echo "[操作] rebuild: ${server_tool}"
    if ! bash "${server_tool}" -o "rebuild"; then
        echo "[错误] rebuild 执行失败"
        exit 1
    fi
    echo "[操作] rebuild 完成"
}

#清理：执行项目 server/skynet 下的 server_tool.sh
function clean
{
    local server_tool="${project_dir}/server/skynet/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    echo "[操作] clean: ${server_tool}"
    if ! bash "${server_tool}" -o "clean"; then
        echo "[错误] clean 执行失败"
        exit 1
    fi
    echo "[操作] clean 完成"
}

#发布：执行项目 server/skynet 下的 server_tool.sh
function release
{
    local server_tool="${project_dir}/server/skynet/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    echo "[操作] release: ${server_tool}"
    if ! bash "${server_tool}" -o "release"; then
        echo "[错误] release 执行失败"
        exit 1
    fi
    echo "[操作] release 完成"
}

#开服：执行项目 server/release 下的 server_tool.sh
function start
{
    local db_type="${1:-}"
    local server_id="${2:-}"

    check_db_type "${db_type}"

    check_server_id "${server_id}"

    local server_tool="${project_dir}/server/release/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    echo "[操作] start: ${server_tool} -m ${db_type} -n ${project_name} -s ${server_id}"
    if ! bash "${server_tool}" -o "start" -m "${db_type}" -n "${project_name}" -s "${server_id}"; then
        echo "[错误] start 执行失败"
        exit 1
    fi
    echo "[操作] start 完成"
}

#关服：执行项目 server/release 下的 server_tool.sh
function stop
{
    local db_type="${1:-}"
    local server_id="${2:-}"

    check_db_type "${db_type}"

    if [[ -n "${server_id}" ]]; then
        check_server_id "${server_id}"
    fi

    local server_tool="${project_dir}/server/release/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    local server_args=(-o "stop" -m "${db_type}" -n "${project_name}")
    if [[ -n "${server_id}" ]]; then
        server_args+=(-s "${server_id}")
    fi

    echo "[操作] stop: ${server_tool} ${server_args[*]}"
    if ! bash "${server_tool}" "${server_args[@]}"; then
        echo "[错误] stop 执行失败"
        exit 1
    fi
    echo "[操作] stop 完成"
}

#查看：执行项目 server/release 下的 server_tool.sh
function status
{
    local db_type="${1:-}"
    local server_id="${2:-}"

    check_db_type "${db_type}"

    if [[ -n "${server_id}" ]]; then
        check_server_id "${server_id}"
    fi

    local server_tool="${project_dir}/server/release/server_tool.sh"
    if [[ ! -f "${server_tool}" ]]; then
        echo "[错误] 未找到 server_tool.sh: ${server_tool}"
        exit 1
    fi

    local server_args=(-o "status" -m "${db_type}" -n "${project_name}")
    if [[ -n "${server_id}" ]]; then
        server_args+=(-s "${server_id}")
    fi

    echo "[操作] status: ${server_tool} ${server_args[*]}"
    if ! bash "${server_tool}" "${server_args[@]}"; then
        echo "[错误] status 执行失败"
        exit 1
    fi
    echo "[操作] status 完成"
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
    db_create)           db_create "$@" ;;
    db_delete)           db_delete "$@" ;;
    db_clear)            db_clear "$@" ;;
    db_update)           db_update "$@" ;;
    db_export_structure) db_export_structure "$@" ;;
    db_export_diff)      db_export_diff "$@" ;;
    db_export_def)       db_export_def "$@" ;;
    db_query)            db_query "$@" ;;
    db_export)           db_export "$@" ;;
    db_import)           db_import "$@" ;;
    build)               build ;;
    rebuild)             rebuild ;;
    clean)               clean ;;
    release)             release ;;
    start)               start "$@" ;;
    stop)                stop "$@" ;;
    status)              status "$@" ;;
    *)                   print_help; exit 2 ;;
esac
