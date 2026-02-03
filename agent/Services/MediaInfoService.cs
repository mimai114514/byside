using Windows.Media.Control;
using Windows.Storage.Streams;

namespace BysideAgent.Services;

/// <summary>
/// 媒体信息服务 - 获取当前播放的媒体信息
/// </summary>
public class MediaInfoService
{
    private GlobalSystemMediaTransportControlsSessionManager? _sessionManager;

    /// <summary>
    /// 初始化服务
    /// </summary>
    public async Task InitializeAsync()
    {
        try
        {
            _sessionManager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            Console.WriteLine("[MediaInfoService] 初始化成功");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[MediaInfoService] 初始化失败: {ex.Message}");
        }
    }

    /// <summary>
    /// 获取当前媒体信息
    /// </summary>
    public async Task<MediaInfoData?> GetCurrentMediaInfoAsync()
    {
        try
        {
            if (_sessionManager == null)
            {
                await InitializeAsync();
            }

            var session = _sessionManager?.GetCurrentSession();
            if (session == null)
            {
                return null;
            }

            var mediaProperties = await session.TryGetMediaPropertiesAsync();
            var playbackInfo = session.GetPlaybackInfo();

            string? thumbnailBase64 = null;
            if (mediaProperties.Thumbnail != null)
            {
                try
                {
                    using var stream = await mediaProperties.Thumbnail.OpenReadAsync();
                    var bytes = new byte[stream.Size];
                    using var reader = new DataReader(stream);
                    await reader.LoadAsync((uint)stream.Size);
                    reader.ReadBytes(bytes);
                    thumbnailBase64 = Convert.ToBase64String(bytes);
                }
                catch
                {
                    // 忽略缩略图读取失败
                }
            }

            return new MediaInfoData
            {
                Title = mediaProperties.Title ?? "",
                Artist = mediaProperties.Artist ?? "",
                Album = mediaProperties.AlbumTitle ?? "",
                ThumbnailBase64 = thumbnailBase64,
                IsPlaying = playbackInfo?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing
            };
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[MediaInfoService] 获取媒体信息失败: {ex.Message}");
            return null;
        }
    }
}

/// <summary>
/// 媒体信息数据类
/// </summary>
public class MediaInfoData
{
    public string Title { get; set; } = "";
    public string Artist { get; set; } = "";
    public string Album { get; set; } = "";
    public string? ThumbnailBase64 { get; set; }
    public bool IsPlaying { get; set; }
}
