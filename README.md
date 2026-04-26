# Sistema P2P de Descarga de Archivos

Sistema distribuido peer-to-peer (P2P) implementado en Erlang que permite el intercambio de archivos entre nodos de la red. El sistema incluye funcionalidades de descubrimiento automático de nodos, búsqueda de archivos y descarga con soporte para archivos grandes mediante fragmentación.

## Características

- **Descubrimiento automático de nodos** mediante broadcast UDP
- **Registro distribuido de nodos** con resolución de conflictos de ID
- **Búsqueda de archivos** con soporte para wildcards (`*`, `?`)
- **Descarga de archivos** con soporte para fragmentación automática
- **Interfaz de línea de comandos (CLI)** intuitiva
- **Monitoreo de actividad** y detección de nodos inactivos
- **Soporte para Docker** y ejecución en contenedores

## Estructura del Proyecto

```
tp_so1/
├── src/                   # Código fuente Erlang
│   ├── main.erl           # Punto de entrada principal
│   ├── CLI/               # Interfaz de línea de comandos
│   ├── net/               # Comunicación de red (TCP/UDP)
│   ├── utils/             # Utilidades y registros
│   ├── share/             # Gestión de archivos compartidos
│   ├── download/          # Verificación de descargas
│   ├── registro/          # Protocolo de registro de nodos
│   └── header/            # Definiciones de registros
├── compartida/            # Archivos compartidos por el nodo
├── descargas/             # Archivos descargados
├── Makefile               # Automatización de compilación
├── Dockerfile             # Configuración de contenedor
├── docker-compose.yml     # Orquestación multi-nodo
└── docker-commands.txt    # Comandos Docker útiles
```

## Configuración del Sistema

### Puertos por Defecto

- **Puerto TCP**: `12345` - Para conexiones de descarga y búsqueda
- **Puerto UDP**: `12346` - Para descubrimiento de nodos y registro

### Directorios

- **`compartida/`**: Archivos que el nodo comparte con la red
- **`descargas/`**: Archivos descargados desde otros nodos

## Instrucciones de Uso

### Opción 1: Ejecución Nativa

#### Prerrequisitos

- Erlang/OTP 24 o superior instalado en el sistema

#### Compilación y Ejecución

1. **Clonar y navegar al proyecto:**
   ```bash
   git clone <repository-url>
   cd tp_so1
   ```

2. **Compilar el proyecto:**
   ```bash
   make all
   ```

3. **Ejecutar el nodo:**
   ```bash
   make run
   ```

4. **Limpiar archivos compilados (opcional):**
   ```bash
   make clean
   ```

### Opción 2: Ejecución con Docker

#### Prerrequisitos

- Docker instalado
- Docker Compose instalado (opcional, para múltiples nodos)

#### Compilación de la Imagen

```bash
# Descargar imagen base de Erlang
docker pull erlang:26-alpine

# Construir la imagen del proyecto
docker build -t erlang-download-server .
```

#### Ejecución de un Solo Nodo

```bash
# Crear red Docker
docker network create erlang-net

# Ejecutar nodo único
docker run -d -ti --name node1 --network erlang-net \
  -p 5000:12345 -p 5001:12346 \
  erlang-download-server

# Acceder al nodo
docker exec -it node1 sh
# Dentro del contenedor, ejecutar:
erl -pa . -s main start
```

#### Ejecución Multi-Nodo con Docker Compose

```bash
# Ejecutar múltiples nodos automáticamente
docker-compose up -d

# Acceder al primer nodo
docker exec -it node1 sh
erl -pa . -s main start

# En otra terminal, acceder al segundo nodo
docker exec -it node2 sh
erl -pa . -s main start
```

## Comandos de la CLI

Una vez que el sistema esté ejecutándose, estará disponible una interfaz de línea de comandos interactiva. Los comandos disponibles son:

### Comandos Básicos

| Comando | Descripción |
|---------|-------------|
| `help` | Muestra la lista completa de comandos disponibles |
| `salir` | Sale del sistema |

### Gestión de Archivos

| Comando | Descripción |
|---------|-------------|
| `compartidos` | Lista los archivos disponibles en el directorio `compartida/` con sus tamaños |
| `descargados` | Lista los archivos descargados en el directorio `descargas/` con sus tamaños |

### Red y Nodos

| Comando | Descripción |
|---------|-------------|
| `nodos` | Muestra todos los nodos registrados en la red con sus IPs y puertos |

### Búsqueda y Descarga

| Comando | Descripción |
|---------|-------------|
| `buscar` | Busca archivos en toda la red P2P. Solicita un patrón de búsqueda que puede incluir wildcards (`*` para cualquier secuencia, `?` para un carácter) |
| `descargar` | Descarga un archivo desde un nodo específico. Solicita el nombre del archivo y el ID del nodo origen |

### Ejemplos de Uso

```
> help
Comandos:
help             - Mostrar los comandos
descargados      - Ver archivos descargados
compartidos      - Ver archivos compartidos
nodos            - Ver lista de nodos
buscar           - Buscar archivos por nombre
descargar        - Descargar un archivo por el nombre
salir            - Cerrar la aplicacion

> compartidos
Archivos compartidos:
 - prueba.txt (1024 bytes)
 - documento.pdf (2048 bytes)

> buscar
Nombre del archivo a buscar: *.txt
Resultados para '*.txt':
 - prueba.txt (1024 bytes) en nodo ABC1
 - readme.txt (512 bytes) en nodo XYZ2

> descargar
Nombre del archivo: prueba.txt
ID del nodo origen: ABC1
Conectando a nodo ABC1...
Archivo guardado en descargas/prueba.txt (1024 bytes).
```

## Protocolo de Comunicación

### Descubrimiento de Nodos (UDP)

- **HELLO**: Anuncio periódico de presencia (`HELLO <ID> <Puerto>`)
- **NAME_REQUEST**: Solicitud de validación de ID (`NAME_REQUEST <ID>`)
- **INVALID_NAME**: Respuesta de conflicto de ID (`INVALID_NAME <ID>`)

### Búsqueda y Descarga (TCP)

- **SEARCH_REQUEST**: Búsqueda de archivos (`SEARCH_REQUEST <ID> <Patrón>`)
- **SEARCH_RESPONSE**: Respuesta de búsqueda (`SEARCH_RESPONSE <ID> <Archivo> <Tamaño>`)
- **DOWNLOAD_REQUEST**: Solicitud de descarga (`DOWNLOAD_REQUEST <Archivo>`)

### Transferencia de Archivos

- **Archivos pequeños (≤4MB)**: Transferencia en un solo bloque
- **Archivos grandes (>4MB)**: Transferencia fragmentada con indexación

## Desarrollo y Contribución

### Estructura de Módulos

- **`main.erl`**: Inicialización del sistema
- **`cli.erl`**: Interfaz de usuario
- **`tcp_server.erl`**: Servidor TCP principal
- **`search_handler.erl`**: Procesamiento de búsquedas
- **`download_handler.erl`**: Gestión de descargas
- **`node_registry.erl`**: Registro de nodos activos
- **`hello.erl`**: Protocolo de anuncio de nodos
- **`shared_files.erl`**: Gestión de archivos compartidos

### Compilación Manual

```bash
# Compilar un módulo específico
erlc -o . src/main.erl

# Compilar todos los módulos
for file in src/**/*.erl; do
    echo "Compilando $file..."
    erlc -o . "$file"
done
```

## Solución de Problemas

### Problemas Comunes

1. **Error de conexión entre nodos**: Verificar que los puertos 12345 y 12346 estén disponibles
2. **Nodos no se detectan**: Asegurar que estén en la misma red y que el firewall permita broadcast UDP
3. **Archivos no se encuentran**: Verificar que los archivos estén en el directorio `compartida/`
4. **Descarga falla**: Verificar conectividad TCP y que el archivo exista en el nodo origen

### Logs y Depuración

El sistema proporciona información detallada durante la ejecución, incluyendo:
- Estado de conexiones TCP
- Registro y desregistro de nodos
- Progreso de descargas
- Resultados de búsquedas

## Licencia

Este proyecto es parte de un trabajo práctico académico de Sistemas Operativos.
