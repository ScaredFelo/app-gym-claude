# CLAUDE.md — AppGym

Instrucciones persistentes para Claude Code en este repositorio. Las reglas de desarrollo Swift
y UI están en [AGENTS.md](AGENTS.md); este archivo no las repite, solo las complementa.

## 1. Directorio autorizado

- Carpeta de trabajo autorizada: `C:\Users\User\Documents\Jordi_Ferrés\AppGym.ClaudeUS`.
- El repositorio Git es `App.gym` (dentro de esa carpeta).
- No modificar, crear, borrar ni sobrescribir nada fuera de esa carpeta sin autorización expresa del propietario.
- No hacer cambios globales del sistema ni instalar dependencias globales sin autorización.

## 2. Idioma y forma de comunicarse

- Hablar en español, con lenguaje claro. El propietario no es programador profesional.
- Explicar brevemente los términos técnicos que se usen.
- Al terminar un cambio, explicar: qué se añadió, qué se cambió, qué problema resuelve, cómo afecta a AppGym, qué debe comprobar el propietario y qué limitaciones quedan.
- No implementar ideas ambiguas sin antes aclarar lo que afecta al resultado.
- No añadir funcionalidades fuera del alcance pedido.

## 3. Protección de datos y funcionalidades

### Rutinas personales (antes protegidas)

> **Decisión del propietario (15-12-2026):** las cinco rutinas PUSH, PULL, LEGS, UPPER y LOWER **ya no están protegidas** en el código. Se pueden eliminar del generador (`MockDataGenerator`) en un lote de limpieza propio, que debe prepararse aparte, sin tocar el esquema SwiftData y con aviso previo al propietario. Antes de borrarlas, sus definiciones del código se han exportado al split `PPL/UL` en `docs/splits/PPL-UL.appgymsplit` (formato `.appgymsplit` v1). Los UUID se listan solo como referencia histórica.

Cinco rutinas con UUID estables. Mientras sigan en el código, no cambiar sus UUID ni sobrescribirlas en importaciones, exportaciones, backups o restauraciones.

| Rutina | UUID |
|---|---|
| PUSH | 6F0E1A10-0001-4000-8000-000000000001 |
| PULL | 6F0E1A10-0002-4000-8000-000000000002 |
| LEGS | 6F0E1A10-0003-4000-8000-000000000003 |
| UPPER | 6F0E1A10-0004-4000-8000-000000000004 |
| LOWER | 6F0E1A10-0005-4000-8000-000000000005 |

Mientras existan, identificarlas siempre por UUID, nunca solo por nombre. Detalles completos en `AGENTS.md`.

### SwiftData

- No modificar modelos persistentes, esquemas ni migraciones sin autorización expresa.
- Antes de tocar persistencia, analizar el efecto sobre los datos existentes.

### Generador de rutinas

Mantener la separación de responsabilidades:
- `SplitGenerator`
- `RoutineGenerator`
- `ExerciseRules`
- `RecoveryAnalysisService`
- `FatigueAnalysisService`

No reconstruir matrices, reglas ni datos a partir de suposiciones. Si falta información, pedir la fuente original. La implementación existente es la fuente principal de verdad.

## 4. Protocolo de trabajo

1. Antes de modificar: comprobar el estado de Git (`git status`), identificar archivos afectados y revisar si hay cambios previos del propietario.
2. No hacer `commit` ni `push` sin autorización expresa.
3. No usar comandos destructivos de Git (`git reset --hard`, `git checkout --`, `git clean`, `git stash drop`).
4. No sobrescribir entregas ni informes anteriores.
5. Al cerrar cambios de código, preparar en la carpeta de entrega: `diff_check`, `FULL_DIFF.patch`, `GIT_STATUS`, `INFORME.md` y un ZIP con los archivos nuevos y modificados.
6. Diferenciar siempre entre: revisado estáticamente, compilado, tests ejecutados, tests no ejecutados.
7. Nunca afirmar que algo compila o que los tests pasan si no se ha ejecutado.

Procedimiento detallado en `C:\Users\User\Documents\Jordi_Ferrés\AppGym.ClaudeUS\AppGym_Revision_Archive\Post_Claude\` (README, estructura de informes, sistema DIFF, entrega ZIP, conservación de históricos, limitaciones de validación). Las auditorías, los DIFF y las entregas se guardan en esa carpeta, no dentro de `App.gym`.

## 5. Limitaciones de este equipo

- Windows: no hay `swift`, `xcodebuild` ni `xcrun`. **El código Swift no puede compilarse ni testearse aquí.**
- Solo se puede hacer revisión estática, salvo que se use un Mac con Xcode o una compilación autorizada en GitHub Actions.
- GitHub Actions y `git push` a ramas que disparen builds: solo con petición explícita en el mensaje actual (ver `AGENTS.md`).

## 6. Organización del equipo (hilos)

Cuando una tarea sea amplia, el coordinador reparte el trabajo en hilos independientes:

- **Hilo de auditoría del entorno**: revisa directorio, herramientas, Git y riesgos. Solo lectura.
- **Hilo de Skills**: instala y verifica Skills en `.claude/skills/`.
- **Hilo de configuración**: mantiene este `CLAUDE.md` y las instrucciones del proyecto.
- **Hilo de documentación y calidad**: mantiene `docs/protocolo/` y el sistema de informes.

Reglas:
- Cada hilo trabaja solo en su ámbito y no modifica archivos de otro hilo a la vez.
- Ningún hilo hace refactorizaciones por iniciativa propia.
- Los informes de los hilos deben ser concisos y verificables.

## 7. Skills instaladas

Ubicación: `.claude/skills/`. Cada una tiene su `SKILL.md`.

- `swiftui-layout-components`: listas, cuadrículas, formularios, scroll.
- `swiftui-patterns`: estructura de vistas y estado.
- `ios-hig-design`: diseño nativo de iOS (Apple Human Interface Guidelines).
- `systematic-debugging`: método para depurar errores.
- `healthkit`: integración con Apple Health.
- `activitykit`: Live Activities y Dynamic Island.

Estas Skills se aplican a archivos bajo `App.gym/`. Su origen y verificación están pendientes de comprobación detallada por el hilo de Skills (el `skills-lock.json` existe, pero no se ha verificado contra los repositorios de referencia).
