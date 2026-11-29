// ============================================================
// 登录凭据存 Windows 凭据保险箱（PasswordVault / Credential Locker）：
// refresh token 与用户信息序列化成一条凭据。保险箱不可用时退回应用数据目录的文件。
// ============================================================

using System.Text.Json;
using HelloTime.Core;
using Windows.Security.Credentials;

namespace HelloTimePro.Services;

public sealed class VaultTokenStore : ITokenStore
{
    private const string Resource = "HelloTime Pro";
    private const string Account = "auth";
    private readonly PasswordVault _vault = new();

    public PersistedAuth? Load()
    {
        try
        {
            var c = _vault.Retrieve(Resource, Account);
            c.RetrievePassword();
            return JsonSerializer.Deserialize<PersistedAuth>(c.Password, Json.Options);
        }
        catch { return null; }   // 没有条目时 Retrieve 抛异常
    }

    public void Save(PersistedAuth auth)
    {
        Clear();
        _vault.Add(new PasswordCredential(Resource, Account, JsonSerializer.Serialize(auth, Json.Options)));
    }

    public void Clear()
    {
        try { _vault.Remove(_vault.Retrieve(Resource, Account)); } catch { }
    }

    /// app 用的存储：先试凭据保险箱，不可用就用文件
    public static (ITokenStore Store, string Label) Preferred()
    {
        try
        {
            var v = new VaultTokenStore();
            _ = v._vault.RetrieveAll();
            return (v, "Windows 凭据保险箱");
        }
        catch
        {
            return (new FileTokenStore(Prefs.Dir), "应用数据目录");
        }
    }
}
