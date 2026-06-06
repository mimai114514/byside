using System.Text.Json;
using BysideAgent.Models;
using BysideAgent.Services;
using Fleck;

namespace BysideAgent.Handlers;

/// <summary>
/// WebSocket 消息处理器 - 分发和处理来自客户端的请求
/// </summary>
public class MessageHandler
{
    private readonly AudioService _audioService;
    private readonly MediaService _mediaService;
    private readonly MediaInfoService _mediaInfoService;
    private readonly PerformanceService _performanceService;
    private readonly ScreenCaptureService _screenCaptureService;

    private static object? _lastSpwStatusData = null;

    private readonly JsonSerializerOptions _jsonOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        WriteIndented = false
    };

    public MessageHandler(
        AudioService audioService,
        MediaService mediaService,
        MediaInfoService mediaInfoService,
        PerformanceService performanceService,
        ScreenCaptureService screenCaptureService)
    {
        _audioService = audioService;
        _mediaService = mediaService;
        _mediaInfoService = mediaInfoService;
        _performanceService = performanceService;
        _screenCaptureService = screenCaptureService;
    }

    /// <summary>
    /// 处理收到的消息
    /// </summary>
    public async Task<string> HandleMessage(string message, IWebSocketConnection socket)
    {
        try
        {
            var request = JsonSerializer.Deserialize<RequestMessage>(message, _jsonOptions);
            if (request == null)
            {
                return CreateErrorResponse(null, "无效的消息格式");
            }

            Console.WriteLine($"[Handler] 收到请求: {request.Action}");

            return request.Action.ToLower() switch
            {
                // 音频相关
                "getaudiosessions" => HandleGetAudioSessions(request),
                "setvolume" => HandleSetVolume(request),
                "setmute" => HandleSetMute(request),
                "getmastervolume" => HandleGetMasterVolume(request),
                "setmastervolume" => HandleSetMasterVolume(request),

                // 媒体控制
                "playpause" => HandleMediaControl(request, socket, () => _mediaService.PlayPause()),
                "nexttrack" => HandleMediaControl(request, socket, () => _mediaService.NextTrack()),
                "previoustrack" => HandleMediaControl(request, socket, () => _mediaService.PreviousTrack()),
                "stop" => HandleMediaControl(request, socket, () => _mediaService.Stop()),
                "volumeup" => HandleMediaControl(request, socket, () => _mediaService.VolumeUp()),
                "volumedown" => HandleMediaControl(request, socket, () => _mediaService.VolumeDown()),
                "getmediainfo" => await HandleGetMediaInfo(request),
                "seekto" => HandleSeekTo(request),

                // SPW 插件连接
                "register_spw" => HandleRegisterSpw(socket),
                "spw_status" => HandleSpwStatus(request, socket),

                // 性能监控
                "getperformance" => HandleGetPerformance(request),

                // 屏幕截图
                "capturescreen" => HandleCaptureScreen(request),
                "capturescreentodiskandclipboard" => HandleCaptureScreenToDiskAndClipboard(request),

                // 心跳
                "ping" => HandlePing(request),

                _ => CreateErrorResponse(request.Id, $"未知的操作: {request.Action}")
            };
        }
        catch (JsonException ex)
        {
            Console.WriteLine($"[Handler] JSON 解析错误: {ex.Message}");
            return CreateErrorResponse(null, "JSON 解析错误");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[Handler] 处理错误: {ex.Message}");
            return CreateErrorResponse(null, ex.Message);
        }
    }

    #region 音频处理

    private string HandleGetAudioSessions(RequestMessage request)
    {
        var sessions = _audioService.GetAudioSessions();
        return CreateSuccessResponse(request.Id, "getAudioSessions", sessions);
    }

    private string HandleSetVolume(RequestMessage request)
    {
        if (request.Payload == null ||
            !request.Payload.TryGetValue("processId", out var pidObj) ||
            !request.Payload.TryGetValue("volume", out var volObj))
        {
            return CreateErrorResponse(request.Id, "缺少 processId 或 volume 参数");
        }

        // 正确解析 JsonElement
        var processId = ((JsonElement)pidObj).GetInt32();
        var volume = ((JsonElement)volObj).GetSingle();

        var success = _audioService.SetSessionVolume(processId, volume);
        return success
            ? CreateSuccessResponse(request.Id, "setVolume", new { processId, volume })
            : CreateErrorResponse(request.Id, "设置音量失败");
    }

    private string HandleSetMute(RequestMessage request)
    {
        if (request.Payload == null ||
            !request.Payload.TryGetValue("processId", out var pidObj) ||
            !request.Payload.TryGetValue("mute", out var muteObj))
        {
            return CreateErrorResponse(request.Id, "缺少 processId 或 mute 参数");
        }

        // 正确解析 JsonElement
        var processId = ((JsonElement)pidObj).GetInt32();
        var mute = ((JsonElement)muteObj).GetBoolean();

        var success = _audioService.SetSessionMute(processId, mute);
        return success
            ? CreateSuccessResponse(request.Id, "setMute", new { processId, mute })
            : CreateErrorResponse(request.Id, "设置静音失败");
    }

    private string HandleGetMasterVolume(RequestMessage request)
    {
        return CreateSuccessResponse(request.Id, "getMasterVolume", new
        {
            volume = _audioService.MasterVolume,
            muted = _audioService.MasterMute
        });
    }

    private string HandleSetMasterVolume(RequestMessage request)
    {
        if (request.Payload == null ||
            !request.Payload.TryGetValue("volume", out var volObj))
        {
            return CreateErrorResponse(request.Id, "缺少 volume 参数");
        }

        // 正确解析 JsonElement
        _audioService.MasterVolume = ((JsonElement)volObj).GetSingle();
        return CreateSuccessResponse(request.Id, "setMasterVolume", new { volume = _audioService.MasterVolume });
    }

    #endregion

    #region 媒体控制

    private string HandleMediaControl(RequestMessage request, IWebSocketConnection socket, Action fallbackAction)
    {
        if (Program.SpwPluginSocket != null && Program.SpwPluginSocket.IsAvailable && Program.SpwPluginSocket != socket)
        {
            Console.WriteLine($"[Handler] 将控制指令 {request.Action} 路由转发给 SPW 插件");
            var controlMsg = JsonSerializer.Serialize(new { action = request.Action.ToLower() }, _jsonOptions);
            Program.SpwPluginSocket.Send(controlMsg);
            return CreateSuccessResponse(request.Id, request.Action, new { routedTo = "spw" });
        }

        fallbackAction();
        return CreateSuccessResponse(request.Id, request.Action, new { routedTo = "system" });
    }

    private string HandleSeekTo(RequestMessage request)
    {
        if (request.Payload == null || !request.Payload.TryGetValue("position", out var posObj))
        {
            return CreateErrorResponse(request.Id, "缺少 position 参数");
        }

        var position = ((JsonElement)posObj).GetInt64();
        if (Program.SpwPluginSocket != null && Program.SpwPluginSocket.IsAvailable)
        {
            Console.WriteLine($"[Handler] 将 seekTo ({position}ms) 路由转发给 SPW 插件");
            var controlMsg = JsonSerializer.Serialize(new { action = "seekto", position = position }, _jsonOptions);
            Program.SpwPluginSocket.Send(controlMsg);
            return CreateSuccessResponse(request.Id, "seekTo", new { routedTo = "spw", position });
        }

        return CreateErrorResponse(request.Id, "SPW 插件未连接，无法跳转");
    }

    private string HandleRegisterSpw(IWebSocketConnection socket)
    {
        Program.SpwPluginSocket = socket;
        Console.WriteLine("[Handler] SPW 插件已成功注册");
        return CreateSuccessResponse(null, "register_spw", new { status = "registered" });
    }

    private string HandleSpwStatus(RequestMessage request, IWebSocketConnection socket)
    {
        _lastSpwStatusData = request.Payload;

        // 广播当前 SPW 状态到其他所有客户端（如移动端）
        var msg = JsonSerializer.Serialize(new {
            action = "spw_status",
            data = request.Payload
        }, _jsonOptions);
        
        Program.Broadcast(msg, socket);

        return CreateSuccessResponse(request.Id, "spw_status", new { status = "broadcasted" });
    }

    private async Task<string> HandleGetMediaInfo(RequestMessage request)
    {
        if (Program.SpwPluginSocket != null && Program.SpwPluginSocket.IsAvailable)
        {
            if (_lastSpwStatusData != null)
            {
                var spwData = (Dictionary<string, object>)_lastSpwStatusData;
                var responseData = new Dictionary<string, object>(spwData)
                {
                    ["isSpwActive"] = true
                };
                return CreateSuccessResponse(request.Id, "getMediaInfo", responseData);
            }
            else
            {
                var responseData = new Dictionary<string, object>
                {
                    ["title"] = "暂无播放内容",
                    ["artist"] = "",
                    ["album"] = "",
                    ["isPlaying"] = false,
                    ["position"] = 0L,
                    ["lyric"] = "",
                    ["translation"] = "",
                    ["isSpwActive"] = true
                };
                return CreateSuccessResponse(request.Id, "getMediaInfo", responseData);
            }
        }

        var info = await _mediaInfoService.GetCurrentMediaInfoAsync();
        return CreateSuccessResponse(request.Id, "getMediaInfo", info);
    }

    #endregion

    #region 性能监控

    private string HandleGetPerformance(RequestMessage request)
    {
        var info = _performanceService.GetPerformanceInfo();
        return CreateSuccessResponse(request.Id, "getPerformance", info);
    }

    #endregion

    #region 屏幕截图

    private string HandleCaptureScreen(RequestMessage request)
    {
        var quality = 75;
        if (request.Payload?.TryGetValue("quality", out var qualityObj) == true)
        {
            // 正确解析 JsonElement
            quality = ((JsonElement)qualityObj).GetInt32();
        }

        var base64 = _screenCaptureService.CaptureScreenBase64(quality);
        return CreateSuccessResponse(request.Id, "captureScreen", new { image = base64 });
    }

    private string HandleCaptureScreenToDiskAndClipboard(RequestMessage request)
    {
        try
        {
            var path = _screenCaptureService.CaptureAndSave("byside-screenshot");
            return CreateSuccessResponse(request.Id, "captureScreenToDiskAndClipboard", new { path });
        }
        catch (Exception ex)
        {
            return CreateErrorResponse(request.Id, $"截图保存失败: {ex.Message}");
        }
    }

    #endregion

    #region 心跳

    private string HandlePing(RequestMessage request)
    {
        return CreateSuccessResponse(request.Id, "pong", new { timestamp = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() });
    }

    #endregion

    #region 响应构建

    private string CreateSuccessResponse(string? id, string action, object? data)
    {
        var response = new ResponseMessage
        {
            Id = id,
            Action = action,
            Success = true,
            Data = data
        };
        return JsonSerializer.Serialize(response, _jsonOptions);
    }

    private string CreateErrorResponse(string? id, string error)
    {
        var response = new ResponseMessage
        {
            Id = id,
            Action = "error",
            Success = false,
            Error = error
        };
        return JsonSerializer.Serialize(response, _jsonOptions);
    }

    #endregion
}
