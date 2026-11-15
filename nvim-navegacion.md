# Moverse rápido en un archivo con Neovim

## Por palabras y líneas
- `w` / `b` — avanzar/retroceder palabra
- `e` — fin de palabra
- `0` / `$` — inicio/fin de línea
- `^` — primer carácter no vacío

## Saltos grandes
- `gg` / `G` — inicio/fin del archivo
- `{n}G` o `{n}gg` — ir a la línea `n`
- `Ctrl+d` / `Ctrl+u` — media pantalla abajo/arriba
- `Ctrl+f` / `Ctrl+b` — pantalla completa
- `H` / `M` / `L` — alto/medio/bajo de la pantalla
- `%` — saltar entre paréntesis/llaves

## Búsqueda (lo más rápido)
- `/patrón` — buscar hacia abajo; `?patrón` — hacia arriba
- `n` / `N` — siguiente/anterior coincidencia
- `*` / `#` — buscar la palabra bajo el cursor
- `f` + `x` — ir al siguiente carácter `x` en la línea; `;` repite
- `t` + `x` — ir justo antes de `x`

## Saltos semánticos
- `)` / `(` — siguiente/anterior frase
- `{` / `}` — siguiente/anterior párrafo

## Combinación útil
- `Ctrl+o` / `Ctrl+i` — retroceder/avanzar en el historial de saltos

Con `/`, `f`, `*` y `Ctrl+o` cubres el 90% de la navegación diaria.

## Abrir archivos
- `:e ruta/archivo` — abrir/crear archivo
- `:e <Tab>` — autocompletar ruta mientras escribes
- `:e .` — explorador de archivos del directorio actual
- `:find nombre` — buscar en `path`
- `nvim archivo` / `nvim .` — abrir desde la terminal

## Navegar entre archivos (buffers)
- `:b <Tab>` — saltar entre buffers abiertos
- `Ctrl+^` o `:b#` — alternar con el archivo anterior
- `:n` / `:prev` — siguiente/anterior buffer
- `Ctrl+o` / `Ctrl+i` — volver/avanzar en el historial de saltos (cruza archivos)

## Ir a la definición de una clase
Con el cursor sobre el nombre de la clase:
- `gd` — definición local (dentro del archivo)
- `gD` — definición global (en todo el buffer)
- `Ctrl+]` — definición vía tags (requiere `ctags`)
- `Ctrl+o` — volver

Sin LSP (rápido y fiable):
- `/Clase` o `*` — buscar el nombre
- `:grep Clase **` — buscar en todo el proyecto
- `:vimgrep /Clase/ **/*.cu **/*.cpp` — resultados en quickfix (`:cn` / `:cp`)

Con LSP (lo ideal para C++/CUDA):
- clangd + `nvim-lspconfig`
- `gd` — definición exacta, `gr` — referencias, `K` — documentación

Con ctags:
- `ctags -R .` en la raíz, luego `Ctrl+]` sobre la clase

## Guardar y salir
- `:w` — guardar
- `:q` — salir
- `:wq` o `ZZ` — guardar y salir
- `:q!` — salir sin guardar

## Partir la vista en paneles
- `:sp archivo` o `Ctrl+w s` — divide horizontal
- `:vs archivo` o `Ctrl+w v` — divide vertical

Para 4 paneles (2×2):
- `Ctrl+w v` (dos verticales), luego `Ctrl+w s` en cada uno
- O `Ctrl+w s` (dos horizontales), luego `Ctrl+w v` en cada fila

Moverse y ajustar:
- `Ctrl+w h/j/k/l` — ir al panel izquierda/abajo/arriba/derecha
- `Ctrl+w w` — rotar al siguiente
- `Ctrl+w =` — igualar tamaños
- `Ctrl+w +` / `-` — agrandar/achicar
- `Ctrl+w q` o `:q` — cerrar el panel actual
