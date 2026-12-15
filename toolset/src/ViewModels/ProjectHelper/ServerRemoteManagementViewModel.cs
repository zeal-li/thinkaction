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

        private const string GameDatabaseKey = "游戏数据库";
        private const string ChannelNameKey = "渠道名";
        private const string GameBasePortKey = "游戏基准端口";
        private const string LogServerPortKey = "日志服端口";

        private readonly IConfigService _config;
        private readonly IScriptExecutor _scripts;
        private readonly Dictionary<string, string> _savedValues = new Dictionary<string, string>();

        private string _gameDatabase = string.Empty;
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

            LoadFromConfig();
        }

        public string Title => "远程服管理";

        public ICommand CancelEditCommand { get; }

        public ICommand ConfirmEditCommand { get; }

        /// <summary>查询：调 remote_server_operate.bat db_query，通过 SSH 调用 CentOS 上的 develop_tool.sh 查询数据库。</summary>
        public ICommand QueryCommand { get; }

        /// <summary>输入框内容与配置不一致时为 true，用于显示「取消 / 确认」按钮。</summary>
        public bool HasPendingChanges
        {
            get => _hasPendingChanges;
            private set => SetProperty(ref _hasPendingChanges, value);
        }

        /// <summary>游戏数据库名。</summary>
        public string GameDatabase
        {
            get => _gameDatabase;
            set
            {
                if (SetProperty(ref _gameDatabase, value))
                {
                    RefreshPendingChanges();
                }
            }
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
            GameDatabase = ReadValue(GameDatabaseKey);
            ChannelName = ReadValue(ChannelNameKey);
            GameBasePort = ReadValue(GameBasePortKey);
            LogServerPort = ReadValue(LogServerPortKey);
            _isLoading = false;

            MarkAsSaved();
        }

        private void CancelEdit() => LoadFromConfig();

        /// <summary>查询：调 remote_server_operate.bat db_query，通过 SSH 调用 CentOS 上的 develop_tool.sh。</summary>
        private void Query() => _scripts.RunInConsole(
            AppScripts.GetScriptPath(ServerScriptFileName),
            "db_query", CurrentProjectName);

        private void ConfirmEdit()
        {
            if (SectionPath is string section)
            {
                _config.SetValues(section, new Dictionary<string, string>
                {
                    [GameDatabaseKey] = GameDatabase,
                    [ChannelNameKey] = ChannelName,
                    [GameBasePortKey] = GameBasePort,
                    [LogServerPortKey] = LogServerPort,
                });
            }

            MarkAsSaved();
        }

        private void MarkAsSaved()
        {
            _savedValues[GameDatabaseKey] = GameDatabase;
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
                GameDatabase != _savedValues[GameDatabaseKey]
                || ChannelName != _savedValues[ChannelNameKey]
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
