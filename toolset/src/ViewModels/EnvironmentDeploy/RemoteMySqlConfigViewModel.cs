using System.Collections.Generic;
using System.Windows;
using System.Windows.Input;
using ToolSet.Infrastructure;
using ToolSet.Infrastructure.Configuration;
using ToolSet.Infrastructure.Scripts;

namespace ToolSet.ViewModels.EnvironmentDeploy
{
    /// <summary>
    /// 远程 MySQL 配置（hostname / port / username / password）。
    /// 配置持久化在 config/config.json 的指定分组下，修改后可取消（恢复为配置值）或确认（写回配置）。
    /// </summary>
    public sealed class RemoteMySqlConfigViewModel : ViewModelBase
    {
        private const string HostnameKey = "hostname";
        private const string PortKey = "port";
        private const string UsernameKey = "username";
        private const string PasswordKey = "password";

        private readonly IConfigService _config;
        private readonly IScriptExecutor _scripts;
        private readonly string _sectionPath;
        private readonly Dictionary<string, string> _savedValues = new Dictionary<string, string>();

        private string _hostname = string.Empty;
        private string _port = string.Empty;
        private string _username = string.Empty;
        private string _password = string.Empty;
        private bool _hasPendingChanges;
        private bool _isLoading;

        /// <param name="config">配置读写接口。</param>
        /// <param name="scripts">脚本执行器，用于调用 remote_server_operate.bat 测试连接。</param>
        /// <param name="sectionPath">本配置的分组，如 <c>环境部署/Remote_MySql_配置</c>。</param>
        public RemoteMySqlConfigViewModel(IConfigService config, IScriptExecutor scripts, string sectionPath)
        {
            _config = config;
            _scripts = scripts;
            _sectionPath = sectionPath;

            if (!_config.Contains(_sectionPath))
            {
                _config.SetValues(_sectionPath, new Dictionary<string, string>
                {
                    [HostnameKey] = string.Empty,
                    [PortKey] = string.Empty,
                    [UsernameKey] = string.Empty,
                    [PasswordKey] = string.Empty,
                });
            }

            CancelEditCommand = new RelayCommand(CancelEdit);
            ConfirmEditCommand = new RelayCommand(ConfirmEdit);
            TestConnectionCommand = new RelayCommand(TestConnection);

            LoadFromConfig();
        }

        public ICommand CancelEditCommand { get; }

        public ICommand ConfirmEditCommand { get; }

        public ICommand TestConnectionCommand { get; }

        /// <summary>输入框内容与配置不一致时为 true，用于显示「取消 / 确认」按钮。</summary>
        public bool HasPendingChanges
        {
            get => _hasPendingChanges;
            private set => SetProperty(ref _hasPendingChanges, value);
        }

        public string Hostname
        {
            get => _hostname;
            set
            {
                if (SetProperty(ref _hostname, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        public string Port
        {
            get => _port;
            set
            {
                if (SetProperty(ref _port, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        public string Username
        {
            get => _username;
            set
            {
                if (SetProperty(ref _username, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        public string Password
        {
            get => _password;
            set
            {
                if (SetProperty(ref _password, value))
                {
                    RefreshPendingChanges();
                }
            }
        }

        private void LoadFromConfig()
        {
            _isLoading = true;
            Hostname = _config.Get(PathOf(HostnameKey));
            Port = _config.Get(PathOf(PortKey));
            Username = _config.Get(PathOf(UsernameKey));
            Password = _config.Get(PathOf(PasswordKey));
            _isLoading = false;

            MarkAsSaved();
        }

        private void CancelEdit() => LoadFromConfig();

        private void ConfirmEdit()
        {
            _config.SetValues(_sectionPath, new Dictionary<string, string>
            {
                [HostnameKey] = Hostname,
                [PortKey] = Port,
                [UsernameKey] = Username,
                [PasswordKey] = Password,
            });

            MarkAsSaved();
        }

        /// <summary>调 remote_server_operate.bat 测试远程 MySQL 连接。</summary>
        private void TestConnection()
        {
            if (!CheckConfigConfirmed())
            {
                return;
            }

            _scripts.RunInConsole(AppScripts.GetScriptPath("remote_server_operate.bat"), "db_test");
        }

        /// <summary>
        /// 脚本读的是配置文件，界面上的改动没确认时不能执行，
        /// 否则测的是旧配置，这里只提示，不替用户落盘。
        /// </summary>
        private bool CheckConfigConfirmed()
        {
            if (!HasPendingChanges)
            {
                return true;
            }

            MessageBox.Show(
                "当前配置还未确认，请先点「确认」保存后再测试连接。",
                "提示",
                MessageBoxButton.OK,
                MessageBoxImage.Information);
            return false;
        }

        private void MarkAsSaved()
        {
            _savedValues[HostnameKey] = Hostname;
            _savedValues[PortKey] = Port;
            _savedValues[UsernameKey] = Username;
            _savedValues[PasswordKey] = Password;

            HasPendingChanges = false;
        }

        private void RefreshPendingChanges()
        {
            if (_isLoading)
            {
                return;
            }

            HasPendingChanges =
                Hostname != _savedValues[HostnameKey]
                || Port != _savedValues[PortKey]
                || Username != _savedValues[UsernameKey]
                || Password != _savedValues[PasswordKey];
        }

        private string PathOf(string key) => $"{_sectionPath}/{key}";
    }
}
