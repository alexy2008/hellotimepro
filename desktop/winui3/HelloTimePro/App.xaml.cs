using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;
using HelloTimePro.Services;

namespace HelloTimePro;

/// <summary>
/// 应用入口：建好 AppModel（单例：API 客户端与各状态）后拉起主窗口；处理启动参数与单实例重定向。
/// </summary>
public partial class App : Application
{
    public static MainWindow? Main { get; private set; }

    public App()
    {
        InitializeComponent();
        UnhandledException += (_, e) =>
        {
            // 后台任务里的异常不要直接带崩窗口：记到 crash.log、给个轻提示
            CrashLog(e.Exception);
            e.Handled = true;
            AppModel.Shared?.Say("出了点问题：" + e.Message);
        };
        AppDomain.CurrentDomain.UnhandledException += (_, e) => CrashLog(e.ExceptionObject as Exception);
        TaskScheduler.UnobservedTaskException += (_, e) => { CrashLog(e.Exception); e.SetObserved(); };
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        try
        {
            AppModel.Create();
            Main = new MainWindow();
            Main.Activate();
            JumpListService.Install();
            HandleArguments(Environment.GetCommandLineArgs().Skip(1));
#if DEBUG
            _ = SnapshotTour.RunIfRequested();
#endif
        }
        catch (Exception e)
        {
            CrashLog(e);
            throw;
        }
    }

    /// %LOCALAPPDATA%\HelloTime Pro\crash.log
    internal static void CrashLog(Exception? e)
    {
        if (e is null) return;
        try
        {
            Directory.CreateDirectory(Prefs.Dir);
            File.AppendAllText(Path.Combine(Prefs.Dir, "crash.log"), $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {e}\n\n");
        }
        catch { }
    }

    /// 第二个实例（跳转列表）把激活转过来：在 UI 线程上处理参数并把窗口提到前台
    internal static void OnRedirected(AppActivationArguments e)
    {
        Main?.DispatcherQueue.TryEnqueue(() =>
        {
            Main.BringToFront();
            if (e.Kind == ExtendedActivationKind.Launch && e.Data is Windows.ApplicationModel.Activation.ILaunchActivatedEventArgs l)
                HandleArguments(l.Arguments.Split(' ', StringSplitOptions.RemoveEmptyEntries));
        });
    }

    /// 跳转列表的任务：--page create | open，--export
    private static void HandleArguments(IEnumerable<string> args)
    {
        var list = args.ToList();
        var i = list.IndexOf("--page");
        if (i >= 0 && i + 1 < list.Count)
        {
            if (list[i + 1] == "create") AppModel.Shared.Go(Section.Create);
            else if (list[i + 1] == "open") AppModel.Shared.Go(Section.Open);
        }
        if (list.Contains("--export")) AppModel.Shared.RequestExport();
    }
}
