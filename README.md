# Timer — reproductor privado para Android

Timer es una app Android para guardar y reproducir vídeos en un espacio privado.

## Funciones del proyecto
- Biblioteca local con importación múltiple desde el selector de archivos Android.
- Copia de vídeos al almacenamiento interno privado de Timer (`filesDir/videos`), fuera de la galería.
- Reproductor Media3 con barra de progreso desplazable, pausa/reanudación y pantalla completa.
- Velocidades: 0.25x, 0.5x, 0.75x, 1x, 1.25x, 1.5x, 2x, 3x y 4x.
- Siguiente/anterior y modo aleatorio, evitando repetir inmediatamente el mismo vídeo si hay más de uno.
- Descarga integrada con yt-dlp para enlaces de X y otros sitios soportados por yt-dlp.
- Compartir enlaces desde otra app hacia Timer abre directamente el cuadro de descarga.

## X/Twitter
La integración usa `youtubedl-android` (yt-dlp embebido). yt-dlp mantiene un extractor para publicaciones individuales de X/Twitter, pero la compatibilidad puede variar si X cambia su API. No se garantizan publicaciones privadas/protegidas, eliminadas, restringidas por edad o que requieran cookies/autenticación. La propia documentación de yt-dlp advierte que los sitios pueden cambiar y romper extractores.

## Compilar APK
El repositorio incluye GitHub Actions en `.github/workflows/build-apk.yml`.
1. Crea un repositorio en GitHub.
2. Sube el contenido de esta carpeta `TimerAndroid` a la raíz del repositorio.
3. Abre **Actions** y ejecuta **Build Timer APK** (o haz push a `main`/`master`).
4. Descarga el artefacto **Timer-debug-apk** de la ejecución terminada.
5. Dentro encontrarás `app-debug.apk`, listo para instalar en Android.

El workflow instala Android SDK Platform 35 y compila con Gradle 8.9 y JDK 17.

## Tamaño y compatibilidad
El motor yt-dlp incluye componentes nativos y Python, por lo que la APK será considerablemente más grande que una app sencilla. El proyecto incluye ABI arm64-v8a, armeabi-v7a, x86_64 y x86 para ampliar compatibilidad. La compilación y la instalación real deben probarse en el teléfono objetivo.

## Privacidad
- Los vídeos importados y descargados se guardan en el directorio privado interno de Timer y no se añaden a la galería.
- Android elimina los archivos al borrar los datos o desinstalar Timer.
- Esta versión no cifra los vídeos. Están aislados del índice de la galería, pero eso no equivale a cifrado.
- Descarga únicamente contenido que tengas derecho a guardar y respeta las condiciones de cada plataforma.
