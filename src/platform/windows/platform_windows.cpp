// Windows implementation of Platform. See ../platform.h for the contract.

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <winsock2.h>
#include <windows.h>
#include <aclapi.h>
#include <dpapi.h>
#include <iphlpapi.h>
#include <sddl.h>
#include <tlhelp32.h>

#include "../platform.h"

#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QCoreApplication>
#include <QSettings>
#include <QStandardPaths>

#include <algorithm>
#include <vector>

namespace {

const QLatin1String kDpapiPrefix("dpapi:");

/// Accounts that already control the machine, so a file they own or may write
/// is no more dangerous than the system itself (the equivalent of "root").
bool isTrustedSid(PSID sid) {
    static const std::vector<QByteArray> trusted = [] {
        std::vector<QByteArray> out;
        const wchar_t *names[] = {
            L"S-1-5-18",     // SYSTEM
            L"S-1-5-32-544", // Administrators
            L"S-1-3-0",      // CREATOR OWNER (inherit-only template)
            L"S-1-3-4",      // OWNER RIGHTS (owner is validated separately)
            L"S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464", // TrustedInstaller
        };
        for (const wchar_t *name : names) {
            PSID s = nullptr;
            if (ConvertStringSidToSidW(name, &s)) {
                out.emplace_back(static_cast<const char *>(s), int(GetLengthSid(s)));
                LocalFree(s);
            }
        }
        HANDLE token = nullptr;
        if (OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) {
            DWORD size = 0;
            GetTokenInformation(token, TokenUser, nullptr, 0, &size);
            std::vector<BYTE> buf(size);
            if (size && GetTokenInformation(token, TokenUser, buf.data(), size, &size)) {
                PSID s = reinterpret_cast<TOKEN_USER *>(buf.data())->User.Sid;
                out.emplace_back(static_cast<const char *>(s), int(GetLengthSid(s)));
            }
            CloseHandle(token);
        }
        return out;
    }();
    for (const QByteArray &t : trusted) {
        if (EqualSid(sid, const_cast<char *>(t.constData())))
            return true;
    }
    return false;
}

/// Owner and every account with a write-like allow ACE must be trusted.
bool onlyTrustedCanWrite(const QString &path) {
    std::wstring native = QDir::toNativeSeparators(path).toStdWString();
    PSID owner = nullptr;
    PACL dacl = nullptr;
    PSECURITY_DESCRIPTOR sd = nullptr;
    if (GetNamedSecurityInfoW(native.data(), SE_FILE_OBJECT,
                              OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION,
                              &owner, nullptr, &dacl, nullptr, &sd) != ERROR_SUCCESS)
        return false;

    // A null DACL grants everyone full access.
    bool safe = owner && isTrustedSid(owner) && dacl;
    // FILE_WRITE_DATA / FILE_APPEND_DATA double as "add file" / "add
    // subdirectory" on directories.
    constexpr DWORD kWriteMask = FILE_WRITE_DATA | FILE_APPEND_DATA | FILE_DELETE_CHILD
                                 | DELETE | WRITE_DAC | WRITE_OWNER | GENERIC_WRITE | GENERIC_ALL;
    for (DWORD i = 0; safe && i < dacl->AceCount; ++i) {
        void *raw = nullptr;
        if (!GetAce(dacl, i, &raw))
            continue;
        const auto *header = static_cast<ACE_HEADER *>(raw);
        if (header->AceFlags & INHERIT_ONLY_ACE)
            continue; // applies to children only, not to this object
        if (header->AceType != ACCESS_ALLOWED_ACE_TYPE)
            continue;
        auto *ace = static_cast<ACCESS_ALLOWED_ACE *>(raw);
        if ((ace->Mask & kWriteMask) && !isTrustedSid(&ace->SidStart))
            safe = false;
    }
    LocalFree(sd);
    return safe;
}

/// Command line of another process of this user. Empty when it is not readable.
QString processCommandLine(DWORD pid) {
    using NtQueryFn = LONG(WINAPI *)(HANDLE, int, PVOID, ULONG, PULONG);
    static const auto query = reinterpret_cast<NtQueryFn>(reinterpret_cast<void *>(
        GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "NtQueryInformationProcess")));
    if (!query)
        return {};
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!h)
        return {};

    struct NtUnicodeString { USHORT Length; USHORT MaximumLength; PWSTR Buffer; };
    constexpr int kProcessCommandLineInformation = 60; // Windows 8.1+
    ULONG size = 0;
    query(h, kProcessCommandLineInformation, nullptr, 0, &size);
    QString out;
    if (size >= sizeof(NtUnicodeString)) {
        std::vector<BYTE> buf(size + 64);
        if (query(h, kProcessCommandLineInformation, buf.data(), ULONG(buf.size()), &size) >= 0) {
            const auto *us = reinterpret_cast<NtUnicodeString *>(buf.data());
            out = QString::fromWCharArray(us->Buffer, us->Length / int(sizeof(wchar_t)));
        }
    }
    CloseHandle(h);
    return out;
}

template <typename Row, typename Table>
void collectPorts(ULONG family, DWORD pid, QList<int> &ports) {
    DWORD size = 0;
    GetExtendedTcpTable(nullptr, &size, FALSE, family, TCP_TABLE_OWNER_PID_LISTENER, 0);
    // The table can grow between the two calls, so retry with the new size.
    for (int attempt = 0; attempt < 4; ++attempt) {
        std::vector<BYTE> buf(size + 1024);
        size = DWORD(buf.size());
        const DWORD rc = GetExtendedTcpTable(buf.data(), &size, FALSE, family,
                                             TCP_TABLE_OWNER_PID_LISTENER, 0);
        if (rc == ERROR_INSUFFICIENT_BUFFER)
            continue;
        if (rc != NO_ERROR)
            return;
        const auto *table = reinterpret_cast<Table *>(buf.data());
        for (DWORD i = 0; i < table->dwNumEntries; ++i) {
            const Row &row = table->table[i];
            const int port = ntohs(u_short(row.dwLocalPort));
            if (row.dwOwningPid == pid && port > 0 && !ports.contains(port))
                ports.append(port);
        }
        return;
    }
}

} // namespace

namespace Platform {

bool isExecutableSafe(const QString &path) {
    const QFileInfo fi(path);
    return fi.isFile() && onlyTrustedCanWrite(fi.absoluteFilePath())
        && onlyTrustedCanWrite(fi.absolutePath());
}

QStringList extraExecutableDirs() {
    // From the environment, not QStandardPaths: its test mode redirects the latter.
    return {
        QDir::homePath() + QStringLiteral("/.local/bin"),           // claude
        qEnvironmentVariable("LOCALAPPDATA") + QStringLiteral("/Programs/OpenAI/Codex/bin"), // codex
        qEnvironmentVariable("APPDATA") + QStringLiteral("/npm"),   // npm -g
        QDir::homePath() + QStringLiteral("/.opencode/bin"),
    };
}

void ensurePrivateDir(const QString &path) {
    // Everything we write lives under %LOCALAPPDATA%, whose inherited ACL only
    // grants the user, SYSTEM and Administrators. There is no umask window.
    QDir().mkpath(path);
}

void ensurePrivateFile(const QString &) {}
void lockdownFile(const QString &) {}

std::unique_ptr<QSettings> openCredentialStore() {
    // An INI file, not NativeFormat: that would be the registry, which
    // ProviderRegistry cannot watch for changes.
    // Own subdirectory: ProviderRegistry watches the parent directory, and the
    // usage cache next door (aiusage/cache) is rewritten on every refresh.
    return std::make_unique<QSettings>(
        QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
            + QStringLiteral("/aiusage/credentials/plasmoid.ini"),
        QSettings::IniFormat);
}

QString protectSecret(const QString &plain) {
    if (plain.isEmpty())
        return plain;
    QByteArray bytes = plain.toUtf8();
    DATA_BLOB in{DWORD(bytes.size()), reinterpret_cast<BYTE *>(bytes.data())};
    DATA_BLOB out{};
    if (!CryptProtectData(&in, L"aiusage", nullptr, nullptr, nullptr,
                          CRYPTPROTECT_UI_FORBIDDEN, &out)) {
        // Never fall back to plain text: losing the value is recoverable.
        qWarning("Platform: CryptProtectData failed (%lu); secret not stored", GetLastError());
        return {};
    }
    const QByteArray blob(reinterpret_cast<const char *>(out.pbData), int(out.cbData));
    LocalFree(out.pbData);
    return kDpapiPrefix + QString::fromLatin1(blob.toBase64());
}

QString unprotectSecret(const QString &stored) {
    if (!stored.startsWith(kDpapiPrefix))
        return stored; // booleans, or a value typed by hand into the file
    QByteArray blob = QByteArray::fromBase64(stored.mid(kDpapiPrefix.size()).toLatin1());
    DATA_BLOB in{DWORD(blob.size()), reinterpret_cast<BYTE *>(blob.data())};
    DATA_BLOB out{};
    if (!CryptUnprotectData(&in, nullptr, nullptr, nullptr, nullptr,
                            CRYPTPROTECT_UI_FORBIDDEN, &out)) {
        qWarning("Platform: CryptUnprotectData failed (%lu)", GetLastError());
        return {};
    }
    const QString plain = QString::fromUtf8(reinterpret_cast<const char *>(out.pbData),
                                            int(out.cbData));
    SecureZeroMemory(out.pbData, out.cbData);
    LocalFree(out.pbData);
    return plain;
}

void listProcesses(QObject *context, ProcessListCallback callback) {
    QMetaObject::invokeMethod(context, [callback]() {
        QStringList lines;
        HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if (snap == INVALID_HANDLE_VALUE) {
            callback(false, {});
            return;
        }
        PROCESSENTRY32W entry{};
        entry.dwSize = sizeof(entry);
        for (BOOL ok = Process32FirstW(snap, &entry); ok; ok = Process32NextW(snap, &entry)) {
            QString command = processCommandLine(entry.th32ProcessID);
            if (command.isEmpty())
                command = QString::fromWCharArray(entry.szExeFile);
            lines << QStringLiteral("%1 %2").arg(entry.th32ProcessID).arg(command);
        }
        CloseHandle(snap);
        callback(true, lines);
    }, Qt::QueuedConnection);
}

void listListeningPorts(QObject *context, qint64 pid, PortListCallback callback) {
    QMetaObject::invokeMethod(context, [pid, callback]() {
        QList<int> ports;
        collectPorts<MIB_TCPROW_OWNER_PID, MIB_TCPTABLE_OWNER_PID>(AF_INET, DWORD(pid), ports);
        collectPorts<MIB_TCP6ROW_OWNER_PID, MIB_TCP6TABLE_OWNER_PID>(AF_INET6, DWORD(pid), ports);
        std::sort(ports.begin(), ports.end());
        callback(true, ports);
    }, Qt::QueuedConnection);
}

static QString updaterScript() {
    return QCoreApplication::applicationDirPath() + QStringLiteral("/update.ps1");
}

bool canRunUpdater() {
    // update.ps1 replaces the copy in this directory (windows/scripts/install.ps1).
    // From an unpacked .zip it would install a second one instead.
    const QDir installed(qEnvironmentVariable("LOCALAPPDATA")
                         + QStringLiteral("/Programs/KDE AI Usage Visualizer"));
    return QDir(QCoreApplication::applicationDirPath()) == installed
        && QFileInfo::exists(updaterScript());
}

void runUpdater(QObject *context, std::function<void(bool ok)> callback) {
    // No parent and never deleted while running: ~QProcess() kills the child, and
    // the script has to survive us because it closes and replaces this .exe.
    auto *process = new QProcess;
    process->setProgram(qEnvironmentVariable("SystemRoot")
                        + QStringLiteral("/System32/WindowsPowerShell/v1.0/powershell.exe"));
    process->setArguments({QStringLiteral("-NoProfile"), QStringLiteral("-NonInteractive"),
                           QStringLiteral("-ExecutionPolicy"), QStringLiteral("Bypass"),
                           QStringLiteral("-File"), QDir::toNativeSeparators(updaterScript()),
                           QStringLiteral("-Update")});
    // Not the app directory: Windows refuses to rename a running process's
    // current directory.
    process->setWorkingDirectory(QDir::tempPath());
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                      + QStringLiteral("/aiusage");
    QDir().mkpath(dir);
    // A file, not a pipe: the pipe would break when we exit.
    process->setProcessChannelMode(QProcess::MergedChannels);
    process->setStandardOutputFile(dir + QStringLiteral("/update.log"));
    process->setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments *args) {
        args->flags |= CREATE_NO_WINDOW;
    });
    QObject::connect(process, &QProcess::finished, process, &QObject::deleteLater);
    QObject::connect(process, &QProcess::finished, context,
                     [callback](int code, QProcess::ExitStatus status) {
        callback(status == QProcess::NormalExit && code == 0);
    });
    QObject::connect(process, &QProcess::errorOccurred, context,
                     [callback, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            callback(false);
        }
    });
    process->start();
}

} // namespace Platform
