# Celular Espejo

[English](README.md)

Mira y controla tu celular Android desde el Mac, por cable o por Wi-Fi. No hay que instalar nada en el celular.

![La app con un celular conectado](docs/screenshot.jpg)

Uso un Android y una MacBook, y quería tener el celular en una ventana del Mac sin escribir comandos en una terminal.

## Qué necesitas

- Un Mac con macOS 13 o superior. Está compilada para chip Apple e Intel, pero nadie la ha probado todavía en un Mac Intel. Si la pruebas, abre un issue y cuenta cómo te fue.
- Un celular con Android 5 o superior. Solo la he probado en un Pixel 9 Pro con Android 17. El sonido pide Android 11, y vincularlo por Wi-Fi también.
- Un cable USB para la primera vez.

## Instalación

1. Descarga el zip desde [Releases](../../releases), ábrelo y mueve la app a Aplicaciones.
2. Ábrela. macOS la bloqueará la primera vez porque no está certificada por Apple. Ve a Ajustes del Sistema > Privacidad y seguridad y pulsa «Abrir igualmente».
3. La app descarga scrcpy de su página oficial en GitHub (13 MB) y comprueba que el archivo sea el original. Solo pasa una vez.
4. Sigue los pasos en pantalla para conectar el celular.

## En la ventana del celular

| Para esto | Usa |
|---|---|
| Tocar y deslizar | Clic y arrastrar |
| Atrás | Clic derecho |
| Inicio | ⌘H |
| Apps recientes | ⌘S |
| Abrir las notificaciones | ⌘N |
| Copiar y pegar entre los dos | ⌘C y ⌘V |
| Enviar un archivo a Descargas | Arrástralo a la ventana |
| Instalar una app | Arrastra el APK a la ventana |

## Sacar archivos del celular

Pulsa «Archivos…» en la app. Verás los últimos 300 archivos de cada grupo: fotos y videos, descargas, WhatsApp, y documentos y audio. Arrástralos al Finder o a otra app, o selecciónalos y pulsa «Guardar en Descargas». Con ⌘ seleccionas varios. Las notas de voz y los stickers de WhatsApp no aparecen.

Los archivos que arrastras a una app, como un editor de video, se quedan en Descargas/Celular Espejo, porque el editor los necesita ahí. La app también guarda copias temporales de los archivos que muestra y las borra al cerrarla.

Si el deslizamiento con dos dedos va muy rápido o muy lento, cambia «Desplazamiento del trackpad».

## Límites

- No puedes arrastrar un archivo directamente desde la imagen del celular. Usa «Archivos…».

- Algunas apps, como las de bancos y las de video, bloquean la captura y se ven en negro.
- Si cierras la ventana de la app con la de archivos cerrada, también se cierra la pantalla del celular. Mejor minimízala.
- Mientras el sonido sale por el Mac, no suena en el celular.
- Con «Mantener apagada la pantalla del celular», el celular sigue desbloqueado y funcionando. Mientras la ventana está abierta, tarda 30 minutos en bloquearse solo. Tu ajuste vuelve al cerrarla.
- Android apaga solo la «Depuración inalámbrica» de vez en cuando. Actívala otra vez y la app se reconecta.

La depuración USB permite controlar el celular desde una computadora. Acepta el permiso solo en un Mac de confianza y desactívala cuando ya no la necesites.

## Compilarla

Necesitas las Command Line Tools de Xcode. No hace falta Xcode completo.

```sh
./build.sh        # crea dist/Celular Espejo.app
./build.sh test   # ejecuta las pruebas
```

En `Sources/PhoneKit` están la descarga, la conexión y las opciones. En `Sources/CelularEspejo` están las ventanas. `Helper/ScrollFix.m` se carga en scrcpy y convierte el deslizamiento del trackpad en un dedo sobre la pantalla.

Hecha con Swift, SwiftUI, scrcpy, adb, GitHub Actions y Claude Code.

## Créditos y licencia

La imagen, el sonido y el control los pone [scrcpy](https://github.com/Genymobile/scrcpy), de Genymobile y Romain Vimont, con licencia Apache 2.0. Este proyecto no está afiliado a ellos.

El código de este repositorio tiene [licencia MIT](LICENSE).
