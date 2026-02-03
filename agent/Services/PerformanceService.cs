using System.Diagnostics;
using System.Runtime.InteropServices;
using BysideAgent.Models;

namespace BysideAgent.Services;

/// <summary>
/// 性能监控服务 - 获取系统资源使用情况
/// </summary>
public class PerformanceService : IDisposable
{
    private readonly PerformanceCounter _cpuCounter;
    private readonly PerformanceCounter _ramCounter;
    private float _lastCpuValue = 0f;
    
    // GPU 相关
    private List<PerformanceCounter>? _gpuCounters;
    private bool _gpuInitialized = false;

    [StructLayout(LayoutKind.Sequential)]
    private struct MEMORYSTATUSEX
    {
        public uint dwLength;
        public uint dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX lpBuffer);

    public PerformanceService()
    {
        // 初始化 CPU 计数器
        _cpuCounter = new PerformanceCounter("Processor", "% Processor Time", "_Total");
        _ramCounter = new PerformanceCounter("Memory", "Available MBytes");

        // 首次调用以初始化计数器
        _cpuCounter.NextValue();
        
        // 延迟初始化 GPU 计数器
        Task.Run(InitializeGpuCounters);
    }

    /// <summary>
    /// 初始化 GPU 性能计数器（Windows 10 1709+）
    /// </summary>
    private void InitializeGpuCounters()
    {
        try
        {
            var category = new PerformanceCounterCategory("GPU Engine");
            var instanceNames = category.GetInstanceNames();
            
            // 过滤出 3D 引擎实例
            var threeDInstances = instanceNames.Where(i => i.Contains("engtype_3D")).ToList();

            if (threeDInstances.Count > 50)
            {
                Console.WriteLine($"[PerformanceService] 警告: 检测到大量的 GPU 3D 引擎实例 ({threeDInstances.Count})，这可能会增加内存占用");
            }

            _gpuCounters = new List<PerformanceCounter>();
            
            foreach (var instance in threeDInstances)
            {
                try
                {
                    var counter = new PerformanceCounter("GPU Engine", "Utilization Percentage", instance);
                    counter.NextValue(); // 初始化
                    _gpuCounters.Add(counter);
                }
                catch { }
            }
            
            _gpuInitialized = true;
            Console.WriteLine($"[PerformanceService] GPU 计数器初始化完成，监控 {_gpuCounters.Count} 个 3D 引擎");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[PerformanceService] GPU 计数器初始化失败: {ex.Message}");
            _gpuInitialized = true;
            _gpuCounters = null;
        }
    }

    /// <summary>
    /// 获取 GPU 使用率
    /// </summary>
    private float? GetGpuUsage()
    {
        if (!_gpuInitialized || _gpuCounters == null || _gpuCounters.Count == 0)
        {
            return null;
        }

        try
        {
            // 获取所有 3D 引擎的使用率总和（通常代表 GPU 整体负载）
            float totalUsage = 0f;
            foreach (var counter in _gpuCounters)
            {
                try
                {
                    totalUsage += counter.NextValue();
                }
                catch { }
            }
            
            // 限制在 0-100 范围内
            return Math.Min(totalUsage, 100f);
        }
        catch
        {
            return null;
        }
    }

    /// <summary>
    /// 获取系统性能信息
    /// </summary>
    public PerformanceInfo GetPerformanceInfo()
    {
        // 获取 CPU 使用率
        try
        {
            _lastCpuValue = _cpuCounter.NextValue();
        }
        catch { }

        // 获取内存信息
        var memStatus = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<MEMORYSTATUSEX>() };
        GlobalMemoryStatusEx(ref memStatus);

        var totalMemoryGB = memStatus.ullTotalPhys / (1024.0 * 1024.0 * 1024.0);
        var availableMemoryGB = memStatus.ullAvailPhys / (1024.0 * 1024.0 * 1024.0);
        var usedMemoryGB = totalMemoryGB - availableMemoryGB;

        // 获取 GPU 使用率
        var gpuUsage = GetGpuUsage();

        return new PerformanceInfo
        {
            CpuUsage = _lastCpuValue,
            MemoryUsage = (float)(usedMemoryGB / totalMemoryGB * 100),
            MemoryUsedGB = (float)usedMemoryGB,
            MemoryTotalGB = (float)totalMemoryGB,
            GpuUsage = gpuUsage,
            GpuMemoryUsage = null // GPU 显存需要其他方式获取
        };
    }

    public void Dispose()
    {
        _cpuCounter.Dispose();
        _ramCounter.Dispose();
        
        if (_gpuCounters != null)
        {
            foreach (var counter in _gpuCounters)
            {
                counter.Dispose();
            }
        }
    }
}
