using System.Collections.Generic;
using System.Windows.Input;

using ToolSet.Infrastructure;
using ToolSet.Infrastructure.Configuration;
using ToolSet.Infrastructure.Scripts;
using ToolSet.ViewModels.ProjectManagement;

namespace ToolSet.ViewModels.ProjectHelper
{
    /// <summary>
    /// 「远程服管理」卡片。
    /// 服配置持久化在 config/config.json 的「项目辅助/{项目名}/远程服管理」分组下，
    /// 修改后可取消（恢复为配置值）或确认（写回配置）。
    /// </summary>
    public sealed class ServerRemoteManagementViewModel : ViewModelBase
    {
        /// <summary>本卡片在项目分组下的名称。</summary>
        private const string CardSection = "远程服管理";

        /// <summary>远程操作用的脚本文件名，位于 exe 同级 scripts 目录。</summary>
        private const string ServerScriptFileName = "remote_server_operate.bat";

        private const string ChannelNameKey = "渠道名";
        private const string GameBasePortKey = "游戏基准端口";
        private const string LogServerPortKey = "日志服端口";

        private readonly IConfigService _config;
        private readonly IScriptExecutor _scripts;
        private readonly Dictionary<string, string> _savedValues = new Dictionary<string, string>();

        private string _channelName = string.Empty;
        private string _gameBasePort = string.Empty;
        private string _logServerPort = string.Empty;
        private bool _hasPendingChanges;
        private bool _isLoading;

        public ServerRemoteManagementViewModel()
            : this(AppConfig.Current, AppScripts.Current)
        {
        }

        public ServerRemoteManagementViewModel(IConfigService config)
            : this(config, AppScripts.Current)
        {
        }

        public ServerRemoteManagementViewModel(IConfigService config, IScriptExecutor scripts)
        {
            _config = config;
            _scripts = scripts;

            CancelEditCommand = new RelayCommand(CancelEdit);
            ConfirmEditCommand = new RelayCommand(ConfirmEdit);
            QueryCommand = new RelayCommand(Query);
            CreateDatabaseCommand = new RelayCommand(CreateDatabase);
            DropDatabaseCommand = new RelayCommand(DropDatabase);
            ClearDataCommand = new RelayCommand(ClearData);
            UpdateCommand = new RelayCommand(Update);
            ExportDefCommand = new RelayCommand(ExportDef);
            ExportStructureCommand = new RelayCommand(ExportStructure);
            ExportDiffCommand = new RelayCommand(ExportDiff);
            ExportCommand = new RelayCommand(Export);
            ImportCommand = new RelayCommand(Import);
            BuildCommand = new RelayCommand(Build);
            RebuildCommand = new RelayCommand(Rebuild);
            CleanCommand = new RelayCommand(Clean);
            PublishCommand = new RelayCommand(Publish);
            StartGameServerCommand = new RelayCommand(StartGameServer);
            StopGameServerCommand = new RelayCommand(StopGameServer);
            ViewGameServerCommand = new RelayCommand(ViewGameServer);

            LoadFromConfig();
        }

        public string Title => "远程服管理";

        public ICommand CancelEditCommand { get; }

        public ICommand ConfirmEditCommand { get; }

        /// <summary>查询：调 remote_server_operate.bat db_query，通过 SSH 调用 CentOS 上的 develop_tool.sh 查询数据库。</summary>
        public ICommand QueryCommand { get; }

        /// <summary>创建：调 remote_server_operate.bat db_create，数据库类型和服ID在控制台里输入。</summary>
        public ICommand CreateDatabaseCommand { get; }

        /// <summary>删除：调 remote_server_operate.bat db_delete，数据库类型和服ID在控制台里输入。</summary>
        public ICommand DropDatabaseCommand { get; }

        /// <summary>清档：调 remote_server_operate.bat db_clear，数据库类型和服ID在控制台里输入。</summary>
        public ICommand ClearDataCommand { get; }

        /// <summary>更新：调 remote_server_operate.bat db_update，数据库类型和服ID在控制台里输入。</summary>
        public ICommand UpdateCommand { get; }

        /// <summary>导出def：调 remote_server_operate.bat db_export_def，数据库类型和服ID在控制台里输入。</summary>
        public ICommand ExportDefCommand { get; }

        /// <summary>导出结构：调 remote_server_operate.bat db_export_structure，数据库类型和服ID在控制台里输入。</summary>
        public ICommand ExportStructureCommand { get; }

        /// <summary>导出差异：调 remote_server_operate.bat db_export_diff，数据库类型和服ID在控制台里输入。</summary>
        public ICommand ExportDiffCommand { get; }

        /// <summary>导出数据：调 remote_server_operate.bat db_export，数据库类型和服ID在控制台里输入。</summary>
        public ICommand ExportCommand { get; }

        /// <summary>导入数据：调 remote_server_operate.bat db_import，数据库类型、服ID和备份文件名在控制台里输入。</summary>
        public ICommand ImportCommand { get; }

        /// <summary>编译：调 remote_server_operate.bat build，通过 SSH 调用 CentOS 上的 develop_tool.sh 执行 server_tool.sh -o build。</summary>
        public ICommand BuildCommand { get; }

        /// <summary>重编：调 remote_server_operate.bat rebuild，通过 SSH 调用 CentOS 上的 develop_tool.sh 执行 server_tool.sh -o rebuild。</summary>
        public ICommand RebuildCommand { get; }

        /// <summary>清理：调 remote_server_operate.bat clean，通过 SSH 调用 CentOS 上的 develop_tool.sh 执行 server_tool.sh -o clean。</summary>
        public ICommand CleanCommand { get; }

        /// <summary>发布：调 remote_server_operate.bat release，通过 SSH 调用 CentOS 上的 develop_tool.sh 执行 server_tool.sh -o release。</summary>
        public ICommand PublishCommand { get; }

        /// <summary>开服：调 remote_server_operate.bat start，服务器类型和服ID在控制台里输入。</summary>
        public ICommand StartGameServerCommand { get; }

        /// <summary>关服：调 remote_server_operate.bat stop，服务器类型和服ID在控制台里输入。</summary>
        public ICommand StopGameServerCommand { get; }

        /// <summary>查看：调 remote_server_operate.bat status，服务器类型和服ID在控制台里输入。</summary>
        public ICommand ViewGameServerCommand { get; }

        /// <summary>输入框内容与配置不一致时为 true，用于显示「取消 / 确认」按钮。</summary>
        public bool HasPendingChanges
        {
            get => _hasPendingChanges;
            private set => SetProperty(ref _hasPendingChanges, value);
        }

        /// <summary>渠道名。</summary>
        public string ChannelName
        {
            get => _channelName;
            set
            {
                if (SetProperty(ref _channelName, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        /// <summary>游戏基准端口。</summary>
        public string GameBasePort
        {
            get => _gameBasePort;
            set
            {
                if (SetProperty(ref _gameBasePort, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        /// <summary>日志服端口。</summary>
        public string LogServerPort
        {
            get => _logServerPort;
            set
            {
                if (SetProperty(ref _logServerPort, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        /// <summary>顶部切换项目后，按新项目的配置重新加载（未确认的修改丢弃）。</summary>
        public void ReloadForCurrentProject() => LoadFromConfig();

        private void LoadFromConfig()
        {
            _isLoading = true;
            ChannelName = ReadValue(ChannelNameKey);
            GameBasePort = ReadValue(GameBasePortKey);
            LogServerPort = ReadValue(LogServerPortKey);
            _isLoading = false;

            MarkAsSaved();
        }

        private void CancelEdit() => LoadFromConfig();

        private void Query() => RunDatabaseAction("db_query");

        private void CreateDatabase() => RunDatabaseAction("db_create");

        private void DropDatabase() => RunDatabaseAction("db_delete");

        private void ClearData() => RunDatabaseAction("db_clear");

        private void Update() => RunDatabaseAction("db_update");

        private void ExportDef() => RunDatabaseAction("db_export_def");

        private void ExportStructure() => RunDatabaseAction("db_export_structure");

        private void ExportDiff() => RunDatabaseAction("db_export_diff");

        private void Export() => RunDatabaseAction("db_export");

        private void Import() => RunDatabaseAction("db_import");

        private void Build() => RunServerTool("build");

        private void Rebuild() => RunServerTool("rebuild");

        private void Clean() => RunServerTool("clean");

        private void Publish() => RunServerTool("release");

        private void StartGameServer() => RunServerControl("start");

        private void StopGameServer() => RunServerControl("stop");

        private void ViewGameServer() => RunServerControl("status");

        /// <summary>
        /// 远程数据库操作统一走 scripts/remote_server_operate.bat：
        /// 传功能名和当前项目名称，数据库类型/服ID/备份文件名由脚本在控制台里输入，
        /// 再通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh。
        /// </summary>
        /// <param name="action">脚本功能名：db_create / db_delete / db_clear / db_update / db_export_structure / db_export_diff / db_export_def / db_query / db_export / db_import。</param>
        private void RunDatabaseAction(string action)
            => _scripts.RunInConsole(
                AppScripts.GetScriptPath(ServerScriptFileName),
                action, CurrentProjectName);

        /// <summary>
        /// 远程服务器操作统一走 scripts/remote_server_operate.bat：
        /// 传功能名和当前项目名称，再通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh。
        /// </summary>
        /// <param name="action">脚本功能名：build / rebuild / clean / release。</param>
        private void RunServerTool(string action)
            => _scripts.RunInConsole(
                AppScripts.GetScriptPath(ServerScriptFileName),
                action, CurrentProjectName);

        /// <summary>
        /// 远程服务器控制统一走 scripts/remote_server_operate.bat：
        /// 传功能名和当前项目名称，服务器类型和服ID由脚本在控制台里输入，
        /// 再通过 SSH 调用 CentOS 上的 sudo /root/bin/develop_tool.sh 执行 server_tool.sh -o &lt;start|stop|status&gt;。
        /// </summary>
        /// <param name="action">脚本功能名：start / stop / status。</param>
        private void RunServerControl(string action)
            => _scripts.RunInConsole(
                AppScripts.GetScriptPath(ServerScriptFileName),
                action, CurrentProjectName);

        private void ConfirmEdit()
        {
            if (SectionPath is string section)
            {
                _config.SetValues(section, new Dictionary<string, string>
                {
                    [ChannelNameKey] = ChannelName,
                    [GameBasePortKey] = GameBasePort,
                    [LogServerPortKey] = LogServerPort,
                });
            }

            MarkAsSaved();
        }

        private void MarkAsSaved()
        {
            _savedValues[ChannelNameKey] = ChannelName;
            _savedValues[GameBasePortKey] = GameBasePort;
            _savedValues[LogServerPortKey] = LogServerPort;

            HasPendingChanges = false;
        }

        private void RefreshPendingChanges()
        {
            if (_isLoading)
            {
                return;
            }

            HasPendingChanges =
                ChannelName != _savedValues[ChannelNameKey]
                || GameBasePort != _savedValues[GameBasePortKey]
                || LogServerPort != _savedValues[LogServerPortKey];
        }

        /// <summary>顶部当前选中的项目名，没有选中项目时为空串。</summary>
        private string CurrentProjectName =>
            _config.Get($"{MainViewModel.MainSection}/{MainViewModel.CurrentSelectProjectKey}");

        /// <summary>本卡片按项目隔离的配置分组，如「项目辅助/stock/远程服管理」；没有选中项目时为 null。</summary>
        private string? SectionPath =>
            string.IsNullOrEmpty(CurrentProjectName)
                ? null
                : $"{ProjectHelperViewModel.SectionName}/{CurrentProjectName}/{CardSection}";

        /// <summary>读取本卡片的配置值，没有选中项目时返回空串。</summary>
        private string ReadValue(string key)
            => SectionPath is string section ? _config.Get($"{section}/{key}") : string.Empty;
    }
}
