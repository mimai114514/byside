using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Threading;
using System.IO;

namespace BysideAgent.Services;

/// <summary>
/// 屏幕截图服务
/// </summary>
public class ScreenCaptureService
{
    [DllImport("user32.dll")]
    private static extern IntPtr GetDesktopWindow();

    [DllImport("user32.dll")]
    private static extern IntPtr GetWindowDC(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);

    [DllImport("gdi32.dll")]
    private static extern bool BitBlt(IntPtr hdcDest, int xDest, int yDest, int wDest, int hDest,
        IntPtr hdcSrc, int xSrc, int ySrc, int rop);

    private const int SRCCOPY = 0x00CC0020;

    /// <summary>
    /// 捕获主屏幕截图
    /// </summary>
    /// <param name="quality">JPEG 压缩质量 (0-100)</param>
    /// <returns>JPEG 格式的截图字节数组</returns>
    public byte[] CaptureScreen(int quality = 75)
    {
        var screenBounds = GetPrimaryScreenBounds();
        using var bitmap = CaptureRegion(screenBounds);
        return CompressToJpeg(bitmap, quality);
    }

    /// <summary>
    /// 捕获屏幕并返回 Base64 编码
    /// </summary>
    public string CaptureScreenBase64(int quality = 75)
    {
        var bytes = CaptureScreen(quality);
        return Convert.ToBase64String(bytes);
    }

    /// <summary>
    /// 捕获屏幕并保存到“图片”库中的指定文件夹，同时复制到剪贴板
    /// </summary>
    /// <param name="folderName">保存的文件夹名称</param>
    /// <returns>保存的文件路径</returns>
    public string CaptureAndSave(string folderName)
    {
        var screenBounds = GetPrimaryScreenBounds();
        using var bitmap = CaptureRegion(screenBounds);

        // 1. 保存到磁盘
        var picturesDir = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
        var saveDir = Path.Combine(picturesDir, folderName);
        if (!Directory.Exists(saveDir))
        {
            Directory.CreateDirectory(saveDir);
        }

        var filename = $"Screenshot_{DateTime.Now:yyyyMMdd_HHmmss}.png";
        var filePath = Path.Combine(saveDir, filename);
        bitmap.Save(filePath, ImageFormat.Png);

        // 2. 复制到剪贴板 (需要在 STA 线程中操作)
        var thread = new Thread(() =>
        {
            try
            {
                Clipboard.SetImage(bitmap);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ScreenCapture] 剪贴板错误: {ex.Message}");
            }
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        thread.Join();

        return filePath;
    }

    /// <summary>
    /// 获取主屏幕边界
    /// </summary>
    private Rectangle GetPrimaryScreenBounds()
    {
        // 使用 System.Windows.Forms 或直接调用 API
        // 这里简化处理，假设1920x1080
        return new Rectangle(0, 0,
            GetSystemMetrics(SM_CXSCREEN),
            GetSystemMetrics(SM_CYSCREEN));
    }

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int nIndex);

    private const int SM_CXSCREEN = 0;
    private const int SM_CYSCREEN = 1;

    /// <summary>
    /// 捕获指定区域
    /// </summary>
    private Bitmap CaptureRegion(Rectangle region)
    {
        var bitmap = new Bitmap(region.Width, region.Height, PixelFormat.Format24bppRgb);

        using (var graphics = Graphics.FromImage(bitmap))
        {
            var hdcDest = graphics.GetHdc();
            var hdcSrc = GetWindowDC(GetDesktopWindow());

            BitBlt(hdcDest, 0, 0, region.Width, region.Height,
                hdcSrc, region.X, region.Y, SRCCOPY);

            ReleaseDC(GetDesktopWindow(), hdcSrc);
            graphics.ReleaseHdc(hdcDest);
        }

        return bitmap;
    }

    /// <summary>
    /// 压缩为 JPEG 格式
    /// </summary>
    private byte[] CompressToJpeg(Bitmap bitmap, int quality)
    {
        var encoder = GetEncoder(ImageFormat.Jpeg);
        var encoderParams = new EncoderParameters(1);
        encoderParams.Param[0] = new EncoderParameter(Encoder.Quality, (long)quality);

        using var ms = new MemoryStream();
        bitmap.Save(ms, encoder, encoderParams);
        return ms.ToArray();
    }

    private ImageCodecInfo GetEncoder(ImageFormat format)
    {
        var codecs = ImageCodecInfo.GetImageDecoders();
        foreach (var codec in codecs)
        {
            if (codec.FormatID == format.Guid)
            {
                return codec;
            }
        }
        return codecs[0]; // fallback
    }
}
