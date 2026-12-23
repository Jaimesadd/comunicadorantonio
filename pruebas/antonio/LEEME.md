# Probar el comunicador como Antonio

Un Antonio simulado usa el comunicador de verdad: ve la casilla iluminada, tarda en reaccionar, cierra los ojos delante de una cámara y solo da por dicha una frase si ha sonado. El detector de cara es el auténtico. WhatsApp, Telegram, la radio, ElevenLabs y Claude están imitados: **nada sale de aquí**.

    node pruebas/antonio/probar.mjs                          # todo, unos 7 minutos
    node pruebas/antonio/probar.mjs --partes=dia1,cara_temblor
    node pruebas/antonio/probar.mjs --lista                  # nombres de las partes
    node pruebas/antonio/probar.mjs --raiz=/otra/copia       # otra versión
    node pruebas/antonio/probar.mjs --url=https://jaimesadd.github.io/comunicadorantonio/

Deja `informe.md` y fotos de cada pantalla en la carpeta que dice al final (`--salida=` para cambiarla). `VER=1` cuenta paso a paso lo que hace. Sale con error si hay algún fallo. Hace falta `playwright`.

## Las dos partes de la revisión

1. **El programa** encuentra lo que se puede medir: que suene y con su voz, que llegue a cada sitio, que los 3 segundos vuelvan, que no elija ni envíe nada sin querer, botones tapados y textos cortados.
2. **Quien revisa** (persona o Claude) abre las fotos `pantalla-*.jpg` y mira lo que no se puede medir: textos que se contradicen, dibujos que confunden, pasos que no se entienden. No basta con que el programa diga «bien».

## Por qué las pruebas de antes no vieron los fallos del 23 de diciembre

- **No sonaba:** `page.evaluate` de Playwright cuenta como un toque de la persona y activa el sonido. La prueba «tocaba la pantalla» sin querer, y un comunicador mudo parecía sonar. Aquí se mira por CDP con `userGesture:false` y se mide el sonido que sale. No uses `page.evaluate`, `$eval` ni `waitForFunction` en estas pruebas.
- **Los 3 segundos:** la cara de prueba era perfecta. Con una cara que se mueve y una cámara que lee mal un instante, la cuenta se cortaba: el detector arrastra una imagen mala durante varias lecturas. Aquí hay varias caras (`CARAS` en `antonio.mjs`).
- Se probaba con toques, y con el Modo mirada puesto. Antonio usa barrido y ojos cerrados.

## Al añadir algo nuevo

Añade su historia en `PARTES` (`probar.mjs`): llegar con `paso(A, 'texto del botón')`, comprobar lo que Antonio ve u oye, y salir con `cierra3(A)`. Si se abre encima de todo, añádelo también a `salidas`; si puede aparecer solo, a `interrupciones`.

## En GitHub

Cada subida a una rama lo pasa entero (`.github/workflows/antonio.yml`). Aquellos equipos miran la cara unas 4-9 veces por segundo y uno normal unas 12, así que el barrido va más despacio. Cada parte escribe su ritmo: si es muy bajo, repítela aquí antes de darla por fallo del comunicador.

## Lo que no puede probar

La tablet real, la cara y el cansancio de Antonio, el WhatsApp real y la voz del aparato. Las pruebas del ayudante de Windows están en `pruebas/windows`.
