using System.Text.Json.Serialization;

namespace BysideAgent.Models;

/// <summary>
/// WebSocket 消息基类
/// </summary>
public class BaseMessage
{
    /// <summary>
    /// 消息类型/动作名称
    /// </summary>
    [JsonPropertyName("action")]
    public string Action { get; set; } = string.Empty;

    /// <summary>
    /// 消息唯一标识符，用于请求-响应匹配
    /// </summary>
    [JsonPropertyName("id")]
    public string? Id { get; set; }
}

/// <summary>
/// 通用请求消息
/// </summary>
public class RequestMessage : BaseMessage
{
    /// <summary>
    /// 请求载荷
    /// </summary>
    [JsonPropertyName("payload")]
    public Dictionary<string, object>? Payload { get; set; }
}

/// <summary>
/// 通用响应消息
/// </summary>
public class ResponseMessage : BaseMessage
{
    /// <summary>
    /// 是否成功
    /// </summary>
    [JsonPropertyName("success")]
    public bool Success { get; set; }

    /// <summary>
    /// 响应数据
    /// </summary>
    [JsonPropertyName("data")]
    public object? Data { get; set; }

    /// <summary>
    /// 错误信息
    /// </summary>
    [JsonPropertyName("error")]
    public string? Error { get; set; }
}

/// <summary>
/// 音频会话信息
/// </summary>
public class AudioSessionInfo
{
    [JsonPropertyName("sessionId")]
    public string SessionId { get; set; } = string.Empty;

    [JsonPropertyName("processId")]
    public int ProcessId { get; set; }

    [JsonPropertyName("processName")]
    public string ProcessName { get; set; } = string.Empty;

    [JsonPropertyName("displayName")]
    public string DisplayName { get; set; } = string.Empty;

    [JsonPropertyName("volume")]
    public float Volume { get; set; }

    [JsonPropertyName("isMuted")]
    public bool IsMuted { get; set; }

    [JsonPropertyName("iconBase64")]
    public string? IconBase64 { get; set; }
}

/// <summary>
/// 系统性能信息
/// </summary>
public class PerformanceInfo
{
    [JsonPropertyName("cpuUsage")]
    public float CpuUsage { get; set; }

    [JsonPropertyName("memoryUsage")]
    public float MemoryUsage { get; set; }

    [JsonPropertyName("memoryUsedGB")]
    public float MemoryUsedGB { get; set; }

    [JsonPropertyName("memoryTotalGB")]
    public float MemoryTotalGB { get; set; }

    [JsonPropertyName("gpuUsage")]
    public float? GpuUsage { get; set; }

    [JsonPropertyName("gpuMemoryUsage")]
    public float? GpuMemoryUsage { get; set; }
}
