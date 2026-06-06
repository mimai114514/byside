@file:Suppress("unused")

package com.xuncorp.workshop.byside

import com.xuncorp.spw.workshop.api.PluginContext
import com.xuncorp.spw.workshop.api.SpwPlugin
import com.xuncorp.spw.workshop.api.WorkshopApi
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.io.PrintWriter
import java.net.Socket
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class MainPlugin(pluginContext: PluginContext) : SpwPlugin(pluginContext) {
    
    companion object {
        private const val AGENT_HOST = "127.0.0.1"
        private const val AGENT_TCP_PORT = 19522
        private val scheduler = Executors.newSingleThreadScheduledExecutor()
        
        @Volatile
        var client: BysideTcpClient? = null
        
        @Volatile
        private var isRunning = false

        fun startConnectLoop() {
            isRunning = true
            connect()
        }

        fun stopConnectLoop() {
            isRunning = false
            client?.close()
            client = null
        }

        fun connect() {
            if (!isRunning) return
            
            try {
                val newClient = BysideTcpClient(AGENT_HOST, AGENT_TCP_PORT)
                client = newClient
                newClient.start()
            } catch (e: Exception) {
                println("[BySidePlugin] 连接初始化异常: ${e.message}")
                scheduleReconnect()
            }
        }

        fun scheduleReconnect() {
            if (isRunning) {
                scheduler.schedule({ connect() }, 5, TimeUnit.SECONDS)
            }
        }

        fun sendMessage(json: String) {
            val c = client
            if (c != null && c.isConnected) {
                c.send(json)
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

class BysideTcpClient(private val host: String, private val port: Int) {
    private var socket: Socket? = null
    private var writer: PrintWriter? = null
    private var reader: BufferedReader? = null
    
    @Volatile
    var isConnected = false
        private set

    private val readThread = Thread {
        try {
            val inStream = socket?.getInputStream() ?: return@Thread
            reader = BufferedReader(InputStreamReader(inStream, "UTF-8"))
            
            while (isConnected) {
                val line = reader?.readLine() ?: break
                handleMessage(line)
            }
        } catch (e: Exception) {
            println("[BySidePlugin] TCP读取线程异常: ${e.message}")
        } finally {
            close()
        }
    }

    fun start() {
        Thread {
            try {
                socket = Socket(host, port)
                writer = PrintWriter(OutputStreamWriter(socket!!.getOutputStream(), "UTF-8"), true)
                isConnected = true
                println("[BySidePlugin] 成功通过 TCP 连接至 BySide Agent")
                
                // 启动读取线程
                readThread.start()
                
                // 立即注册并上报当前状态
                sendRegisterMessage()
                try {
                    PlaybackExtension.sendStatusUpdate()
                } catch (e: Exception) {
                    println("[BySidePlugin] 初始化状态同步失败: ${e.message}")
                }
            } catch (e: Exception) {
                println("[BySidePlugin] TCP连接建立失败: ${e.message}")
                close()
            }
        }.start()
    }

    fun send(json: String) {
        Thread {
            try {
                writer?.println(json)
            } catch (e: Exception) {
                println("[BySidePlugin] 发送消息失败: ${e.message}")
            }
        }.start()
    }

    fun close() {
        isConnected = false
        try {
            socket?.close()
        } catch (e: Exception) {}
        try {
            reader?.close()
        } catch (e: Exception) {}
        try {
            writer?.close()
        } catch (e: Exception) {}
        
        triggerReconnection()
    }

    private fun triggerReconnection() {
        synchronized(MainPlugin::class.java) {
            if (MainPlugin.client == this) {
                MainPlugin.client = null
                println("[BySidePlugin] 与 Agent TCP 连接已断开或连接失败，5秒后重试")
                MainPlugin.scheduleReconnect()
            }
        }
    }

    private fun sendRegisterMessage() {
        send("""{"action":"register_spw","payload":{}}""")
    }

    private fun handleMessage(message: String) {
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

    private fun extractAction(message: String): String? {
        val actionRegex = """"action"\s*:\s*"([^"]+)"""".toRegex()
        return actionRegex.find(message)?.groupValues?.get(1)?.lowercase()
    }

    private fun extractPosition(message: String): Long? {
        val positionRegex = """"position"\s*:\s*(\d+)""".toRegex()
        return positionRegex.find(message)?.groupValues?.get(1)?.toLongOrNull()
    }
}
