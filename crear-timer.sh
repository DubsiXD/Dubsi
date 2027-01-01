
#!/usr/bin/env bash
set -e

echo "Creando proyecto Timer..."

mkdir -p app/src/main/java/com/timer/privateplayer
mkdir -p app/src/main/res/values

cat > settings.gradle.kts <<'EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "Timer"
include(":app")
EOF

cat > build.gradle.kts <<'EOF'
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "2.0.21" apply false
}
EOF

cat > app/build.gradle.kts <<'EOF'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.timer.privateplayer"
    compileSdk = 35

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    defaultConfig {
        applicationId = "com.timer.privateplayer"
        minSdk = 23
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"
    }
}

dependencies {
    implementation("androidx.activity:activity-ktx:1.10.0")
    implementation("androidx.media3:media3-exoplayer:1.5.1")
    implementation("androidx.media3:media3-ui:1.5.1")
}
EOF

cat > app/src/main/res/values/styles.xml <<'EOF'
<resources>
    <style name="AppTheme" parent="@android:style/Theme.Material.NoActionBar">
        <item name="android:fontFamily">sans</item>
        <item name="android:colorAccent">#A855F7</item>
        <item name="android:statusBarColor">#09090D</item>
        <item name="android:navigationBarColor">#09090D</item>
        <item name="android:windowLightStatusBar">false</item>
        <item name="android:windowBackground">#09090D</item>
    </style>
</resources>
EOF

cat > app/src/main/AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <application
        android:allowBackup="false"
        android:label="Timer"
        android:theme="@style/AppTheme"
        android:usesCleartextTraffic="false">
        <activity
            android:name=".MainActivity"
            android:configChanges="orientation|screenSize|keyboardHidden"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF

cat > app/src/main/java/com/timer/privateplayer/MainActivity.kt <<'EOF'
package com.timer.privateplayer

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.view.Gravity
import android.widget.*
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import java.io.File

class MainActivity : ComponentActivity() {

    private lateinit var root: LinearLayout
    private lateinit var player: ExoPlayer
    private lateinit var playerView: PlayerView

    private val videos = mutableListOf<File>()
    private var current = -1
    private var shuffle = false
    private var speed = 1f

    private val picker = registerForActivityResult(
        ActivityResultContracts.OpenMultipleDocuments()
    ) { uris ->
        uris?.forEach { importVideo(it) }
        showLibrary()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        player = ExoPlayer.Builder(this).build()

        player.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_ENDED) playNext()
            }
        })

        loadVideos()
        showLibrary()
    }

    private fun loadVideos() {
        videos.clear()
        val dir = File(filesDir, "videos")
        dir.mkdirs()

        dir.listFiles()?.filter {
            it.isFile && it.extension.lowercase() in
                listOf("mp4", "mkv", "webm", "mov", "avi", "m4v")
        }?.sortedBy { it.name.lowercase() }?.let {
            videos.addAll(it)
        }
    }

    private fun importVideo(uri: Uri) {
        try {
            val name = getFileName(uri)
                ?: "video_${System.currentTimeMillis()}.mp4"

            val safeName = name.replace(
                Regex("[^a-zA-Z0-9._-]"), "_"
            )

            val destination = File(
                File(filesDir, "videos"), safeName
            )

            destination.parentFile?.mkdirs()

            contentResolver.openInputStream(uri)?.use { input ->
                destination.outputStream().use { output ->
                    input.copyTo(output)
                }
            }
        } catch (e: Exception) {
            toast("No se pudo importar el vídeo")
        }
    }

    private fun getFileName(uri: Uri): String? {
        var result: String? = null

        contentResolver.query(
            uri, null, null, null, null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(
                    android.provider.OpenableColumns.DISPLAY_NAME
                )
                if (index >= 0) result = cursor.getString(index)
            }
        }

        return result
    }

    private fun baseScreen(title: String) {
        root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(18, 18, 18, 18)
            setBackgroundColor(0xFF09090D.toInt())
        }

        val heading = TextView(this).apply {
            text = title
            textSize = 27f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 8, 0, 18)
        }

        root.addView(heading)
        setContentView(root)
    }

    private fun makeButton(
        label: String,
        action: () -> Unit
    ): Button {
        return Button(this).apply {
            text = label
            setTextColor(0xFFFFFFFF.toInt())
            setBackgroundColor(0xFF7137B8.toInt())
            setOnClickListener { action() }
        }
    }

    private fun showLibrary() {
        loadVideos()
        baseScreen("TIMER")

        root.addView(makeButton("+  Importar vídeos") {
            picker.launch(arrayOf("video/*"))
        })

        root.addView(makeButton("↓  Descargar desde enlace") {
            showDownloadDialog()
        })

        val switch = Switch(this).apply {
            text = "Reproducción aleatoria"
            setTextColor(0xFFFFFFFF.toInt())
            isChecked = shuffle
            setOnCheckedChangeListener { _, checked ->
                shuffle = checked
            }
            setPadding(0, 12, 0, 12)
        }

        root.addView(switch)

        val scroll = ScrollView(this)
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }

        if (videos.isEmpty()) {
            list.addView(TextView(this).apply {
                text = "Tu biblioteca está vacía.\nImporta tus primeros vídeos."
                setTextColor(0xFFAAAAAA.toInt())
                textSize = 16f
                setPadding(8, 30, 8, 20)
            })
        }

        videos.forEachIndexed { index, file ->
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, 5, 0, 5)
            }

            val play = Button(this).apply {
                text = file.nameWithoutExtension
                setTextColor(0xFFFFFFFF.toInt())
                setBackgroundColor(0xFF24202B.toInt())
                gravity = Gravity.START or Gravity.CENTER_VERTICAL
                maxLines = 2
                setOnClickListener { playVideo(index) }
            }

            row.addView(
                play,
                LinearLayout.LayoutParams(0, -2, 1f)
            )

            row.addView(makeButton("×") {
                file.delete()
                showLibrary()
            })

            list.addView(row)
        }

        scroll.addView(list)

        root.addView(
            scroll,
            LinearLayout.LayoutParams(-1, 0, 1f)
        )
    }

    private fun playVideo(index: Int) {
        if (index !in videos.indices) return

        current = index
        baseScreen(videos[index].nameWithoutExtension)

        playerView = PlayerView(this).apply {
            player = this@MainActivity.player
            useController = true
        }

        root.addView(
            playerView,
            LinearLayout.LayoutParams(-1, 0, 1f)
        )

        player.setMediaItem(
            MediaItem.fromUri(Uri.fromFile(videos[index]))
        )

        player.prepare()
        player.play()

        val controls = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }

        controls.addView(makeButton("−10s") {
            player.seekTo(
                (player.currentPosition - 10000).coerceAtLeast(0)
            )
        })

        controls.addView(makeButton("+10s") {
            player.seekTo(player.currentPosition + 10000)
        })

        controls.addView(makeButton("Velocidad") {
            showSpeedDialog()
        })

        root.addView(controls)

        root.addView(makeButton("Volver a biblioteca") {
            player.pause()
            showLibrary()
        })
    }

    private fun showSpeedDialog() {
        val options = arrayOf(
            "0.25x", "0.5x", "0.75x", "1x",
            "1.25x", "1.5x", "2x", "3x", "4x"
        )

        AlertDialog.Builder(this)
            .setTitle("Velocidad de reproducción")
            .setItems(options) { _, which ->
                speed = options[which]
                    .replace("x", "")
                    .toFloat()

                player.setPlaybackSpeed(speed)
            }
            .show()
    }

    private fun playNext() {
        if (videos.isEmpty()) return

        val next = if (shuffle && videos.size > 1) {
            (videos.indices - current).random()
        } else {
            (current + 1) % videos.size
        }

        playVideo(next)
    }

    private fun showDownloadDialog() {
        val field = EditText(this).apply {
            hint = "Pega el enlace directo del vídeo"
            setTextColor(0xFFFFFFFF.toInt())
        }

        AlertDialog.Builder(this)
            .setTitle("Descargar vídeo")
            .setMessage(
                "Admite enlaces directos de archivos de vídeo. " +
                "Los enlaces de publicaciones de X pueden necesitar " +
                "un extractor compatible y no están garantizados."
            )
            .setView(field)
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Descargar") { _, _ ->
                val link = field.text.toString().trim()

                if (
                    link.startsWith("https://") ||
                    link.startsWith("http://")
                ) {
                    try {
                        val request = DownloadManager.Request(
                            Uri.parse(link)
                        )
                            .setTitle("Descargando vídeo")
                            .setDescription("Timer")
                            .setNotificationVisibility(
                                DownloadManager.Request
                                    .VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                            )
                            .setDestinationInExternalFilesDir(
                                this,
                                Environment.DIRECTORY_DOWNLOADS,
                                "timer_${System.currentTimeMillis()}.mp4"
                            )

                        val manager = getSystemService(
                            Context.DOWNLOAD_SERVICE
                        ) as DownloadManager

                        manager.enqueue(request)

                        toast(
                            "Descarga iniciada. Cuando termine, " +
                            "importa el archivo desde el teléfono."
                        )
                    } catch (e: Exception) {
                        toast("No se pudo iniciar la descarga")
                    }
                } else {
                    toast("El enlace no parece válido")
                }
            }
            .show()
    }

    private fun toast(message: String) {
        Toast.makeText(
            this,
            message,
            Toast.LENGTH_LONG
        ).show()
    }

    override fun onDestroy() {
        player.release()
        super.onDestroy()
    }
}
EOF

echo "Proyecto Timer creado correctamente."
