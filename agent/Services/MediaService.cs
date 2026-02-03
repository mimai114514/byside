using System.Runtime.InteropServices;

namespace BysideAgent.Services;

/// <summary>
/// 媒体服务 - 模拟媒体控制键
/// </summary>
public class MediaService
{
    // 虚拟按键代码
    private const int VK_MEDIA_NEXT_TRACK = 0xB0;
    private const int VK_MEDIA_PREV_TRACK = 0xB1;
    private const int VK_MEDIA_STOP = 0xB2;
    private const int VK_MEDIA_PLAY_PAUSE = 0xB3;
    private const int VK_VOLUME_MUTE = 0xAD;
    private const int VK_VOLUME_DOWN = 0xAE;
    private const int VK_VOLUME_UP = 0xAF;

    private const int KEYEVENTF_EXTENDEDKEY = 0x0001;
    private const int KEYEVENTF_KEYUP = 0x0002;

    [DllImport("user32.dll")]
    private static extern void keybd_event(byte bVk, byte bScan, int dwFlags, int dwExtraInfo);

    /// <summary>
    /// 播放/暂停
    /// </summary>
    public void PlayPause()
    {
        SendMediaKey(VK_MEDIA_PLAY_PAUSE);
        Console.WriteLine("[MediaService] 播放/暂停");
    }

    /// <summary>
    /// 下一曲
    /// </summary>
    public void NextTrack()
    {
        SendMediaKey(VK_MEDIA_NEXT_TRACK);
        Console.WriteLine("[MediaService] 下一曲");
    }

    /// <summary>
    /// 上一曲
    /// </summary>
    public void PreviousTrack()
    {
        SendMediaKey(VK_MEDIA_PREV_TRACK);
        Console.WriteLine("[MediaService] 上一曲");
    }

    /// <summary>
    /// 停止播放
    /// </summary>
    public void Stop()
    {
        SendMediaKey(VK_MEDIA_STOP);
        Console.WriteLine("[MediaService] 停止");
    }

    /// <summary>
    /// 系统音量增加
    /// </summary>
    public void VolumeUp()
    {
        SendMediaKey(VK_VOLUME_UP);
        Console.WriteLine("[MediaService] 音量+");
    }

    /// <summary>
    /// 系统音量减少
    /// </summary>
    public void VolumeDown()
    {
        SendMediaKey(VK_VOLUME_DOWN);
        Console.WriteLine("[MediaService] 音量-");
    }

    /// <summary>
    /// 系统静音切换
    /// </summary>
    public void VolumeMute()
    {
        SendMediaKey(VK_VOLUME_MUTE);
        Console.WriteLine("[MediaService] 静音切换");
    }

    /// <summary>
    /// 发送媒体按键
    /// </summary>
    private void SendMediaKey(int keyCode)
    {
        keybd_event((byte)keyCode, 0, KEYEVENTF_EXTENDEDKEY, 0);
        keybd_event((byte)keyCode, 0, KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP, 0);
    }
}
