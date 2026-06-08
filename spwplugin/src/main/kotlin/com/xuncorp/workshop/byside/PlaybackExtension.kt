package com.xuncorp.workshop.byside

import com.xuncorp.spw.workshop.api.PlaybackExtensionPoint
import org.pf4j.Extension

@Extension
class PlaybackExtension : PlaybackExtensionPoint {
    
    companion object {
        @Volatile
        var isPlaying: Boolean = false
        
        @Volatile
        var currentMediaItem: PlaybackExtensionPoint.MediaItem? = null
        
        @Volatile
        var currentPosition: Long = 0L

        @Volatile
        var currentLyricLine: PlaybackExtensionPoint.LyricsLine? = null

        fun sendStatusUpdate() {
            val media = currentMediaItem
            val lyric = currentLyricLine
            
            val title = escapeJson(media?.title ?: "")
            val artist = escapeJson(media?.artist ?: "")
            val album = escapeJson(media?.album ?: "")
            val path = escapeJson(media?.path ?: "")
            val lyricText = escapeJson(lyric?.pureMainText ?: "")
            val transText = escapeJson(lyric?.pureSubText ?: "")

            val statusJson = """
                {
                    "action": "spw_status",
                    "payload": {
                        "title": "$title",
                        "artist": "$artist",
                        "album": "$album",
                        "path": "$path",
                        "isPlaying": $isPlaying,
                        "position": $currentPosition,
                        "lyric": "$lyricText",
                        "translation": "$transText"
                    }
                }
            """.trimIndent().replace("\n", "").replace("\r", "")

            MainPlugin.sendMessage(statusJson)
        }

        private fun escapeJson(str: String): String {
            return str.replace("\\", "\\\\")
                      .replace("\"", "\\\"")
                      .replace("\n", "\\n")
                      .replace("\r", "\\r")
                      .replace("\t", "\\t")
        }
    }

    override fun onStateChanged(state: PlaybackExtensionPoint.State) {
        // 当状态改变时触发上报，保持连接更新
        sendStatusUpdate()
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) {
        PlaybackExtension.isPlaying = isPlaying
        sendStatusUpdate()
    }

    override fun onSeekTo(position: Long) {
        PlaybackExtension.currentPosition = position
        sendStatusUpdate()
    }

    override fun onBeforeLoadLyrics(mediaItem: PlaybackExtensionPoint.MediaItem): String? {
        PlaybackExtension.currentMediaItem = mediaItem
        PlaybackExtension.currentLyricLine = null
        PlaybackExtension.currentPosition = 0L
        sendStatusUpdate()
        return null
    }

    override fun onAfterLoadLyrics(mediaItem: PlaybackExtensionPoint.MediaItem): String? {
        PlaybackExtension.currentMediaItem = mediaItem
        sendStatusUpdate()
        return null
    }


    override fun onLyricsLineUpdated(lyricsLine: PlaybackExtensionPoint.LyricsLine?) {
        PlaybackExtension.currentLyricLine = lyricsLine
        sendStatusUpdate()
    }

    override fun onPositionUpdated(position: Long) {
        PlaybackExtension.currentPosition = position
        sendStatusUpdate()
    }
}
