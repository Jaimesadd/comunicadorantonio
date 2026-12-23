# Comunicador de Antonio

Tablero de comunicación con su voz. Ábrelo en el móvil desde la página de GitHub Pages.

Las claves y los teléfonos se guardan en el aparato, nunca aquí.

## Panel de administrador (`/panel`)

Para cambiar personas, teléfonos, frases, enlaces, fotos, respuestas y algunos ajustes desde otro ordenador, y para que la tablet cargue la última versión. Los datos van por un repositorio **privado** (`antonio-ajustes`), con una llave de GitHub limitada a ese repositorio. La página del panel es pública, pero sin la llave no enseña nada. `panel.js` es la parte común; ahí se explica el formato. Las claves de ElevenLabs, Claude y Telegram, el registro de dolor y los mensajes no salen del aparato.

## Dibujos

`dibujos.js` lleva los dibujos quietos y lo que los mueve al elegir una frase; `dibujos-anim.json`, los que Google da ya animados, y `lottie.js` los reproduce (lottie-web 5.12.2, MIT). Si algo de eso no carga, quedan los de `iconos.js`, que también usa `/general`.

Noto Emoji (Apache 2.0) y Noto Animated Emoji (CC BY 4.0), de Google. OpenMoji (CC BY-SA 4.0).
