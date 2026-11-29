// ============================================================
// HelloTime Pro · Wails 壳层（Go）
//
// Wails 的壳哲学：**借系统 WebView**（同 Tauri），壳层用 **Go** 编写，
// 网页调 Go 走 Wails 运行时（/wails/runtime.js 的 Call.ByName → 绑定在 Service 上的方法）。
// 呼应 backends/gin（Go）。对照 desktop/electron（Node + IPC）、desktop/tauri（Rust + command）。
//
// 薄封装：所有窗口都从 Wails 的资源服务器（macOS 上是 wails://localhost）加载，
// 由本文件的 assetHandler 分流——
//
//	/__shell/*          壳自有窗口（导出对话框 / 关于本壳），来自 spec/desktop/windows 的拷贝
//	/wails/runtime.js   Wails 运行时（页面调 Go 的入口）
//	其余                反向代理到 frontends/vue3-ts 的 Vite dev server（./run 拉起，端口 7193）；
//	                    反代 HTML 时插入 Wails 运行时与页面内入口脚本（/__shell/page-entry.js：通道 + 「导出胶囊」按钮）
//
// 前端源码零改动，也不感知壳（反代时往 HTML 里插一行 Wails 运行时脚本，见 assetHandler）。
//
// 与另外几个壳的关键差异（教学点）：
//  1. Go 的 //go:embed 拒绝软链、也拒绝 ../ 路径，引用不到仓库里的 spec/desktop/windows。
//     ./run 与 ./build 先把它同步到本目录的 spec-windows/（gitignored，永不提交）再编译；
//     注入片段与出图库在本目录 inject/、third_party/，直接嵌入（不叫 vendor/：那是 Go 的依赖 vendoring 目录）。
//  2. 主窗口 ExecJS 拿不到返回值（同 Tauri）。注入片段跑完后动态 import('/wails/runtime.js')，
//     用 Call.ByName 调 PageResult 把结果送回，Go 侧按 id 用 channel 等待。
//     能这样做的前提是主窗口页面与资源服务器同源——所以 Vite 要经本壳反代，而不是直接加载 http://localhost:7193。
//
// ============================================================
package main

import (
	"context"
	"embed"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/wailsapp/wails/v3/pkg/application"
)

//go:embed all:spec-windows
var windowsFS embed.FS

//go:embed inject third_party
var localFS embed.FS

//go:embed shell-bridge.js
var bridgeJS string

// 应用图标（契约 3.6）：spec/desktop/icon.png，./build 同步到 spec-windows 旁的 spec-icon.png 再嵌入
//
//go:embed spec-icon.png
var appIcon []byte

const appName = "HelloTime Pro -- Wails"

const (
	serviceName  = "main.ShellService."
	frontendDir  = "../../frontends/vue3-ts"
	notFoundCode = "00000000"
)

var shellWindows = map[string]bool{"export": true, "about": true}

func mustRead(p string) string {
	b, err := localFS.ReadFile(p)
	if err != nil {
		log.Fatalf("缺少资源 %s：%v", p, err)
	}
	return string(b)
}

var (
	probeJS       = mustRead("inject/probe.js")
	fetchJS       = mustRead("inject/fetch-capsule.js")
	renderJS      = mustRead("inject/render-card.js")
	exportBtnJS   = mustRead("inject/export-button.js")
	checkEntryJS  = mustRead("inject/check-entry.js")
	htmlToImageJS = mustRead("third_party/html-to-image.js")
)

// ---- 资源服务器：壳窗口 / 运行时 / 反代 Vite -------------------------
func assetHandler(devURL string) http.Handler {
	target, err := url.Parse(devURL)
	if err != nil {
		log.Fatalf("RENDERER_URL 无效：%v", err)
	}
	proxy := httputil.NewSingleHostReverseProxy(target)
	base := proxy.Director
	proxy.Director = func(r *http.Request) {
		base(r)
		r.Host = target.Host // Vite 会拒绝不认识的 Host
		r.Header.Del("Accept-Encoding")
	}
	// Wails 的 ExecJS 要等页面加载了 Wails 运行时、发出 wails:runtime:ready 才会执行（之前的都排队）。
	// 被内嵌的 Vue 页面自己不加载运行时，于是在反代层往 HTML 里插一行运行时脚本——
	// 前端源码不动，只是壳在「送达」页面时加了料（与 Electron preload、Tauri initialization_script 同类）。
	proxy.ModifyResponse = func(res *http.Response) error {
		if !strings.HasPrefix(res.Header.Get("Content-Type"), "text/html") || res.Header.Get("Content-Encoding") != "" {
			return nil
		}
		body, err := io.ReadAll(res.Body)
		_ = res.Body.Close()
		if err != nil {
			return err
		}
		// 同时插入页面内入口（契约 3.4 / 5.1）：通道函数 + 「导出胶囊」按钮，由 /__shell/page-entry.js 提供
		html := strings.Replace(string(body), "</head>",
			`<script type="module" src="/wails/runtime.js"></script><script type="module" src="/__shell/page-entry.js"></script></head>`, 1)
		res.Body = io.NopCloser(strings.NewReader(html))
		res.ContentLength = int64(len(html))
		res.Header.Set("Content-Length", strconv.Itoa(len(html)))
		return nil
	}
	windows, _ := fs.Sub(windowsFS, "spec-windows")
	runtimeServer := application.BundledAssetFileServer(windows)

	debugLog := os.Getenv("HELLO_DEBUG") != ""
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if debugLog {
			log.Printf("[asset] %s %s", r.Method, r.URL.String())
		}
		switch {
		case r.URL.Path == "/wails/runtime.js":
			runtimeServer.ServeHTTP(w, r)
		case r.URL.Path == "/__shell/page-entry.js":
			// 主窗口的页面内入口：通道函数只做「打开导出对话框」一件事，再安装按钮
			w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
			_, _ = w.Write([]byte(`import { Call } from "/wails/runtime.js";
window.__helloShellOpenExport = () => Call.ByName("` + serviceName + `OpenExportFromPage");
(` + exportBtnJS + `)();
`))
		case r.URL.Path == "/__shell/shell-bridge.js":
			w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
			_, _ = w.Write([]byte(bridgeJS))
		case strings.HasPrefix(r.URL.Path, "/__shell/"):
			name := strings.TrimPrefix(r.URL.Path, "/__shell/")
			b, err := fs.ReadFile(windows, name)
			if err != nil {
				http.NotFound(w, r)
				return
			}
			if strings.HasSuffix(name, ".html") {
				// 壳窗口的桥：资源服务器在 HTML 里插一个脚本标签，先于页面脚本定义 shellBridge
				// （Electron 用 preload，Tauri 用 initialization_script）
				b = []byte(strings.Replace(string(b), "</head>", `<script src="shell-bridge.js"></script></head>`, 1))
				w.Header().Set("Content-Type", "text/html; charset=utf-8")
			} else if strings.HasSuffix(name, ".css") {
				w.Header().Set("Content-Type", "text/css; charset=utf-8")
			} else {
				w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
			}
			_, _ = w.Write(b)
		default:
			proxy.ServeHTTP(w, r)
		}
	})
}

// ---- 绑定给网页的 Service ---------------------------------------------
type ShellService struct {
	app         *application.App
	openExport  func(query string)
	entryClicks atomic.Int64
	main        *application.WebviewWindow
	nextID      atomic.Int64
	mu          sync.Mutex
	pending     map[int64]chan pageReply
}

type pageReply struct {
	ok    bool
	value json.RawMessage
}

func callerName(ctx context.Context) string {
	if w, ok := ctx.Value(application.WindowKey).(application.Window); ok {
		return w.Name()
	}
	return ""
}

func requireShellWindow(ctx context.Context) error {
	if !shellWindows[callerName(ctx)] {
		return errors.New("拒绝：非壳自有窗口")
	}
	return nil
}

// PageResult：注入主窗口的片段跑完后调用它回传结果。只接受主窗口。
func (s *ShellService) PageResult(ctx context.Context, id int64, ok bool, value json.RawMessage) {
	if callerName(ctx) != "main" {
		return
	}
	s.mu.Lock()
	ch := s.pending[id]
	delete(s.pending, id)
	s.mu.Unlock()
	if ch != nil {
		ch <- pageReply{ok: ok, value: value}
	}
}

// runInPage 在主窗口页面里执行一个注入片段（函数表达式），等待其结果。
func (s *ShellService) runInPage(snippet string, args any, timeout time.Duration) (json.RawMessage, error) {
	argsJSON, _ := json.Marshal(args)
	id := s.nextID.Add(1)
	ch := make(chan pageReply, 1)
	s.mu.Lock()
	s.pending[id] = ch
	s.mu.Unlock()
	js := fmt.Sprintf(`(() => {
  const send = (ok, v) => import("/wails/runtime.js").then((rt) => rt.Call.ByName("%sPageResult", %d, ok, ok ? v : String((v && v.message) || v)));
  try { Promise.resolve((%s)(%s)).then((v) => send(true, v), (e) => send(false, e)); } catch (e) { send(false, e); }
})();`, serviceName, id, snippet, argsJSON)
	s.main.ExecJS(js)
	select {
	case r := <-ch:
		if !r.ok {
			var msg string
			_ = json.Unmarshal(r.value, &msg)
			return nil, errors.New(msg)
		}
		return r.value, nil
	case <-time.After(timeout):
		s.mu.Lock()
		delete(s.pending, id)
		s.mu.Unlock()
		return nil, errors.New("timeout")
	}
}

type probeResult struct {
	Origin      string  `json:"origin"`
	Path        string  `json:"path"`
	DetailCode  *string `json:"detailCode"`
	ReceiptCode *string `json:"receiptCode"`
	NotFound    bool    `json:"notFound"`
	Draft       bool    `json:"draft"`
}

func (s *ShellService) probe() *probeResult {
	raw, err := s.runInPage(probeJS, map[string]any{}, 2*time.Second)
	if err != nil {
		return nil
	}
	var p probeResult
	if json.Unmarshal(raw, &p) != nil {
		return nil
	}
	return &p
}

func eq(p *string, v string) bool { return p != nil && *p == v }

// navigateToCapsule 把主窗口带到 /capsules/<code>，等页面给出结论：ok / notfound / timeout。
func (s *ShellService) navigateToCapsule(code string) string {
	target := "/capsules/" + code
	if p := s.probe(); p == nil || !eq(p.DetailCode, code) {
		// 整页加载：不依赖各前端路由的内部实现；登录态由前端用自己的 refresh token 恢复。
		s.main.SetURL(target)
		time.Sleep(300 * time.Millisecond)
	}
	deadline := time.Now().Add(20 * time.Second)
	for time.Now().Before(deadline) {
		if p := s.probe(); p != nil {
			if eq(p.DetailCode, code) {
				return "ok"
			}
			if p.NotFound && p.Path == target {
				return "notfound"
			}
		}
		time.Sleep(300 * time.Millisecond)
	}
	return "timeout"
}

func (s *ShellService) Prefill(ctx context.Context) (map[string]any, error) {
	if err := requireShellWindow(ctx); err != nil {
		return nil, err
	}
	var pageCode any
	draft := false
	if p := s.probe(); p != nil {
		if p.DetailCode != nil {
			pageCode = *p.DetailCode
		} else if p.ReceiptCode != nil {
			pageCode = *p.ReceiptCode
		}
		draft = p.Draft
	}
	clip, _ := s.app.Clipboard.Text()
	return map[string]any{"pageCode": pageCode, "clipboardText": clip, "draft": draft}, nil
}

func (s *ShellService) Prepare(ctx context.Context, code string, format string) (map[string]any, error) {
	if err := requireShellWindow(ctx); err != nil {
		return nil, err
	}
	if nav := s.navigateToCapsule(code); nav != "ok" {
		return map[string]any{"status": nav}, nil
	}
	fail := func(err error) (map[string]any, error) {
		return map[string]any{"status": "error", "message": err.Error()}, nil
	}
	if format == "png" {
		has, err := s.runInPage("() => !!window.htmlToImage", map[string]any{}, 5*time.Second)
		if err != nil {
			return fail(err)
		}
		if string(has) != "true" {
			s.main.ExecJS(htmlToImageJS)
		}
		raw, err := s.runInPage(renderJS, map[string]any{"code": code}, 30*time.Second)
		if err != nil {
			return fail(err)
		}
		var dataURL string
		_ = json.Unmarshal(raw, &dataURL)
		return map[string]any{"status": "ok", "dataUrl": dataURL}, nil
	}
	raw, err := s.runInPage(fetchJS, map[string]any{"code": code}, 15*time.Second)
	if err != nil {
		return fail(err)
	}
	var res struct {
		Status int `json:"status"`
		Body   *struct {
			Success bool            `json:"success"`
			Data    json.RawMessage `json:"data"`
			Message *string         `json:"message"`
		} `json:"body"`
	}
	if err := json.Unmarshal(raw, &res); err != nil {
		return fail(err)
	}
	switch {
	case res.Status == 404:
		return map[string]any{"status": "notfound"}, nil
	case res.Status == 200 && res.Body != nil && res.Body.Success:
		return map[string]any{"status": "ok", "capsule": res.Body.Data}, nil
	case res.Body != nil && res.Body.Message != nil:
		return fail(errors.New(*res.Body.Message))
	default:
		return fail(fmt.Errorf("HTTP %d", res.Status))
	}
}

type SaveFile struct {
	FileName string `json:"fileName"`
	Encoding string `json:"encoding"`
	Content  string `json:"content"`
}

func (s *ShellService) Save(ctx context.Context, file SaveFile) (map[string]any, error) {
	if err := requireShellWindow(ctx); err != nil {
		return nil, err
	}
	data := []byte(file.Content)
	if file.Encoding == "base64" {
		b, err := base64.StdEncoding.DecodeString(file.Content)
		if err != nil {
			return nil, err
		}
		data = b
	}
	var path string
	if out := os.Getenv("HELLO_SELFTEST_OUT"); out != "" {
		path = filepath.Join(out, file.FileName)
	} else {
		ext := strings.TrimPrefix(filepath.Ext(file.FileName), ".")
		dialog := s.app.Dialog.SaveFile().
			SetMessage("保存导出的胶囊").
			SetFilename(file.FileName).
			AddFilter(strings.ToUpper(ext), "*."+ext)
		if home, err := os.UserHomeDir(); err == nil {
			dialog = dialog.SetDirectory(filepath.Join(home, "Downloads"))
		}
		if w, ok := ctx.Value(application.WindowKey).(application.Window); ok {
			dialog = dialog.AttachToWindow(w)
		}
		chosen, err := dialog.PromptForSingleSelection()
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		if chosen == "" {
			return map[string]any{"ok": false, "canceled": true}, nil
		}
		path = chosen
	}
	if err := os.WriteFile(path, data, 0o644); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	return map[string]any{"ok": true, "path": path}, nil
}

func wailsVersion() string {
	if info, ok := debug.ReadBuildInfo(); ok {
		for _, d := range info.Deps {
			if d.Path == "github.com/wailsapp/wails/v3" {
				return d.Version
			}
		}
	}
	return "v3"
}

func frontendVersion() string {
	b, err := os.ReadFile(filepath.Join(frontendDir, "package.json"))
	if err != nil {
		return "?"
	}
	var pkg struct {
		Version string `json:"version"`
	}
	_ = json.Unmarshal(b, &pkg)
	return pkg.Version
}

func (s *ShellService) about() map[string]any {
	engine := map[string]string{"darwin": "WKWebView", "windows": "WebView2", "linux": "WebKitGTK"}[runtime.GOOS]
	current := "—" // Wails 的窗口对象不提供当前 URL 的读取，用页面探测得到
	if p := s.probe(); p != nil {
		current = p.Origin + p.Path
	}
	rows := [][2]string{
		{"桌面壳", "Wails " + wailsVersion()},
		{"渲染引擎", "系统 WebView · " + engine},
		{"壳语言", "Go " + strings.TrimPrefix(runtime.Version(), "go")},
		{"桥接方式", "Wails 运行时 Call.ByName → Service 方法；主窗口注入用 ExecJS，结果经 Call.ByName 回传"},
		{"内嵌前端", fmt.Sprintf("frontends/vue3-ts（%s）", frontendVersion())},
		{"当前地址", current},
		{"平台", runtime.GOOS + " " + runtime.GOARCH},
	}
	out := make([]map[string]string, 0, len(rows))
	for _, r := range rows {
		out = append(out, map[string]string{"label": r[0], "value": r[1]})
	}
	return map[string]any{"title": "关于本壳 · Wails", "rows": out}
}

func (s *ShellService) AboutInfo(ctx context.Context) (map[string]any, error) {
	if err := requireShellWindow(ctx); err != nil {
		return nil, err
	}
	return s.about(), nil
}

func (s *ShellService) Close(ctx context.Context) error {
	if err := requireShellWindow(ctx); err != nil {
		return err
	}
	if w, ok := ctx.Value(application.WindowKey).(application.Window); ok {
		go w.Close() // 不在本次调用里同步关自己，避免回包前窗口已销毁
	}
	return nil
}

// OpenExportFromPage：主窗口通道（契约 5.1），页面内「导出胶囊」按钮点击时调用。只接受主窗口。
func (s *ShellService) OpenExportFromPage(ctx context.Context) {
	if callerName(ctx) != "main" {
		return
	}
	s.entryClicks.Add(1)
	application.InvokeSync(func() { s.openExport("") })
}

func (s *ShellService) SelftestEntry(ctx context.Context) (map[string]any, error) {
	if err := requireShellWindow(ctx); err != nil {
		return nil, err
	}
	before := s.entryClicks.Load()
	raw, err := s.runInPage(checkEntryJS, map[string]any{}, 5*time.Second)
	if err != nil {
		return nil, err
	}
	var r map[string]any
	_ = json.Unmarshal(raw, &r)
	deadline := time.Now().Add(2 * time.Second)
	for s.entryClicks.Load() == before && time.Now().Before(deadline) {
		time.Sleep(100 * time.Millisecond)
	}
	r["clicked"] = s.entryClicks.Load() > before
	return r, nil
}

func (s *ShellService) SelftestDone(ctx context.Context, report map[string]any) error {
	if err := requireShellWindow(ctx); err != nil {
		return err
	}
	status := map[string]any{}
	if steps, ok := report["steps"].([]any); ok {
		for _, st := range steps {
			if m, ok := st.(map[string]any); ok {
				status[fmt.Sprint(m["step"])] = m
			}
		}
	}
	get := func(step, key string) any {
		if m, ok := status[step].(map[string]any); ok {
			return m[key]
		}
		return nil
	}
	ok := report["error"] == nil &&
		get("export-json", "status") == "saved" && get("export-md", "status") == "saved" && get("export-png", "status") == "saved" &&
		get("prefill-after", "pageCode") == report["code"] && get("export-missing", "status") == "notfound" &&
		get("entry", "present") == true && get("entry", "sameClass") == true && get("entry", "clicked") == true
	report["about"] = s.about()
	report["ok"] = ok
	out := filepath.Join(os.Getenv("HELLO_SELFTEST_OUT"), "report.json")
	b, _ := json.MarshalIndent(report, "", "  ")
	if err := os.WriteFile(out, b, 0o644); err != nil {
		return err
	}
	verdict := "FAIL"
	if ok {
		verdict = "PASS"
	}
	fmt.Printf("[selftest] %s → %s\n", verdict, out)
	code := 1
	if ok {
		code = 0
	}
	go func() {
		time.Sleep(200 * time.Millisecond)
		os.Exit(code)
	}()
	return nil
}

// ---- 壳自有窗口 ---------------------------------------------------------
func openShellWindow(app *application.App, name, file, title string, w, h int, query string) {
	if win, ok := app.Window.GetByName(name); ok {
		win.Focus()
		return
	}
	u := "/__shell/" + file
	if query != "" {
		u += "?" + query
	}
	app.Window.NewWithOptions(application.WebviewWindowOptions{
		Name:                name,
		Title:               title,
		Width:               w,
		Height:              h,
		DisableResize:       true,
		MinimiseButtonState: application.ButtonHidden,
		MaximiseButtonState: application.ButtonHidden,
		URL:                 u,
	}).Show()
}

func buildMenu(app *application.App, openExport func(), openAbout func()) *application.Menu {
	menu := app.NewMenu()
	isMac := runtime.GOOS == "darwin"
	if isMac {
		appMenu := menu.AddSubmenu(appName)
		appMenu.Add("关于本壳").OnClick(func(*application.Context) { openAbout() })
		appMenu.AddSeparator()
		appMenu.AddRole(application.ServicesMenu)
		appMenu.AddSeparator()
		appMenu.AddRole(application.Hide)
		appMenu.AddRole(application.HideOthers)
		appMenu.AddRole(application.UnHide)
		appMenu.AddSeparator()
		appMenu.AddRole(application.Quit)
	}
	capsule := menu.AddSubmenu("胶囊")
	capsule.Add("导出胶囊…").SetAccelerator("CmdOrCtrl+E").OnClick(func(*application.Context) { openExport() })
	capsule.AddSeparator()
	capsule.AddRole(application.CloseWindow)
	// 编辑菜单不能省：macOS 上没有它，WebView 输入框里的 ⌘C / ⌘V 不生效
	menu.AddRole(application.EditMenu)
	if !isMac {
		menu.AddSubmenu("帮助").Add("关于本壳").OnClick(func(*application.Context) { openAbout() })
	}
	return menu
}

func main() {
	devURL := os.Getenv("RENDERER_URL")
	if devURL == "" {
		devURL = "http://localhost:7193"
	}
	shell := &ShellService{pending: map[int64]chan pageReply{}}
	app := application.New(application.Options{
		Name:        appName,
		Icon:        appIcon, // macOS 上即 NSApp 的应用图标（程序坞）
		Description: "HelloTime Pro · Wails 桌面壳（内嵌 Vue 前端）",
		Services:    []application.Service{application.NewService(shell)},
		Assets:      application.AssetOptions{Handler: assetHandler(devURL)},
		Mac:         application.MacOptions{ApplicationShouldTerminateAfterLastWindowClosed: true},
	})
	shell.app = app
	shell.main = app.Window.NewWithOptions(application.WebviewWindowOptions{
		Name:     "main",
		Title:    appName,
		Width:    1180,
		Height:   820,
		MinWidth: 380,
		URL:      "/",
	})

	openExport := func(query string) {
		openShellWindow(app, "export", "export.html", "导出胶囊", 440, 360, query)
	}
	openAbout := func() { openShellWindow(app, "about", "about.html", "关于本壳", 480, 380, "") }
	shell.openExport = openExport
	app.Menu.Set(buildMenu(app, func() { openExport("") }, openAbout))

	// 自测模式（./test 使用）：主页面可探测后，自动打开导出窗口跑完整链路
	if code := os.Getenv("HELLO_SELFTEST_CODE"); code != "" {
		go func() {
			deadline := time.Now().Add(90 * time.Second)
			for shell.probe() == nil {
				if time.Now().After(deadline) {
					fmt.Println("[selftest] 主页面 90s 内不可探测")
					os.Exit(1)
				}
				time.Sleep(500 * time.Millisecond)
			}
			application.InvokeSync(func() { openExport("auto=" + code + "&missing=" + notFoundCode) })
			time.Sleep(120 * time.Second)
			fmt.Println("[selftest] 总超时")
			os.Exit(1)
		}()
	}

	if err := app.Run(); err != nil {
		log.Fatal(err)
	}
}
