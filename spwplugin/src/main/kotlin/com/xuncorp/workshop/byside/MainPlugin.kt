@file:Suppress("unused")

package com.xuncorp.workshop.byside

import com.xuncorp.spw.workshop.api.PluginContext
import com.xuncorp.spw.workshop.api.SpwPlugin
import com.xuncorp.spw.workshop.api.WorkshopApi
import org.java_websocket.client.WebSocketClient
import org.java_websocket.handshake.ServerHandshake
import java.net.URI
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class MainPlugin(pluginContext: PluginContext) : SpwPlugin(pluginContext) {
    
    companion object {
        private const val AGENT_WS_URL = "ws://127.0.0.1:19521"
        private val scheduler = Executors.newSingleThreadScheduledExecutor()
        
        @Volatile
        var client: BysideWebSocketClient? = null
        
        @Volatile
        private var isRunning = false

        fun startConnectLoop() {
            isRunning = true
            connect()
        }

        fun stopConnectLoop() {
            isRunning = false
            try {
                client?.close()
            } catch (e: Exception) {
                // ignore
            }
            client = null
        }

        fun connect() {
            if (!isRunning) return
            
            try {
                val newClient = BysideWebSocketClient(URI(AGENT_WS_URL))
                client = newClient
                newClient.connect()
            } catch (e: Exception) {
                println("[BySidePlugin] 连接初始化失败: ${e.message}，5秒后重试")
                scheduler.schedule({ connect() }, 5, TimeUnit.SECONDS)
            }
        }

        fun sendMessage(json: String) {
            val c = client
            if (c != null && c.isOpen) {
                try {
                    c.send(json)
                } catch (e: Exception) {
                    println("[BySidePlugin] 发送消息失败: ${e.message}")
                }
            }
        }
    }

    override fun start() {
        println("[BySidePlugin] 插件正在启动...")
        startConnectLoop()
    }

    override fun stop() {
        println("[BySidePlugin] 插件正在停止...")
        stopConnectLoop()
    }

    override fun delete() {
        println("[BySidePlugin] 插件正在被删除...")
    }

    override fun update() {
        println("[BySidePlugin] 插件正在更新...")
    }
}

class BysideWebSocketClient(serverUri: URI) : WebSocketClient(serverUri) {
    
    override fun onOpen(handshakedata: ServerHandshake?) {
        println("[BySidePlugin] 成功连接至 BySide Agent")
        sendRegisterMessage()
        try {
            PlaybackExtension.sendStatusUpdate()
        } catch (e: Exception) {
            println("[BySidePlugin] 初始化上报状态失败: ${e.message}")
        }
    }

    override fun onMessage(message: String?) {
        if (message == null) return
        try {
            val action = extractAction(message) ?: return
            println("[BySidePlugin] 收到来自 BySide Agent 的指令: $action")
            when (action) {
                "play" -> WorkshopApi.playback.play()
                "pause" -> WorkshopApi.playback.pause()
                "playpause" -> {
                    if (PlaybackExtension.isPlaying) {
                        WorkshopApi.playback.pause()
                    } else {
                        WorkshopApi.playback.play()
                    }
                }
                "nexttrack" -> WorkshopApi.playback.next()
                "previoustrack" -> WorkshopApi.playback.previous()
                "seekto" -> {
                    val position = extractPosition(message)
                    if (position != null) {
                        WorkshopApi.playback.seekTo(position)
                    }
                }
            }
        } catch (e: Exception) {
            println("[BySidePlugin] 处理 BySide 指令时出错: ${e.message}")
        }
    }

    override fun onClose(code: Int, reason: String?, remote: Boolean) {
        println("[BySidePlugin] 与 Agent 连接断开: code=$code, reason=$reason. 5秒后重试")
        MainPlugin.client = null
        Executors.newSingleThreadScheduledExecutor().schedule({
            MainPlugin.connect()
        }, 5, TimeUnit.SECONDS)
    }

    override fun onError(ex: Exception?) {
        println("[BySidePlugin] 连接发生错误: ${ex?.message}")
    }

    private fun sendRegisterMessage() {
        val registerJson = """{"action":"register_spw","payload":{}}"""
        try {
            send(registerJson)
        } catch (e: Exception) {
            println("[BySidePlugin] 发送注册消息失败: ${e.message}")
        }
    }

    private fun extractAction(message: String): String? {
        val actionRegex = """"action"\s*:\s*"([^"]+)"""".toRegex()
        return actionRegex.find(message)?.groupValues?.get(1)?.lowercase()
    }

    private fun extractPosition(message: String): Long? {
        val positionRegex = """"position"\s*:\s*(\d+)""".toRegex()
        return positionRegex.find(message)?.groupValues?.get(1)?.toLongOrNull()
    }
}
