# Morrow · 明隙

[简体中文（默认）](../../README.md) · [English](../../docs/readme/README.en.md) · [Русский](../../docs/readme/README.ru.md) · [Français](../../docs/readme/README.fr.md) · [Deutsch](../../docs/readme/README.de.md) · **Español** · [日本語](../../docs/readme/README.ja.md) · [한국어](../../docs/readme/README.ko.md) · [Português](../../docs/readme/README.pt.md)

Deja un poco de espacio para las ideas de mañana.

Morrow (明隙) es un espacio de trabajo local basado en tarjetas que evoluciona hacia una arquitectura de plugins multiplataforma. Antes se llamaba daemon; el paquete es `morrow_studio`. En Windows, Flutter proporciona la interfaz y un anfitrión Rust con plugins Wasm aislados ejecuta la lógica. Web ejecuta Rust/Wasm localmente en el navegador; Android ofrece una vista previa con un servicio aislado. La equivalencia completa del producto y los plugins entre plataformas sigue sin validarse.

## Estado de desarrollo actual

Esta actualización incluye C08–C10. El perfil independiente fs-directory-request-v1 reutiliza la selección de directorio aprobada y el owner originales. Pasaron las verificaciones limitadas de Windows: 34 métodos Rust nuevos, 191 métodos de regresión y 5 métodos frame; 33 pruebas Python y dos consumidores nativos C/C++ se cuentan aparte. El nuevo Rust Wasm solo se compiló; su ejecución real, C/C++ Wasm, Workbench producto/GUI, Session protegida y otras plataformas siguen sin validar. El antiguo Core IO FileList sigue Unsupported, SDK26/G04 sigue OPEN. No hay un nuevo Release. [C10](../../reports/reconstruction-2026-10-05/directory-request-sdk.md)

## Estado de desarrollo (2026-10-05)

El punto de control del código de la aplicación es **0.1.9-test.58+62**. La línea de desarrollo prevista es `codex/windows-sdk-convergence-20261005`, basada en cloud `468ef2e` y los cambios C02–C07. El [estado del proyecto](../../docs/PROJECT_STATUS.md) reúne el estado canónico y los próximos pasos; el [informe C07 de alcance limitado](../../reports/reconstruction-2026-10-05/directory-owner-sdk.md) documenta las pruebas efectivas de Windows.

Validación histórica C07: La validación local de Windows con datos sintéticos pasó: 115 métodos de la ruta owner original, incluidos 7 de cancelación de directorio, 14 de directory owner y 16 de directorio nativo; 42 métodos de regresión originales; 100 métodos de red en 11 programas. La ejecución de 42 métodos conserva 14 filtros frozen-region y uno remote-reader. Los auxiliares hijos no cuentan como métodos aprobados adicionales. Estas cifras no implican aceptación del SDK completo ni del producto.

Las operaciones de directorio de confianza capture/page/finish usan la cola IoWorker, Manager, runtime, instancia, IoBinding y aprobación FileList originales. El muestreo del reloj y la comprobación de permisos usan pasos atómicos breves; la cuota se libera tras la liberación real de recursos nativos. Unknown no se reproduce automáticamente y los cursores no vuelven al inicio. Las bibliotecas de cargas tipadas WebSocket/SSE, versionadas de forma independiente, ofrecen codecs Rust, C y C++ con validación guest limitada; los codecs de directorio/blob y su estado acotado también tienen validación local.

## Resultados históricos limitados C08/C09

**SDK26/G04 sigue OPEN; el SDK completo no está congelado.** Owners de producción protegidos, aceptación del producto de tareas del espacio de trabajo/GUI, selector y procedencia de ancestros, selección de confianza y ciclo de vida de secretos de producción, negociación de nuevos request/import/feature/helper profile de directorio, historial durable blob, validación completa del producto de servicios entrantes, TLS/API reales y otras plataformas siguen pendientes o NOT_RUN. La fábrica nativa C08 en el worker original tiene validación limitada: 14 métodos aprobados, 69 no seleccionados filtrados; owner115, original42 y network100 se verificaron de nuevo por separado. Véase [C08](../../reports/reconstruction-2026-10-05/directory-secret-factory.md). C08 sigue local, sin commit/push; se conserva el commit de documentación772466. Esta validación no publica un nuevo instalador ni constituye un SDK estable.

La selección relativa local de confianza C09 pasó una validación limitada de Windows; los20 métodos nuevos y regresiones originales están en el [informe C09](../../reports/reconstruction-2026-10-05/directory-selection-owner.md), limitado a handles retenidos del root abierto a descendientes relativos, sin probar picker, procedencia sobre root ni producción. La entrada anfitriona Workbench solo pasó compilación; la aceptación del producto de tareas/GUI no se ejecutó, guest FileList y conditional Replace públicos siguen Unsupported y SDK26/G04 OPEN. El checkpoint publicado es772466; C08/C09 siguen locales, sin commit/push ni nueva versión publicada.

## Descarga y compatibilidad

Última versión de prueba publicada de la aplicación: **0.1.9-test.58+62**, una **versión preliminar de prueba para Windows x64**, no estable. Descarga el ZIP de Windows, el ZIP del código fuente correspondiente y la lista SHA-256. Extrae todo y ejecuta `morrow_studio.exe`; conserva las DLL, el anfitrión, `data`, `plugins` y las licencias.

[Descargar test.58](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.58-windows-prebuild.1) · [Versión compatible test.1](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.1)

`test.1` es la última versión de prueba `0.1.x` compatible con los tipos de datos originales. Las posteriores avanzan en la reescritura y pueden introducir incompatibilidades. `0.2.0` llegará tras estabilizar y validar la arquitectura y el modelo de datos. Los datos de test.1 no se importan ni sobrescriben automáticamente. Antes de actualizar, guarda la biblioteca y su archivo de protección original. La protección está vinculada al usuario de Windows; copiar solo la base de datos no permite migrarla entre cuentas.

## Funciones

- Tarjetas: ideas, proyectos, experimentos, favoritos, búsquedas, listas y deshacer eliminaciones; edición Markdown con vista previa y copias independientes de los adjuntos.
- Captura enriquecida: texto, capturas de pantalla, archivos, texto con formato y tablas de Office. Los formatos complejos o propietarios pueden conservarse como vistas previas o adjuntos, sin garantizar el diseño original.
- Aspecto: cristal esmerilado, ultratransparente y líquido; fondos predeterminados, lisos, texturizados o transparentes; rueda cromática y ajustes por tarjeta o componente, con movimiento reducido.
- Multimedia: fondos de imagen, GIF y vídeo, música local, letras y consejos flotantes. Los formatos dependen de la plataforma y el decodificador. La transparencia web muestra la página anfitriona, no el escritorio.
- Diseño e idiomas: contenido adaptable y páginas de ajustes separadas; chino, inglés, ruso, francés, alemán, español, japonés, coreano y portugués.
- Protección en Windows: almacenamiento unificado en Rust, sellado de registros de auditoría, instantáneas, copia y recuperación de la identidad original, y uso simultáneo limitado de una misma identidad.

## Cambios y validación de la versión publicada test.56

test.56 añade acciones contextuales, orden y arrastre de tarjetas, edición individual de tips y plugins de tema independientes. Mejora el diseño de columnas, la actualización de filtros y el cierre. Siguen pendientes el guardado automático completo y la equivalencia entre plataformas.

### Cambios anteriores de test.55

test.55 añade siete estilos visuales y ajuste de profundidad, mejora las animaciones de los controles y la separación entre componentes, corrige el guardado de ajustes y la aplicación de fuentes, mejora el cierre seguro en segundo plano y sienta las bases de la recuperación de borradores. El guardado automático de la interfaz principal aún no está terminado.

### Optimización y validación anteriores de test.54

test.54 elimina comprobaciones completas repetidas al abrir bibliotecas, decodifica evidencias con paralelismo acotado y reutiliza tamaños y resúmenes de archivos verificados en una misma transacción. Cada apertura sigue verificándose por completo. No cambian el formato de almacenamiento ni el plugin integrado; no se conserva una caché de validación entre inicios.

La última optimización de lectura se comparó con la versión paralela anterior mediante cuatro inicios alternos por versión. En el mismo equipo y con una copia de unos 100 MB, la mediana hasta retirar la pantalla de carga pasó de 2.222 a 1.299 s desde la entrada de Dart. Registrar la copia puede precalentar la caché; no garantiza un arranque en frío con caché vacía. Superadas: 568 pruebas Core, 97 Audit y 2 de integración con anfitrión real; una prueba Core preexistente omitida. Consulta las condiciones en las [notas de test.54](../../reports/0.1.9-test.54-release.md).

## Ejecutar desde el código fuente

Requiere Flutter 3.50.0 / Dart 3.14.0. Windows también necesita las herramientas de compilación de escritorio C++ de Visual Studio, Windows SDK, Rust y el compilador Cap’n Proto en PATH.

Compilación completa de Windows Rust, pruebas de integración y empaquetado:

```powershell
flutter pub get
rustup target add wasm32-unknown-unknown
pwsh -File tool/build_rust_workbench_windows.ps1
```

Los artefactos no se sobrescriben: utiliza una nueva versión o un directorio de salida nuevo. `-RefreshArtifact` ya no permite reemplazarlos. Distribuye todo el directorio de ejecución. La documentación de cada plataforma define la validación Web/Android; compilar para Windows no la sustituye.

Desarrollo y comprobaciones básicas:

```powershell
flutter run -d windows
flutter run -d chrome
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
```

## Arquitectura, SDK y próximos pasos

La arquitectura objetivo combina interfaz Flutter/Dart, núcleo Rust portátil y motores de plugins intercambiables. Las fronteras de ejecución usan contratos fijos; la persistencia y los intercambios propios usan Protobuf + LZ4. Los SDK C/C++/Rust y la interfaz declarativa de plugins siguen en desarrollo. No se admiten plugins TS/JS ni se requieren plugins Dart dinámicos.

El SDK completo aún no está congelado. Se han conectado solicitudes HTTP/HTTPS controladas, nodos de servicio API limitados y gestión de identidades TLS. Quedan la conciliación de resultados Unknown entre reinicios, el sistema de archivos completo, la ejecución real de los nuevos plugins de directorio y su aceptación como producto y la validación multiplataforma. La apertura aún recorre todo el historial; faltan la canalización completa de lectura/cálculo, los niveles de almacenamiento histórico y la limpieza automática.

## Documentación

- [Estado actual del proyecto](../../docs/PROJECT_STATUS.md)
- [Notas de versión y validación](../../reports/0.1.9-test.56-release.md)
- [Tablero de desarrollo](../../docs/DEVELOPMENT_BOARD.md)
- [Hoja de ruta de arquitectura](../../docs/FUTURE_ROADMAP.md)
- [Migración de funciones y límites](../../docs/TEST1_RUST_PARITY.md)
- [SDK C/C++/Rust](../../sdk/README.md)
- [Interfaz de plugins](../../docs/PLUGIN_SDK_AND_UI.md)
- [Captura y formatos](../../docs/RICH_CAPTURE.md)
- [Compilación Android](../../docs/ANDROID.md)
- [Compatibilidad del cambio de nombre](../../docs/RENAMING.md)
- [README histórico e hitos](../../docs/history/README-before-test54.md)

Los diseños detallados y los informes están principalmente en chino. Los README describen la misma versión actual; las traducciones aún no cuentan con una revisión exhaustiva de hablantes nativos.

## Licencia

Desde `0.1.9-test.2`, el código, SDK, documentación, configuración y recursos propios usan **AGPL-3.0-only**. test.1 y versiones anteriores conservan Apache-2.0; el contenido de terceros mantiene sus licencias. Los paquetes incluyen licencias, avisos de derechos de autor y acceso al código fuente correspondiente.

[AGPL-3.0-only](../../LICENSE) · [NOTICE](../../NOTICE) · [Third-party licenses](../../packaging/THIRD_PARTY_NOTICES.txt)
