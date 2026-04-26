%%--------------------------------------------------------------------
%% @doc
%% Módulo de interfaz de línea de comandos (CLI) para el sistema P2P.
%%
%% Este módulo permite al usuario interactuar con el sistema mediante
%% comandos de texto. Provee funcionalidades como:
%%  - Mostrar archivos compartidos y descargados
%%  - Listar nodos registrados en la red
%%  - Buscar y descargar archivos (simulados)
%%  - Comando de ayuda
%%--------------------------------------------------------------------
-module(cli).
-export([start_cli/0]).

%%--------------------------------------------------------------------
%Mensaje de bienvenida.
%Mensaje de éxito al logearse (el log in es automatico).
%Mostrar lista de archivos descargados y tamaño.
%Mostrar lista de archivos compartidos y tamaño.
%Mostrar lista de nodos registrados en la red
%Buscar archivos por nombre y mostrar resultados de la busqueda.
%Descargar archivos por nombre.
%Comando de ayuda para ver todos los comandos.
%%--------------------------------------------------------------------

%%--------------------------------------------------------------------
%% @doc
%% Inicia la CLI mostrando un mensaje de bienvenida.
%%--------------------------------------------------------------------
start_cli() ->
    io:format("Bienvenido al cliente de descarga P2P~n"),
    io:format("Conectando...~n"),
    handler_cli().

%%--------------------------------------------------------------------
%% @doc
%% Loop principal que maneja la entrada de comandos del usuario.
%%
%% Cada comando válido invoca una función correspondiente.
%%--------------------------------------------------------------------
handler_cli() ->
    io:format("~nIngrese un comando (help para lista de comandos):~n> "),
    Continue =
        case string:trim(io:get_line("")) of
            "help" ->
                help(), continue;
            "descargados" ->
                show_downloads(), continue;
            "compartidos" ->
                show_shared(), continue;
            "nodos" ->
                show_nodes(), continue;
            "buscar" ->
                search_file(), continue;
            "descargar" ->
                download_file(), continue;
            "id" ->
                my_id(), continue;
            "salir" ->
                exit_cli();
            Otro ->
                io:format("No existe el comando ~p~n", [Otro]),
                continue
        end,
    case Continue of
        continue -> handler_cli();
        exit -> ok
    end.

%%--------------------------------------------------------------------
%% @doc
%% Muestra todos los comandos disponibles en la CLI.
%%--------------------------------------------------------------------
help() ->
    io:format("~nComandos:~n"),
    io:format("help             - Mostrar los comandos~n"),
    io:format("id               - Ver el id del nodo local~n"),
    io:format("descargados      - Ver archivos descargados~n"),
    io:format("compartidos      - Ver archivos compartidos~n"),
    io:format("nodos            - Ver lista de nodos~n"),
    io:format("buscar           - Buscar archivos por nombre~n"),
    io:format("descargar        - Descargar un archivo por el nombre~n"),
    io:format("salir            - Cerrar la aplicacion~n").

my_id() -> %AGREGO BUSCAR MI ID
    case self_id:get() of
        "????" ->
            io:format("El nodo no esta conectado aún");
        Id ->
            io:format("ID del nodo: ~p~n", [Id])
        end.

%%--------------------------------------------------------------------
%% @doc
%% Muestra la lista de archivos descargados y sus tamaños.
%%--------------------------------------------------------------------
show_downloads() ->
    case file_checker:get_downloaded_files() of
        {error, Reason} ->
            io:format("Error al obtener archivos descargados: ~p~n", [Reason]);
        Files ->
            io:format("~nArchivos descargados:~n"),
            {ok, List} = Files,
            lists:foreach(
              fun({Name, Size}) ->
                  io:format(" - ~s (~p bytes)~n", [Name, Size])
              end,
              List
            )
    end.

%%--------------------------------------------------------------------
%% @doc
%% Muestra la lista de archivos compartidos por el nodo y sus tamaños.
%%--------------------------------------------------------------------
show_shared() ->
    case shared_files:get_shared_files() of
        {error, Reason} ->
            io:format("Error al obtener archivos compartidos: ~p~n", [Reason]);
        Files ->
            io:format("~nArchivos compartidos:~n"),
            lists:foreach(
              fun({Name, Size}) ->
                  io:format(" - ~s (~p bytes)~n", [Name, Size])
              end,
              Files
            )
    end.

%%--------------------------------------------------------------------
%% @doc
%% Solicita al node_registry la lista de nodos y la imprime.
%%
%% Si el mensaje no llega en 1 segundo, imprime timeout.
%%--------------------------------------------------------------------
show_nodes() ->
    %% Pedimos el listado de nodos al registry
    node_registry ! {get_all_nodes, self()},

    receive
        %% Si llega una lista de nodos, la recorremos
        Nodes when is_list(Nodes) ->
            MyId = self_id:get(),
            Filtered = lists:filter(
                fun({Id,_,_}) -> Id =/= MyId;
                    ({Id,_,_,_}) -> Id =/= MyId
                end,
                Nodes
            ), % AGREGO ESTA PARTE PARA QUE NO APAREZCA MI NODO
            io:format("\nNodos registrados en la red:\n"),
            lists:foreach(
              fun({Id, Ip, Port}) ->
                  io:format(" - ~s en ~p:~p~n", [Id, Ip, Port]);
                 ({Id, Ip, Port, _Ts}) ->
                  io:format(" - ~s en ~p:~p~n", [Id, Ip, Port])
              end,
              Filtered
            ),
            io:format("Cantidad de nodos conectados ~p~n", [length(Filtered)]); % AGREGO VER CANTIDAD DE NODOS
        %% Cualquier otro mensaje lo registramos
        Other ->
            io:format("Mensaje inesperado en show_nodes: ~p~n", [Other])
    after 1000 ->
        %% Timeout
        io:format("Error: timeout al consultar nodos~n")
    end.

%%--------------------------------------------------------------------
%% @doc
%% Realiza una búsqueda de archivos en toda la red P2P.
%%--------------------------------------------------------------------
search_file() ->
    io:format("Nombre del archivo a buscar: "),
    Name = string:trim(io:get_line("")),
    search_client:search_in_network(Name).

%%--------------------------------------------------------------------
%% @doc
%% Solicita confirmación y sale de la aplicación si el usuario acepta.
%%--------------------------------------------------------------------
exit_cli() ->
    io:format("Seguro que quieres salir? (s/N): "),
    Resp = string:trim(io:get_line("")),
    case Resp of
        "s" ->
            io:format("Saliendo...~n"),
            halt(),
            exit;
        "S" ->
            io:format("Saliendo...~n"),
            halt(),
            exit;
        _ ->
            continue
    end.

%%--------------------------------------------------------------------
%% @doc
%% Descarga archivo buscado en la red a partir de un nodo.
%%--------------------------------------------------------------------
download_file() ->
    io:format("Nombre del archivo: "),
    FileName = string:trim(io:get_line("")),
    io:format("ID del nodo origen: "),
    NodeId = string:trim(io:get_line("")),
    download_client:download_from_node(FileName, NodeId).