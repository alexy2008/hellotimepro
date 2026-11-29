// ============================================================
// 入口：单实例。
// 跳转列表（任务栏右键）的「写一枚 / 开启胶囊 / 导出胶囊」会再启动一次 exe 并带上参数；
// 这里用 Windows App SDK 的 AppInstance 把这次激活重定向给已在运行的实例，自己退出。
// 写法照官方示例：重定向是异步的，主线程用 CoWaitForMultipleObjects 等它完成（STA 线程不能直接阻塞）。
// ============================================================

using System.Runtime.InteropServices;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;

namespace HelloTimePro;

public static class Program
{
    public const string InstanceKey = "HelloTimePro.WinUI3";

    [STAThread]
    private static int Main(string[] args)
    {
        WinRT.ComWrappersSupport.InitializeComWrappers();
        // 任务栏分组、跳转列表都认这个 ID
        Native.SetCurrentProcessExplicitAppUserModelID(Services.JumpListService.AppId);
        if (Redirected()) return 0;

        Application.Start(p =>
        {
            var ctx = new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread());
            SynchronizationContext.SetSynchronizationContext(ctx);
            _ = new App();
        });
        return 0;
    }

    private static bool Redirected()
    {
        var args = AppInstance.GetCurrent().GetActivatedEventArgs();
        var main = AppInstance.FindOrRegisterForKey(InstanceKey);
        if (main.IsCurrent)
        {
            main.Activated += (_, e) => App.OnRedirected(e);
            return false;
        }
        var done = Native.CreateEvent(IntPtr.Zero, true, false, null);
        Task.Run(() =>
        {
            main.RedirectActivationToAsync(args).AsTask().Wait();
            Native.SetEvent(done);
        });
        _ = Native.CoWaitForMultipleObjects(0, 0xFFFFFFFF, 1, [done], out _);
        return true;
    }
}

internal static partial class Native
{
    [LibraryImport("shell32.dll", StringMarshalling = StringMarshalling.Utf16)]
    public static partial int SetCurrentProcessExplicitAppUserModelID(string appId);

    [LibraryImport("kernel32.dll", EntryPoint = "CreateEventW", StringMarshalling = StringMarshalling.Utf16)]
    public static partial IntPtr CreateEvent(IntPtr attrs, [MarshalAs(UnmanagedType.Bool)] bool manualReset, [MarshalAs(UnmanagedType.Bool)] bool initialState, string? name);

    [LibraryImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool SetEvent(IntPtr handle);

    [LibraryImport("ole32.dll")]
    public static partial uint CoWaitForMultipleObjects(uint flags, uint timeout, uint count, IntPtr[] handles, out uint index);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool SetForegroundWindow(IntPtr hwnd);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool ShowWindow(IntPtr hwnd, int cmd);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool IsIconic(IntPtr hwnd);

    [LibraryImport("user32.dll")]
    public static partial uint GetDpiForWindow(IntPtr hwnd);

    // uxtheme 未公开导出（按序号）：让本进程的 Win32 弹出菜单（托盘菜单）走深色 / 浅色
    [LibraryImport("uxtheme.dll", EntryPoint = "#135")]
    private static partial int SetPreferredAppMode(int mode);   // 0 默认 1 允许深色 2 强制深色 3 强制浅色

    [LibraryImport("uxtheme.dll", EntryPoint = "#136")]
    private static partial void FlushMenuThemes();

    public static void MenuTheme(bool dark)
    {
        try { SetPreferredAppMode(dark ? 2 : 3); FlushMenuThemes(); } catch { }
    }
}
