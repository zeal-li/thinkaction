using System.Windows.Input;

using ToolSet.Infrastructure;
using ToolSet.Infrastructure.Scripts;

namespace ToolSet.ViewModels.ProjectHelper
{
    /// <summary>
    /// 「通用工具」卡片。
    /// </summary>
    public sealed class GeneralToolsViewModel : ViewModelBase
    {
        /// <summary>通用工具脚本文件名，位于 exe 同级 scripts 目录。</summary>
        private const string GeneralToolsScriptFileName = "general_tools_operate.bat";

        private readonly IScriptExecutor _scripts;

        public GeneralToolsViewModel()
            : this(AppScripts.Current)
        {
        }

        public GeneralToolsViewModel(IScriptExecutor scripts)
        {
            _scripts = scripts;

            TelnetDebugCommand = new RelayCommand(TelnetDebug);
        }

        public string Title => "通用工具";

        /// <summary>新开控制台窗口，由脚本提示输入 IP 和端口后进行 telnet 远程调试。</summary>
        public ICommand TelnetDebugCommand { get; }

        private void TelnetDebug()
        {
            _scripts.RunInConsole(
                AppScripts.GetScriptPath(GeneralToolsScriptFileName),
                "telnet_debug");
        }
    }
}
