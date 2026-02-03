using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;

namespace BysideAgent.Services;

/// <summary>
/// 局域网发现服务 - 允许手机端发现电脑
/// </summary>
public class DiscoveryService : IDisposable
{
    private readonly UdpClient _udpClient;
    private readonly int _broadcastPort;
    private readonly int _wsPort;
    private readonly string _deviceName;
    private CancellationTokenSource? _cts;
    private Task? _listenTask;

    public DiscoveryService(int broadcastPort = 19520, int wsPort = 19521, string? deviceName = null)
    {
        _broadcastPort = broadcastPort;
        _wsPort = wsPort;
        _deviceName = deviceName ?? Environment.MachineName;

        _udpClient = new UdpClient(_broadcastPort);
        _udpClient.EnableBroadcast = true;
    }

    /// <summary>
    /// 开始监听发现请求
    /// </summary>
    public void Start()
    {
        _cts = new CancellationTokenSource();
        _listenTask = Task.Run(ListenLoop, _cts.Token);
        Console.WriteLine($"[DiscoveryService] 已启动，监听端口: {_broadcastPort}");
    }

    /// <summary>
    /// 监听循环
    /// </summary>
    private async Task ListenLoop()
    {
        while (!_cts!.Token.IsCancellationRequested)
        {
            try
            {
                var result = await _udpClient.ReceiveAsync(_cts.Token);
                var message = Encoding.UTF8.GetString(result.Buffer);

                // 检查是否是发现请求
                if (message == "BYSIDE_DISCOVER")
                {
                    Console.WriteLine($"[DiscoveryService] 收到发现请求来自: {result.RemoteEndPoint}");
                    await SendDiscoveryResponse(result.RemoteEndPoint);
                }
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[DiscoveryService] 错误: {ex.Message}");
            }
        }
    }

    /// <summary>
    /// 发送发现响应
    /// </summary>
    private async Task SendDiscoveryResponse(IPEndPoint remoteEndPoint)
    {
        var response = new
        {
            type = "BYSIDE_RESPONSE",
            name = _deviceName,
            wsPort = _wsPort,
            ip = GetLocalIPAddress()
        };

        var json = JsonSerializer.Serialize(response);
        var bytes = Encoding.UTF8.GetBytes(json);

        await _udpClient.SendAsync(bytes, bytes.Length, remoteEndPoint);
        Console.WriteLine($"[DiscoveryService] 已响应: {json}");
    }

    /// <summary>
    /// 获取本机局域网 IP 地址（优先物理网卡）
    /// </summary>
    private string GetLocalIPAddress()
    {
        try
        {
            // 遍历所有网络接口，优先选择物理网卡
            var networkInterfaces = System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces();
            
            foreach (var nic in networkInterfaces)
            {
                // 跳过非活动、回环、虚拟网卡
                if (nic.OperationalStatus != System.Net.NetworkInformation.OperationalStatus.Up)
                    continue;
                if (nic.NetworkInterfaceType == System.Net.NetworkInformation.NetworkInterfaceType.Loopback)
                    continue;
                
                // 过滤虚拟网卡（VMware, VirtualBox, Hyper-V 等）
                var description = nic.Description.ToLower();
                if (description.Contains("virtual") || 
                    description.Contains("vmware") || 
                    description.Contains("vbox") ||
                    description.Contains("hyper-v") ||
                    description.Contains("vpn") ||
                    description.Contains("tunnel"))
                    continue;
                
                // 只选择以太网或 Wi-Fi
                if (nic.NetworkInterfaceType != System.Net.NetworkInformation.NetworkInterfaceType.Ethernet &&
                    nic.NetworkInterfaceType != System.Net.NetworkInformation.NetworkInterfaceType.Wireless80211)
                    continue;

                var ipProps = nic.GetIPProperties();
                foreach (var addr in ipProps.UnicastAddresses)
                {
                    // 只选择 IPv4 地址
                    if (addr.Address.AddressFamily == AddressFamily.InterNetwork)
                    {
                        var ip = addr.Address.ToString();
                        // 排除 APIPA 地址 (169.254.x.x)
                        if (!ip.StartsWith("169.254."))
                        {
                            Console.WriteLine($"[DiscoveryService] 检测到物理网卡 IP: {ip} ({nic.Name})");
                            return ip;
                        }
                    }
                }
            }
            
            // 备用方案：使用 Socket 连接方式获取
            using var socket = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, 0);
            socket.Connect("8.8.8.8", 65530);
            var endPoint = socket.LocalEndPoint as IPEndPoint;
            return endPoint?.Address.ToString() ?? "127.0.0.1";
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[DiscoveryService] 获取 IP 失败: {ex.Message}");
            return "127.0.0.1";
        }
    }

    /// <summary>
    /// 停止服务
    /// </summary>
    public void Stop()
    {
        _cts?.Cancel();
        Console.WriteLine("[DiscoveryService] 已停止");
    }

    public void Dispose()
    {
        Stop();
        _udpClient.Dispose();
    }
}
