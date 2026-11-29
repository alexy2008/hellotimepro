// ============================================================
// 登录态持久化：refresh token + 用户信息（access token 只在内存）。
// app 里用 Windows 凭据保险箱（PasswordVault，见 HelloTimePro/Services/VaultTokenStore.cs）；
// 这里放接口、单测用的内存实现，以及凭据保险箱不可用时的文件实现。
// ============================================================

using System.Text.Json;

namespace HelloTime.Core;

public interface ITokenStore
{
    PersistedAuth? Load();
    void Save(PersistedAuth auth);
    void Clear();
}

/// 测试用：只放内存
public sealed class MemoryTokenStore(PersistedAuth? value = null) : ITokenStore
{
    private readonly object _gate = new();
    private PersistedAuth? _value = value;
    public PersistedAuth? Load() { lock (_gate) return _value; }
    public void Save(PersistedAuth auth) { lock (_gate) _value = auth; }
    public void Clear() { lock (_gate) _value = null; }
}

/// 退路：存到应用数据目录的 auth.json
public sealed class FileTokenStore : ITokenStore
{
    private readonly string _path;

    public FileTokenStore(string directory)
    {
        Directory.CreateDirectory(directory);
        _path = Path.Combine(directory, "auth.json");
    }

    public PersistedAuth? Load()
    {
        try { return JsonSerializer.Deserialize<PersistedAuth>(File.ReadAllText(_path), Json.Options); }
        catch { return null; }
    }

    public void Save(PersistedAuth auth)
    {
        var tmp = _path + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(auth, Json.Options));
        File.Move(tmp, _path, overwrite: true);
    }

    public void Clear() { try { File.Delete(_path); } catch { } }
}
