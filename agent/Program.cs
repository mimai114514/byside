using Fleck;
using BysideAgent.Services;
using BysideAgent.Handlers;

namespace BysideAgent;

/// <summary>
/// Byside Agent - Windows 端主程序
/// 提供局域网内的音频控制、媒体控制、性能监控和屏幕截图服务
/// </summary>
class Program
{
    private static readonly int WsPort = 19521;
    private static readonly int DiscoveryPort = 19520;
    private static readonly int TcpSpwPort = 19522;

    private static AudioService? _audioService;
    private static MediaService? _mediaService;
    private static MediaInfoService? _mediaInfoService;
    private static PerformanceService? _performanceService;
    private static ScreenCaptureService? _screenCaptureService;
    private static DiscoveryService? _discoveryService;
    private static MessageHandler? _messageHandler;

    static async Task Main(string[] args)
    {
        Console.WriteLine("========================================");
        Console.WriteLine("       Byside Agent for Windows");
        Console.WriteLine("========================================");
        Console.WriteLine();

        // 初始化服务
        await InitializeServicesAsync();

        // 启动 WebSocket 服务器
        var server = StartWebSocketServer();

        // 启动 TCP 插件同步服务
        StartTcpServer();

        // 启动发现服务
        _discoveryService = new DiscoveryService(DiscoveryPort, WsPort);
        _discoveryService.Start();

        Console.WriteLine();
        Console.WriteLine($"[Main] WebSocket 服务已启动: ws://0.0.0.0:{WsPort}");
        Console.WriteLine($"[Main] TCP 插件同步服务已启动: 端口 {TcpSpwPort}");
        Console.WriteLine($"[Main] UDP 发现服务已启动: 端口 {DiscoveryPort}");
        Console.WriteLine();
        Console.WriteLine("按 Ctrl+C 退出...");
        Console.WriteLine();

        // 等待退出信号
        var cts = new CancellationTokenSource();
        Console.CancelKeyPress += (s, e) =>
        {
            e.Cancel = true;
            cts.Cancel();
        };

        try
        {
            await Task.Delay(Timeout.Infinite, cts.Token);
        }
        catch (OperationCanceledException)
        {
            // 正常退出
        }

        // 清理资源
        Cleanup();
        Console.WriteLine("[Main] 程序已退出");
    }

    /// <summary>
    /// 初始化所有服务
    /// </summary>
    private static async Task InitializeServicesAsync()
    {
        Console.WriteLine("[Main] 正在初始化服务...");

        _audioService = new AudioService();
        Console.WriteLine("  ✓ 音频服务");

        _mediaService = new MediaService();
        Console.WriteLine("  ✓ 媒体服务");

        _mediaInfoService = new MediaInfoService();
        await _mediaInfoService.InitializeAsync();
        Console.WriteLine("  ✓ 媒体信息服务");

        _performanceService = new PerformanceService();
        Console.WriteLine("  ✓ 性能监控服务");

        _screenCaptureService = new ScreenCaptureService();
        Console.WriteLine("  ✓ 屏幕截图服务");

        _messageHandler = new MessageHandler(
            _audioService,
            _mediaService,
            _mediaInfoService,
            _performanceService,
            _screenCaptureService);
        Console.WriteLine("  ✓ 消息处理器");
    }

    public static readonly List<IWebSocketConnection> ActiveConnections = new();
    private static System.Net.Sockets.TcpClient? _spwTcpClient;

    public static bool IsSpwActive => _spwTcpClient != null && _spwTcpClient.Connected;

    public static void SendControlToSpw(string controlJson)
    {
        if (IsSpwActive)
        {
            try
            {
                var stream = _spwTcpClient!.GetStream();
                var writer = new System.IO.StreamWriter(stream, System.Text.Encoding.UTF8) { AutoFlush = true };
                writer.WriteLine(controlJson);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[TCP] 向 SPW 发送指令失败: {ex.Message}");
                DisconnectSpw();
            }
        }
    }

    public static void Broadcast(string message, IWebSocketConnection? exclude = null)
    {
        lock (ActiveConnections)
        {
            foreach (var conn in ActiveConnections)
            {
                if (conn != exclude && conn.IsAvailable)
                {
                    try
                    {
                        conn.Send(message);
                    }
                    catch (Exception ex)
                    {
                        Console.WriteLine($"[WebSocket] 广播消息失败: {ex.Message}");
                    }
                }
            }
        }
    }

    private static void StartTcpServer()
    {
        var listener = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Any, TcpSpwPort);
        listener.Start();

        Task.Run(async () =>
        {
            while (true)
            {
                try
                {
                    var client = await listener.AcceptTcpClientAsync();
                    Console.WriteLine($"[TCP] SPW 插件已连接: {client.Client.RemoteEndPoint}");

                    lock (ActiveConnections)
                    {
                        DisconnectSpw();
                        _spwTcpClient = client;
                    }

                    _ = HandleSpwTcpConnectionAsync(client);
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"[TCP] 接受连接失败: {ex.Message}");
                }
            }
        });
    }

    private static void DisconnectSpw()
    {
        if (_spwTcpClient != null)
        {
            try { _spwTcpClient.Close(); } catch {}
            _spwTcpClient = null;
            Console.WriteLine("[TCP] SPW 插件连接已断开");
        }
    }

    private static async Task HandleSpwTcpConnectionAsync(System.Net.Sockets.TcpClient client)
    {
        try
        {
            using var stream = client.GetStream();
            using var reader = new System.IO.StreamReader(stream, System.Text.Encoding.UTF8);

            while (client.Connected)
            {
                var line = await reader.ReadLineAsync();
                if (line == null) break;

                await ProcessSpwMessageAsync(line);
            }
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[TCP] 处理 SPW 连接异常: {ex.Message}");
        }
        finally
        {
            lock (ActiveConnections)
            {
                if (_spwTcpClient == client)
                {
                    DisconnectSpw();
                }
            }
        }
    }

    private static Task ProcessSpwMessageAsync(string message)
    {
        try
        {
            using var doc = System.Text.Json.JsonDocument.Parse(message);
            var root = doc.RootElement;
            if (!root.TryGetProperty("action", out var actionProp)) return Task.CompletedTask;
            var action = actionProp.GetString();

            if (action == "register_spw")
            {
                Console.WriteLine("[TCP] 收到 SPW 插件注册请求");
            }
            else if (action == "spw_status" && root.TryGetProperty("payload", out var payloadProp))
            {
                var payloadJson = payloadProp.GetRawText();
                var payload = System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, object>>(payloadJson);
                
                if (payload != null)
                {
                    MessageHandler.LastSpwStatusData = payload;

                    var msg = System.Text.Json.JsonSerializer.Serialize(new {
                        action = "spw_status",
                        data = payload
                    });
                    
                    Broadcast(msg);
                }
            }
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[TCP] 处理 SPW 消息时出错: {ex.Message}");
        }
        return Task.CompletedTask;
    }

    /// <summary>
    /// 启动 WebSocket 服务器
    /// </summary>
    private static WebSocketServer StartWebSocketServer()
    {
        var server = new WebSocketServer($"ws://0.0.0.0:{WsPort}");

        FleckLog.Level = LogLevel.Warn;

        server.Start(socket =>
        {
            socket.OnOpen = () =>
            {
                Console.WriteLine($"[WebSocket] 客户端已连接: {socket.ConnectionInfo.ClientIpAddress}");
                lock (ActiveConnections)
                {
                    ActiveConnections.Add(socket);
                }
            };

            socket.OnClose = () =>
            {
                Console.WriteLine($"[WebSocket] 客户端已断开: {socket.ConnectionInfo.ClientIpAddress}");
                lock (ActiveConnections)
                {
                    ActiveConnections.Remove(socket);
                }
            };

            socket.OnMessage = async message =>
            {
                try
                {
                    var response = await _messageHandler!.HandleMessage(message, socket);
                    if (!string.IsNullOrEmpty(response))
                    {
                        await socket.Send(response);
                    }
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"[WebSocket] 处理消息时出错: {ex.Message}");
                }
            };

            socket.OnError = ex =>
            {
                Console.WriteLine($"[WebSocket] 错误: {ex.Message}");
            };
        });

        return server;
    }

    /// <summary>
    /// 清理资源
    /// </summary>
    private static void Cleanup()
    {
        Console.WriteLine("[Main] 正在清理资源...");
        DisconnectSpw();
        _discoveryService?.Dispose();
        _audioService?.Dispose();
        _performanceService?.Dispose();
    }
}
