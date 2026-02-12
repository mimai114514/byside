using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.CoreAudioApi.Interfaces;
using BysideAgent.Models;

namespace BysideAgent.Services;

/// <summary>
/// 音频会话通知回调 - 用于监听新的音频会话创建事件
/// </summary>
internal class AudioSessionNotification : IAudioSessionNotification
{
    private readonly Action _onSessionCreated;

    public AudioSessionNotification(Action onSessionCreated)
    {
        _onSessionCreated = onSessionCreated;
    }

    public int OnSessionCreated(IAudioSessionControl newSession)
    {
        Console.WriteLine("[AudioService] 检测到新的音频会话创建");
        _onSessionCreated?.Invoke();
        return 0; // S_OK
    }
}

/// <summary>
/// 音频服务 - 管理系统音频会话和音量控制
/// </summary>
public class AudioService : IDisposable
{
    private readonly MMDeviceEnumerator _deviceEnumerator;
    private MMDevice? _defaultDevice;
    private readonly Dictionary<int, string?> _iconCache = new();
    private AudioSessionNotification? _sessionNotification;
    private bool _sessionsChanged = true; // 标记会话列表是否有变化

    public AudioService()
    {
        _deviceEnumerator = new MMDeviceEnumerator();
        RefreshDefaultDevice();
        RegisterSessionNotification();
    }

    /// <summary>
    /// 注册音频会话通知
    /// </summary>
    private void RegisterSessionNotification()
    {
        if (_defaultDevice == null) return;

        try
        {
            _sessionNotification = new AudioSessionNotification(() =>
            {
                _sessionsChanged = true;
            });
            _defaultDevice.AudioSessionManager.OnSessionCreated += (sender, newSession) =>
            {
                Console.WriteLine("[AudioService] 检测到新的音频会话创建 (事件)");
                _sessionsChanged = true;
            };
            Console.WriteLine("[AudioService] 已注册音频会话通知");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[AudioService] 注册音频会话通知失败: {ex.Message}");
        }
    }

    /// <summary>
    /// 刷新默认音频设备
    /// </summary>
    private void RefreshDefaultDevice()
    {
        try
        {
            _defaultDevice = _deviceEnumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[AudioService] 获取默认音频设备失败: {ex.Message}");
        }
    }

    /// <summary>
    /// 刷新默认音频设备以获取最新的音频会话
    /// 只在检测到新会话创建时才刷新，避免频繁调用造成性能开销
    /// </summary>
    private void RefreshDefaultDeviceForSessions()
    {
        // 如果没有检测到新会话且设备已存在，则跳过刷新
        if (!_sessionsChanged && _defaultDevice != null)
        {
            return;
        }

        try
        {
            Console.WriteLine("[AudioService] 刷新音频设备以获取新会话");
            
            // 释放旧的设备实例（如果存在）
            // 注意：这会使之前获取的 session 引用失效
            var oldDevice = _defaultDevice;
            
            // 重新获取设备实例
            _defaultDevice = _deviceEnumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            
            // 重新注册会话通知
            if (_defaultDevice != null && oldDevice != _defaultDevice)
            {
                try
                {
                    _defaultDevice.AudioSessionManager.OnSessionCreated += (sender, newSession) =>
                    {
                        Console.WriteLine("[AudioService] 检测到新的音频会话创建 (事件)");
                        _sessionsChanged = true;
                    };
                }
                catch { }
            }
            
            _sessionsChanged = false;
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[AudioService] 刷新音频设备失败: {ex.Message}");
        }
    }

    /// <summary>
    /// 获取所有音频会话列表
    /// </summary>
    public List<AudioSessionInfo> GetAudioSessions()
    {
        var sessions = new List<AudioSessionInfo>();

        // 每次获取会话时都刷新设备，以确保能获取到新创建的音频会话
        // 这是因为 NAudio 的 Sessions 属性会缓存会话列表
        RefreshDefaultDeviceForSessions();

        if (_defaultDevice == null)
        {
            return sessions;
        }

        try
        {
            var sessionManager = _defaultDevice.AudioSessionManager;
            var sessionEnumerator = sessionManager.Sessions;
            var activeProcessIds = new HashSet<int>();

            for (int i = 0; i < sessionEnumerator.Count; i++)
            {
                var session = sessionEnumerator[i];
                var processId = (int)session.GetProcessID;

                // 跳过系统进程
                if (processId == 0) continue;

                var sessionId = session.GetSessionIdentifier ?? processId.ToString();
                
                // 跳过 Windows 内部音频会话（路由/环回会话，SessionId 中包含 |#）
                if (sessionId.Contains("|#"))
                {
                    Console.WriteLine($"[AudioService] 跳过系统内部会话: ProcessId={processId}");
                    continue;
                }

                Console.WriteLine($"[AudioService] 发现会话: SessionId={sessionId}, ProcessId={processId}");

                activeProcessIds.Add(processId);

                try
                {
                    var simpleVolume = session.SimpleAudioVolume;
                    string processName = "Unknown";
                    string displayName = session.DisplayName ?? "";
                    string? iconBase64 = null;

                    // 1. 尝试从缓存获取图标
                    if (_iconCache.TryGetValue(processId, out var cachedIcon))
                    {
                        iconBase64 = cachedIcon;
                        
                        // 如果有缓存，我们也顺便尝试更新一下名字（如果之前是默认名字）
                        try {
                             var process = Process.GetProcessById(processId);
                             processName = process.ProcessName;
                             if (string.IsNullOrEmpty(displayName)) displayName = processName;
                        } catch { } // 忽略进程查找失败，使用默认值
                    }
                    else
                    {
                        // 2. 缓存未命中，执行完整获取
                        try
                        {
                            var process = Process.GetProcessById(processId);
                            processName = process.ProcessName;
                            if (string.IsNullOrEmpty(displayName))
                            {
                                displayName = processName;
                            }
                            iconBase64 = GetProcessIconBase64(process);
                        }
                        catch (ArgumentException)
                        {
                            // 进程可能已经退出
                            if (string.IsNullOrEmpty(displayName))
                            {
                                displayName = $"进程 {processId}";
                            }
                            // 进程退出时 icon 为 null
                        }

                        // 加入缓存（即使是 null 也缓存，避免重复失败尝试）
                        _iconCache[processId] = iconBase64;
                    }

                    var sessionInfo = new AudioSessionInfo
                    {
                        SessionId = session.GetSessionIdentifier ?? processId.ToString(),
                        ProcessId = processId,
                        ProcessName = processName,
                        DisplayName = displayName,
                        Volume = simpleVolume.Volume,
                        IsMuted = simpleVolume.Mute,
                        IconBase64 = iconBase64
                    };

                    sessions.Add(sessionInfo);
                }
                catch { }
            }

            // 清理过期的缓存
            var deadProcessIds = _iconCache.Keys.Where(k => !activeProcessIds.Contains(k)).ToList();
            foreach (var pid in deadProcessIds)
            {
                _iconCache.Remove(pid);
            }
        }
        catch { }

        return sessions;
    }

    /// <summary>
    /// 设置指定会话的音量
    /// </summary>
    /// <param name="processId">进程ID</param>
    /// <param name="volume">音量 (0.0 - 1.0)</param>
    public bool SetSessionVolume(int processId, float volume)
    {
        volume = Math.Clamp(volume, 0f, 1f);

        var session = FindSessionByProcessId(processId);
        if (session == null) return false;

        try
        {
            session.SimpleAudioVolume.Volume = volume;
            return true;
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[AudioService] 设置音量失败: {ex.Message}");
            return false;
        }
    }

    /// <summary>
    /// 设置指定会话的静音状态
    /// </summary>
    public bool SetSessionMute(int processId, bool mute)
    {
        var session = FindSessionByProcessId(processId);
        if (session == null) return false;

        try
        {
            session.SimpleAudioVolume.Mute = mute;
            return true;
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[AudioService] 设置静音失败: {ex.Message}");
            return false;
        }
    }

    /// <summary>
    /// 获取/设置主音量
    /// </summary>
    public float MasterVolume
    {
        get => _defaultDevice?.AudioEndpointVolume.MasterVolumeLevelScalar ?? 0f;
        set
        {
            if (_defaultDevice != null)
            {
                _defaultDevice.AudioEndpointVolume.MasterVolumeLevelScalar = Math.Clamp(value, 0f, 1f);
            }
        }
    }

    /// <summary>
    /// 获取/设置主音量静音状态
    /// </summary>
    public bool MasterMute
    {
        get => _defaultDevice?.AudioEndpointVolume.Mute ?? false;
        set
        {
            if (_defaultDevice != null)
            {
                _defaultDevice.AudioEndpointVolume.Mute = value;
            }
        }
    }

    /// <summary>
    /// 根据进程ID查找音频会话
    /// </summary>
    private AudioSessionControl? FindSessionByProcessId(int processId)
    {
        if (_defaultDevice == null) return null;

        try
        {
            var sessionEnumerator = _defaultDevice.AudioSessionManager.Sessions;
            for (int i = 0; i < sessionEnumerator.Count; i++)
            {
                var session = sessionEnumerator[i];
                if ((int)session.GetProcessID == processId)
                {
                    return session;
                }
            }
        }
        catch { }

        return null;
    }

    /// <summary>
    /// 获取进程图标的 Base64 编码
    /// </summary>
    private string? GetProcessIconBase64(Process process)
    {
        try
        {
            var mainModule = process.MainModule;
            if (mainModule?.FileName == null) return null;

            using var icon = Icon.ExtractAssociatedIcon(mainModule.FileName);
            if (icon == null) return null;

            using var bitmap = icon.ToBitmap();
            using var ms = new MemoryStream();
            bitmap.Save(ms, System.Drawing.Imaging.ImageFormat.Png);
            return Convert.ToBase64String(ms.ToArray());
        }
        catch
        {
            return null;
        }
    }

    public void Dispose()
    {
        _defaultDevice?.Dispose();
        _deviceEnumerator.Dispose();
    }
}
