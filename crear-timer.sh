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
        versionCode = 6
        versionName = "1.5"
    }
}

dependencies {
    implementation("androidx.activity:activity-ktx:1.10.0")
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.media3:media3-exoplayer:1.5.1")
    implementation("androidx.media3:media3-ui:1.5.1")
}
EOF

cat > app/src/main/res/values/styles.xml <<'EOF'
<resources>
    <style name="AppTheme" parent="@android:style/Theme.Material.NoActionBar">
        <item name="android:fontFamily">sans</item>
        <item name="android:colorAccent">#B77BFF</item>
        <item name="android:statusBarColor">#0D0B12</item>
        <item name="android:navigationBarColor">#0D0B12</item>
        <item name="android:windowLightStatusBar">false</item>
        <item name="android:windowBackground">#0D0B12</item>
        <item name="android:windowActionModeOverlay">true</item>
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

import android.app.AlertDialog
import android.app.DownloadManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.provider.OpenableColumns
import android.text.Editable
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.*
import androidx.activity.ComponentActivity
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.view.WindowCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import androidx.media3.ui.AspectRatioFrameLayout
import java.io.File
import java.util.Locale

class MainActivity : ComponentActivity() {

    private val backgroundColor = Color.rgb(13, 11, 18)
    private val panelColor = Color.rgb(31, 25, 41)
    private val panelLightColor = Color.rgb(42, 34, 54)
    private val purpleColor = Color.rgb(151, 86, 226)
    private val purpleLightColor = Color.rgb(190, 139, 255)
    private val mutedColor = Color.rgb(166, 153, 181)
    private val whiteColor = Color.WHITE

    private lateinit var player: ExoPlayer
    private lateinit var root: LinearLayout
    private val videos = mutableListOf<File>()
    private var current = -1
    private var shuffle = false
    private var speed = 1f
    private var searchQuery = ""
    private var selectedAspect = "Adaptar"
    private var selectedTab = "Todos"
    private var selectedFolder: String? = null
    private val folderPrefs by lazy { getSharedPreferences("timer_folders", Context.MODE_PRIVATE) }

    private fun folderNames(): MutableSet<String> =
        folderPrefs.getStringSet("folders", emptySet())?.toMutableSet() ?: mutableSetOf()

    private fun folderFor(file: File): String? = folderPrefs.getString("video_${file.name}", null)

    private fun assignFolder(file: File, folder: String?) {
        folderPrefs.edit().apply {
            if (folder.isNullOrBlank()) remove("video_${file.name}")
            else putString("video_${file.name}", folder)
        }.apply()
    }

    // Selector visual del sistema: abre la galería y muestra únicamente vídeos.
    private val picker = registerForActivityResult(
        ActivityResultContracts.PickMultipleVisualMedia(50)
    ) { uris ->
        uris.forEach { importVideo(it) }
        showLibrary()
    }

    private fun openVideoGallery() {
        picker.launch(
            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.VideoOnly)
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Mantiene el contenido debajo de la barra de estado y evita que el título se monte encima.
        WindowCompat.setDecorFitsSystemWindows(window, true)
        window.statusBarColor = backgroundColor
        window.navigationBarColor = backgroundColor
        window.decorView.systemUiVisibility = 0

        player = ExoPlayer.Builder(this).build()
        player.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_ENDED) playNext()
            }
        })

        loadVideos()
        showLibrary()
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    private fun rounded(color: Int, radius: Int = 18, stroke: Int = 0): GradientDrawable {
        return GradientDrawable().apply {
            setColor(color)
            cornerRadius = dp(radius).toFloat()
            if (stroke != 0) setStroke(dp(1), stroke)
        }
    }

    private fun label(
        text: String,
        size: Float,
        color: Int = whiteColor,
        bold: Boolean = false
    ): TextView {
        return TextView(this).apply {
            this.text = text
            textSize = size
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
            includeFontPadding = true
        }
    }

    private fun loadVideos() {
        videos.clear()
        val dir = File(filesDir, "videos")
        dir.mkdirs()

        dir.listFiles()?.filter {
            it.isFile && it.extension.lowercase(Locale.ROOT) in
                listOf("mp4", "mkv", "webm", "mov", "avi", "m4v", "3gp")
        }?.sortedBy { it.name.lowercase(Locale.ROOT) }?.let {
            videos.addAll(it)
        }
    }

    private fun importVideo(uri: Uri) {
        try {
            val originalName = getFileName(uri)
                ?: "video_${System.currentTimeMillis()}.mp4"
            val safeName = originalName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
            val directory = File(filesDir, "videos").apply { mkdirs() }

            var destination = File(directory, safeName)
            if (destination.exists()) {
                val base = destination.nameWithoutExtension
                val extension = destination.extension
                destination = File(directory, "${base}_${System.currentTimeMillis()}.$extension")
            }

            val input = contentResolver.openInputStream(uri)
                ?: throw IllegalStateException("No se pudo abrir el archivo")

            input.use { source ->
                destination.outputStream().use { output ->
                    source.copyTo(output)
                }
            }
            toast("Vídeo importado correctamente")
        } catch (e: Exception) {
            toast("No se pudo importar el vídeo")
        }
    }

    private fun getFileName(uri: Uri): String? {
        var result: String? = null
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) result = cursor.getString(index)
            }
        }
        return result
    }

    private fun createRoot(): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(backgroundColor)
            setPadding(dp(20), dp(12), dp(20), dp(16))
        }
    }

    private fun setImmersiveMode(enabled: Boolean) {
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = if (enabled) {
            (View.SYSTEM_UI_FLAG_FULLSCREEN
                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION)
        } else {
            View.SYSTEM_UI_FLAG_VISIBLE
        }
    }

    private fun showLibrary() {
        setImmersiveMode(false)
        loadVideos()
        root = createRoot()

        val page = ScrollView(this).apply {
            isFillViewport = true
            clipToPadding = false
        }
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }

        // Encabezado
        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(8), 0, dp(22))
        }

        val brand = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        }
        val title = label("TIMER", 29f, whiteColor, true)
        val subtitle = label("TU ESPACIO PRIVADO DE VÍDEOS", 9f, mutedColor, true)
        subtitle.letterSpacing = 0.12f
        brand.addView(title)
        brand.addView(subtitle)
        header.addView(brand)

        val settings = TextView(this).apply {
            text = "⋯"
            textSize = 29f
            gravity = Gravity.CENTER
            setTextColor(purpleLightColor)
            background = rounded(panelColor, 16)
            layoutParams = LinearLayout.LayoutParams(dp(46), dp(46))
            setOnClickListener { showSettingsDialog() }
        }
        header.addView(settings)
        content.addView(header)

        // Acciones principales
        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val importButton = actionButton("＋", "Importar vídeos", true) {
            openVideoGallery()
        }
        actions.addView(importButton, LinearLayout.LayoutParams(0, dp(58), 1f))

        val downloadButton = actionButton("↓", "Descargar", false) {
            showDownloadDialog()
        }
        val downloadParams = LinearLayout.LayoutParams(0, dp(58), 1f)
        downloadParams.marginStart = dp(10)
        actions.addView(downloadButton, downloadParams)
        content.addView(actions)

        // Pestañas de biblioteca
        val tabs = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(-1, dp(48)).apply {
                topMargin = dp(18)
            }
        }
        val allTab = actionButton("▦", "Todos los vídeos", selectedTab == "Todos") {
            selectedTab = "Todos"
            selectedFolder = null
            searchQuery = ""
            showLibrary()
        }
        tabs.addView(allTab, LinearLayout.LayoutParams(0, -1, 1f))
        val foldersTab = actionButton("▣", "Carpetas", selectedTab == "Carpetas") {
            selectedTab = "Carpetas"
            selectedFolder = null
            searchQuery = ""
            showLibrary()
        }
        val folderTabParams = LinearLayout.LayoutParams(0, -1, 1f).apply { marginStart = dp(9) }
        tabs.addView(foldersTab, folderTabParams)
        content.addView(tabs)

        // Buscador
        val search = EditText(this).apply {
            hint = "Buscar vídeos..."
            setHintTextColor(mutedColor)
            setTextColor(whiteColor)
            textSize = 14f
            setSingleLine(true)
            background = rounded(panelColor, 15)
            setPadding(dp(16), 0, dp(16), 0)
            compoundDrawablePadding = dp(8)
            setCompoundDrawablesWithIntrinsicBounds(
                android.R.drawable.ic_menu_search, 0, 0, 0
            )
            layoutParams = LinearLayout.LayoutParams(-1, dp(50)).apply {
                topMargin = dp(22)
                bottomMargin = dp(22)
            }
            setText(searchQuery)
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {
                    searchQuery = s?.toString().orEmpty()
                    renderVideoGrid(gridContainer)
                }
                override fun afterTextChanged(s: Editable?) {}
            })
        }
        content.addView(search)

        val sectionHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(14))
        }
        val sectionTitle = label(
            if (selectedTab == "Todos") "Todos los vídeos" else (selectedFolder ?: "Mis carpetas"),
            19f, whiteColor, true
        )
        sectionHeader.addView(sectionTitle, LinearLayout.LayoutParams(0, -2, 1f))
        if (selectedTab == "Carpetas" && selectedFolder == null) {
            val create = TextView(this).apply {
                text = "+ Crear carpeta"
                textSize = 12f
                setTextColor(purpleLightColor)
                setTypeface(typeface, Typeface.BOLD)
                setPadding(dp(10), dp(8), dp(10), dp(8))
                background = rounded(panelColor, 12)
                setOnClickListener { createFolderDialog() }
            }
            sectionHeader.addView(create)
        } else {
            val visibleCount = if (selectedTab == "Todos") videos.size else videos.count { folderFor(it) == selectedFolder }
            val count = label("$visibleCount vídeos", 12f, purpleLightColor, true)
            sectionHeader.addView(count)
        }
        content.addView(sectionHeader)

        gridContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        if (selectedTab == "Carpetas" && selectedFolder == null) renderFolders(gridContainer)
        else renderVideoGrid(gridContainer)
        content.addView(gridContainer)

        // Reproducción aleatoria
        val shuffleRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = rounded(panelColor, 16)
            setPadding(dp(16), dp(10), dp(12), dp(10))
            layoutParams = LinearLayout.LayoutParams(-1, dp(60)).apply {
                topMargin = dp(22)
                bottomMargin = dp(12)
            }
        }
        val shuffleIcon = label("⤨", 23f, purpleLightColor, true)
        shuffleRow.addView(shuffleIcon)
        val shuffleText = label("Reproducción aleatoria", 13f, whiteColor, true)
        shuffleText.setPadding(dp(10), 0, 0, 0)
        shuffleRow.addView(shuffleText, LinearLayout.LayoutParams(0, -2, 1f))

        val shuffleSwitch = Switch(this).apply {
            isChecked = shuffle
            setOnCheckedChangeListener { _, checked -> shuffle = checked }
            thumbTintList = android.content.res.ColorStateList.valueOf(
                if (shuffle) purpleLightColor else Color.LTGRAY
            )
        }
        shuffleRow.addView(shuffleSwitch)
        content.addView(shuffleRow)

        val footer = label("Tus vídeos se guardan de forma privada en este dispositivo.", 10f, mutedColor)
        footer.gravity = Gravity.CENTER
        footer.setPadding(0, dp(8), 0, dp(8))
        content.addView(footer)

        page.addView(content)
        root.addView(page, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(root)
    }

    private lateinit var gridContainer: LinearLayout

    private fun actionButton(
        icon: String,
        text: String,
        primary: Boolean,
        action: () -> Unit
    ): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            background = rounded(if (primary) purpleColor else panelLightColor, 16)
            setOnClickListener { action() }

            val iconView = label(icon, 21f, whiteColor, true)
            addView(iconView)

            val textView = label(text, 12f, whiteColor, true)
            textView.setPadding(dp(7), 0, 0, 0)
            addView(textView)
        }
    }

    private fun renderVideoGrid(container: LinearLayout) {
        container.removeAllViews()

        val filtered = videos.filter { file ->
            val inSection = when {
                selectedTab == "Todos" -> true
                selectedFolder != null -> folderFor(file) == selectedFolder
                else -> false
            }
            inSection && file.nameWithoutExtension.contains(searchQuery, ignoreCase = true)
        }

        if (filtered.isEmpty()) {
            val empty = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                background = rounded(panelColor, 18)
                setPadding(dp(20), dp(28), dp(20), dp(28))
            }
            val icon = label(if (videos.isEmpty()) "▣" else "⌕", 38f, purpleLightColor)
            icon.gravity = Gravity.CENTER
            empty.addView(icon)

            val heading = label(
                if (videos.isEmpty()) "Tu biblioteca está vacía" else "No hay resultados",
                16f, whiteColor, true
            )
            heading.gravity = Gravity.CENTER
            heading.setPadding(0, dp(8), 0, dp(5))
            empty.addView(heading)

            val detail = label(
                if (videos.isEmpty()) "Importa tus primeros vídeos para empezar." else "Prueba con otro nombre.",
                12f, mutedColor
            )
            detail.gravity = Gravity.CENTER
            empty.addView(detail)
            container.addView(empty)
            return
        }

        val rows = (filtered.size + 1) / 2
        for (rowIndex in 0 until rows) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.TOP
            }

            for (column in 0..1) {
                val index = rowIndex * 2 + column
                if (index < filtered.size) {
                    val file = filtered[index]
                    val originalIndex = videos.indexOf(file)
                    val card = videoCard(file, originalIndex)
                    val params = LinearLayout.LayoutParams(0, -2, 1f)
                    if (column == 1) params.marginStart = dp(10)
                    if (rowIndex > 0) params.topMargin = dp(12)
                    row.addView(card, params)
                } else {
                    row.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f))
                }
            }
            container.addView(row)
        }
    }

    private fun renderFolders(container: LinearLayout) {
        container.removeAllViews()
        val folders = folderNames().sortedBy { it.lowercase(Locale.ROOT) }
        if (folders.isEmpty()) {
            val empty = label("Aún no tienes carpetas. Pulsa + Crear carpeta para organizar tus vídeos.", 13f, mutedColor)
            empty.gravity = Gravity.CENTER
            empty.setPadding(dp(20), dp(30), dp(20), dp(30))
            empty.background = rounded(panelColor, 16)
            container.addView(empty)
            return
        }
        folders.forEach { folder ->
            val count = videos.count { folderFor(it) == folder }
            val item = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                background = rounded(panelColor, 15)
                setPadding(dp(16), dp(15), dp(14), dp(15))
                layoutParams = LinearLayout.LayoutParams(-1, dp(68)).apply { bottomMargin = dp(10) }
                setOnClickListener {
                    selectedFolder = folder
                    searchQuery = ""
                    showLibrary()
                }
            }
            item.addView(label("▣", 24f, purpleLightColor, true))
            val details = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(12), 0, 0, 0)
            }
            details.addView(label(folder, 14f, whiteColor, true))
            details.addView(label("$count ${if (count == 1) "vídeo" else "vídeos"}", 11f, mutedColor))
            item.addView(details, LinearLayout.LayoutParams(0, -2, 1f))
            val menu = TextView(this).apply {
                text = "⋯"
                textSize = 24f
                setTextColor(purpleLightColor)
                setPadding(dp(10), 0, dp(4), 0)
                setOnClickListener { showFolderOptions(folder) }
            }
            item.addView(menu)
            container.addView(item)
        }
        val unfiled = videos.count { folderFor(it).isNullOrBlank() }
        val unfiledRow = label("Sin carpeta · $unfiled vídeos", 12f, mutedColor).apply {
            setPadding(dp(5), dp(10), 0, dp(10))
        }
        container.addView(unfiledRow)
    }

    private fun createFolderDialog() {
        val input = EditText(this).apply {
            hint = "Nombre de la carpeta"
            setTextColor(whiteColor)
            setHintTextColor(mutedColor)
        }
        val box = LinearLayout(this).apply {
            setPadding(dp(20), dp(8), dp(20), 0)
            addView(input)
        }
        AlertDialog.Builder(this)
            .setTitle("Crear carpeta")
            .setView(box)
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Crear") { _, _ ->
                val name = input.text.toString().trim()
                if (name.isBlank()) toast("Escribe un nombre")
                else if (folderNames().any { it.equals(name, true) }) toast("Ya existe una carpeta con ese nombre")
                else {
                    val names = folderNames().apply { add(name) }
                    folderPrefs.edit().putStringSet("folders", names).apply()
                    showLibrary()
                    toast("Carpeta creada")
                }
            }
            .show()
    }

    private fun showMoveVideoDialog(file: File) {
        val folders = folderNames().sorted()
        val choices = listOf("Sin carpeta") + folders
        AlertDialog.Builder(this)
            .setTitle("Mover «${file.nameWithoutExtension}»")
            .setItems(choices.toTypedArray()) { _, which ->
                assignFolder(file, if (which == 0) null else folders[which - 1])
                showLibrary()
                toast("Vídeo organizado")
            }
            .setNegativeButton("Cancelar", null)
            .show()
    }

    private fun showFolderOptions(folder: String) {
        AlertDialog.Builder(this)
            .setTitle(folder)
            .setItems(arrayOf("Renombrar", "Eliminar carpeta")) { _, which ->
                if (which == 0) renameFolderDialog(folder) else deleteFolder(folder)
            }
            .show()
    }

    private fun renameFolderDialog(oldName: String) {
        val input = EditText(this).apply {
            setText(oldName)
            setTextColor(whiteColor)
        }
        val box = LinearLayout(this).apply {
            setPadding(dp(20), dp(8), dp(20), 0)
            addView(input)
        }
        AlertDialog.Builder(this)
            .setTitle("Renombrar carpeta")
            .setView(box)
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Guardar") { _, _ ->
                val newName = input.text.toString().trim()
                val names = folderNames()
                if (newName.isBlank()) toast("El nombre no puede estar vacío")
                else if (names.any { it != oldName && it.equals(newName, true) }) toast("Ya existe esa carpeta")
                else {
                    names.remove(oldName)
                    names.add(newName)
                    val editor = folderPrefs.edit().putStringSet("folders", names)
                    videos.filter { folderFor(it) == oldName }.forEach { editor.putString("video_${it.name}", newName) }
                    editor.apply()
                    selectedFolder = if (selectedFolder == oldName) newName else selectedFolder
                    showLibrary()
                }
            }
            .show()
    }

    private fun deleteFolder(folder: String) {
        AlertDialog.Builder(this)
            .setTitle("Eliminar carpeta")
            .setMessage("Se eliminará la carpeta, pero los vídeos no se borrarán. Quedarán en Todos los vídeos.")
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Eliminar") { _, _ ->
                val names = folderNames().apply { remove(folder) }
                val editor = folderPrefs.edit().putStringSet("folders", names)
                videos.filter { folderFor(it) == folder }.forEach { editor.remove("video_${it.name}") }
                editor.apply()
                selectedFolder = null
                showLibrary()
            }
            .show()
    }

    private fun videoCard(file: File, index: Int): LinearLayout {
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(panelColor, 16)
            clipToOutline = true
            setOnClickListener { playVideo(index) }
            setOnLongClickListener {
                showMoveVideoDialog(file)
                true
            }
        }

        val imageFrame = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(-1, dp(112))
            setBackgroundColor(panelLightColor)
        }

        val thumbnail = ImageView(this).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            layoutParams = FrameLayout.LayoutParams(-1, -1)
        }
        val bitmap = createThumbnail(file)
        if (bitmap != null) {
            thumbnail.setImageBitmap(bitmap)
        } else {
            thumbnail.setImageResource(android.R.drawable.ic_media_play)
            thumbnail.setColorFilter(purpleLightColor)
            thumbnail.scaleType = ImageView.ScaleType.CENTER
        }
        imageFrame.addView(thumbnail)

        val playPill = TextView(this).apply {
            text = "▶"
            textSize = 13f
            gravity = Gravity.CENTER
            setTextColor(whiteColor)
            background = rounded(0xAA6F36B0.toInt(), 30)
            layoutParams = FrameLayout.LayoutParams(dp(38), dp(38), Gravity.CENTER)
        }
        imageFrame.addView(playPill)

        val delete = TextView(this).apply {
            text = "×"
            textSize = 18f
            gravity = Gravity.CENTER
            setTextColor(whiteColor)
            background = rounded(0xCC17121F.toInt(), 30)
            layoutParams = FrameLayout.LayoutParams(dp(30), dp(30), Gravity.END or Gravity.TOP).apply {
                setMargins(0, dp(7), dp(7), 0)
            }
            setOnClickListener { confirmDelete(file) }
        }
        imageFrame.addView(delete)

        val move = TextView(this).apply {
            text = "▣"
            textSize = 15f
            gravity = Gravity.CENTER
            setTextColor(whiteColor)
            background = rounded(0xCC17121F.toInt(), 30)
            layoutParams = FrameLayout.LayoutParams(dp(30), dp(30), Gravity.START or Gravity.TOP).apply {
                setMargins(dp(7), dp(7), 0, 0)
            }
            setOnClickListener { showMoveVideoDialog(file) }
        }
        imageFrame.addView(move)
        card.addView(imageFrame)

        val name = label(file.nameWithoutExtension, 12f, whiteColor, true).apply {
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
            setPadding(dp(11), dp(10), dp(11), 0)
        }
        card.addView(name)

        val info = label(formatFileSize(file.length()), 10f, mutedColor).apply {
            setPadding(dp(11), dp(4), dp(11), dp(12))
        }
        card.addView(info)
        return card
    }

    private fun createThumbnail(file: File): Bitmap? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            retriever.getFrameAtTime(1_000_000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
        } catch (e: Exception) {
            null
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }
    }

    private fun formatFileSize(bytes: Long): String {
        return when {
            bytes >= 1024L * 1024L * 1024L -> String.format(Locale.getDefault(), "%.1f GB", bytes / (1024.0 * 1024.0 * 1024.0))
            bytes >= 1024L * 1024L -> String.format(Locale.getDefault(), "%.1f MB", bytes / (1024.0 * 1024.0))
            else -> String.format(Locale.getDefault(), "%.0f KB", bytes / 1024.0)
        }
    }

    private fun confirmDelete(file: File) {
        AlertDialog.Builder(this)
            .setTitle("Eliminar vídeo")
            .setMessage("¿Quieres eliminar «${file.nameWithoutExtension}» de tu biblioteca?")
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Eliminar") { _, _ ->
                if (file.delete()) {
                    if (current >= 0 && current < videos.size && videos[current] == file) {
                        player.stop()
                        current = -1
                    }
                    showLibrary()
                    toast("Vídeo eliminado")
                } else {
                    toast("No se pudo eliminar el vídeo")
                }
            }
            .show()
    }

    private fun playVideo(index: Int) {
        loadVideos()
        if (index !in videos.indices) return

        current = index
        val file = videos[index]
        setImmersiveMode(true)

        // El reproductor ocupa toda la pantalla: sin título ni botones debajo.
        val playerContainer = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            layoutParams = ViewGroup.LayoutParams(-1, -1)
        }

        val playerView = PlayerView(this).apply {
            player = this@MainActivity.player
            useController = true
            setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
            setControllerShowTimeoutMs(3000)
            setControllerHideOnTouch(true)
            resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
            layoutParams = FrameLayout.LayoutParams(-1, -1, Gravity.CENTER)
        }
        playerContainer.addView(playerView)

        // Selector de encuadre integrado en la pantalla del reproductor.
        val aspectButton = TextView(this).apply {
            text = "▣  $selectedAspect"
            textSize = 13f
            gravity = Gravity.CENTER
            setTextColor(whiteColor)
            background = rounded(0xCC211B2B.toInt(), 18, purpleColor)
            setPadding(dp(14), dp(9), dp(14), dp(9))
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.START).apply {
                setMargins(dp(16), dp(18), 0, 0)
            }
            setOnClickListener { showAspectDialog(playerView, this) }
        }
        playerContainer.addView(aspectButton)

        // La velocidad aparece dentro de la propia pantalla y solo junto a los controles.
        val speedButton = TextView(this).apply {
            text = "${speed}x · Velocidad"
            textSize = 13f
            gravity = Gravity.CENTER
            setTextColor(whiteColor)
            background = rounded(0xCC211B2B.toInt(), 18, purpleColor)
            setPadding(dp(14), dp(9), dp(14), dp(9))
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END).apply {
                setMargins(0, dp(18), dp(16), 0)
            }
            setOnClickListener {
                showSpeedDialog {
                    text = "${speed}x velocidad"
                }
            }
        }
        playerContainer.addView(speedButton)

        playerView.setControllerVisibilityListener(
            PlayerView.ControllerVisibilityListener { visibility ->
                speedButton.visibility = visibility
                aspectButton.visibility = visibility
            }
        )

        setContentView(playerContainer)
        player.setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
        player.setPlaybackSpeed(speed)
        player.prepare()
        player.play()

        // Al entrar se ve únicamente el vídeo. Un toque muestra los controles nativos.
        playerView.hideController()
    }

    private fun showAspectDialog(playerView: PlayerView, button: TextView) {
        val options = arrayOf("Adaptar", "Llenar", "Estirar", "Original", "16:9", "4:3")
        AlertDialog.Builder(this)
            .setTitle("Encuadre del vídeo")
            .setItems(options) { _, which ->
                selectedAspect = options[which]
                val params = playerView.layoutParams as FrameLayout.LayoutParams
                val screenWidth = resources.displayMetrics.widthPixels
                val screenHeight = resources.displayMetrics.heightPixels
                when (selectedAspect) {
                    "Llenar" -> {
                        params.width = -1
                        params.height = -1
                        playerView.resizeMode = AspectRatioFrameLayout.RESIZE_MODE_ZOOM
                    }
                    "Estirar" -> {
                        params.width = -1
                        params.height = -1
                        playerView.resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FILL
                    }
                    "16:9", "4:3" -> {
                        val ratio = if (selectedAspect == "16:9") 16f / 9f else 4f / 3f
                        val width = minOf(screenWidth, (screenHeight * ratio).toInt())
                        val height = (width / ratio).toInt()
                        params.width = width
                        params.height = height
                        playerView.resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                    }
                    else -> {
                        params.width = -1
                        params.height = -1
                        playerView.resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                    }
                }
                params.gravity = Gravity.CENTER
                playerView.layoutParams = params
                button.text = "▣  $selectedAspect"
            }
            .show()
    }

    private fun playerControl(text: String, action: () -> Unit): TextView {
        return TextView(this).apply {
            this.text = text
            textSize = 12f
            gravity = Gravity.CENTER
            setTextColor(whiteColor)
            background = rounded(panelLightColor, 14)
            setOnClickListener { action() }
        }
    }

    private fun showSpeedDialog(onChanged: (() -> Unit)? = null) {
        val options = arrayOf(
            "0.25x", "0.5x", "0.75x", "1x",
            "1.25x", "1.5x", "2x", "3x", "4x"
        )
        AlertDialog.Builder(this)
            .setTitle("Velocidad de reproducción")
            .setItems(options) { _, which ->
                speed = options[which].replace("x", "").toFloat()
                player.setPlaybackSpeed(speed)
                onChanged?.invoke()
            }
            .show()
    }

    private fun playNext() {
        loadVideos()
        if (videos.isEmpty()) {
            showLibrary()
            return
        }
        val next = if (shuffle && videos.size > 1) {
            (videos.indices.filter { it != current }).random()
        } else {
            (current + 1) % videos.size
        }
        playVideo(next)
    }

    private fun showDownloadDialog() {
        val field = EditText(this).apply {
            hint = "https://..."
            setHintTextColor(mutedColor)
            setTextColor(whiteColor)
            textSize = 14f
            setPadding(dp(12), dp(10), dp(12), dp(10))
            background = rounded(panelLightColor, 12)
        }

        val message = label(
            "Pega un enlace directo a un archivo de vídeo. Los enlaces de publicaciones de X no siempre funcionan; esta versión todavía no incluye un extractor de X.",
            13f, mutedColor
        )
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(22), dp(8), dp(22), 0)
            addView(message)
            addView(field, LinearLayout.LayoutParams(-1, dp(52)).apply {
                topMargin = dp(14)
            })
        }

        AlertDialog.Builder(this)
            .setTitle("Descargar vídeo")
            .setView(layout)
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Descargar") { _, _ ->
                val link = field.text.toString().trim()
                if (link.startsWith("https://") || link.startsWith("http://")) {
                    try {
                        val request = DownloadManager.Request(Uri.parse(link))
                            .setTitle("Descargando vídeo")
                            .setDescription("Timer")
                            .setNotificationVisibility(
                                DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                            )
                            .setDestinationInExternalFilesDir(
                                this,
                                Environment.DIRECTORY_DOWNLOADS,
                                "timer_${System.currentTimeMillis()}.mp4"
                            )
                        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        manager.enqueue(request)
                        toast("Descarga iniciada. Cuando termine, importa el archivo a tu biblioteca.")
                    } catch (e: Exception) {
                        toast("No se pudo iniciar la descarga")
                    }
                } else {
                    toast("Escribe un enlace válido")
                }
            }
            .show()
    }

    private fun showSettingsDialog() {
        AlertDialog.Builder(this)
            .setTitle("Timer")
            .setItems(arrayOf("Importar vídeos", "Descargar desde enlace", "Acerca de Timer")) { _, which ->
                when (which) {
                    0 -> openVideoGallery()
                    1 -> showDownloadDialog()
                    2 -> AlertDialog.Builder(this)
                        .setTitle("Acerca de Timer")
                        .setMessage("Tu reproductor privado de vídeos. Tus archivos importados se guardan dentro del almacenamiento privado de la aplicación.")
                        .setPositiveButton("Cerrar", null)
                        .show()
                }
            }
            .show()
    }

    private fun toast(message: String) {
        Toast.makeText(this, message, Toast.LENGTH_LONG).show()
    }

    override fun onStop() {
        // Nunca dejar audio reproduciéndose al apagar la pantalla o salir de Timer.
        if (::player.isInitialized) player.pause()
        super.onStop()
    }

    @Deprecated("Deprecated in Android, kept for compatibility with the app navigation")
    override fun onBackPressed() {
        if (current >= 0) {
            player.pause()
            current = -1
            showLibrary()
        } else {
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        if (::player.isInitialized) player.release()
        super.onDestroy()
    }
}
EOF

echo "Proyecto Timer creado correctamente."
