%%--------------------------------------------------------------------
%% @doc
%% Módulo principal del sistema P2P.
%%
%% Este módulo es el punto de entrada de la aplicación. Se encarga de:
%%  - Inicializar el servidor TCP en el puerto 12345.
%%  - Iniciar el registro de nodos.
%%  - Comenzar el proceso de registro del nodo en la red.
%%  - Lanzar la interfaz de línea de comandos (CLI).
%%--------------------------------------------------------------------
-module(main).
-export([start/0]).

%%--------------------------------------------------------------------
%% @doc
%% Función principal que inicia todos los componentes del sistema P2P.
%%
%% Inicializa en orden:
%%   1. Servidor TCP para recibir conexiones entrantes.
%%   2. Proceso de registro de nodos.
%%   3. Proceso de registro del nodo actual en la red.
%%   4. Interfaz de línea de comandos.
%%
%% @spec start() -> ok
%%--------------------------------------------------------------------
start() ->
    Port = 12345,
    io:format("Iniciando TCP en ~p~n", [Port]),
    {ok, _} = tcp_server:start_link(Port),
    node_registry:start_link(),
    self_id:start(),
    %self_id:init(), % AGREGO ESTO POR NO USAR ETS.
    name_request:start(),
    cli:start_cli().